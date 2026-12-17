#!/bin/sh
# Exercise ledger restoration and completion with disposable Git histories.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
review="$root/skills/review"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
work=$(CDPATH= cd -- "$work" && pwd -P)
fail=0 pass=0

check() {
  name=$1
  shift
  if "$@"; then
    echo "ok   $name"
    pass=$((pass + 1))
  else
    echo "FAIL $name"
    fail=$((fail + 1))
  fi
}

repo="$work/source"
git init -q -b main "$repo"
cd "$repo"
git config user.name Test
git config user.email fixture@example.invalid
git commit -q --allow-empty -m base
base=$(git rev-parse HEAD)
git switch -qc feat/example
mkdir -p docs/specs/example
spec=docs/specs/example/spec.md
printf '# Example\n\nStatus: building\nBranch: feat/example\nBase: %s (main)\n' "$base" >"$spec"
git add "$spec"
git commit -qm 'docs(example): spec and tickets' -m 'Tests before: 1'
git clone -q --no-local "$repo" "$work/clone"
cd "$work/clone"
git config user.name Test
git config user.email fixture@example.invalid
ledger=.git/keel/feat/example

restored() {
  [ "$(sh "$review/resume-ledger.sh" "$spec")" = restored ] &&
    [ "$(cat "$ledger")" = "$(printf 'created %s\nverification required' "$base")" ]
}
check "a fresh clone restores only a new ledger for the verified build" restored

check "resume preserves an existing local ledger" sh -c '
  [ "$(sh "$1" "$2")" = existing ] &&
    [ "$(wc -l <"$3" | tr -d " ")" -eq 2 ]
' sh "$review/resume-ledger.sh" "$spec" "$ledger"
denies_other_branch() {
  git switch -qc user-work &&
    sed 's/Branch: feat\/example/Branch: user-work/' "$spec" >"$work/other-spec" &&
    cp "$work/other-spec" "$spec" &&
    ! sh "$review/resume-ledger.sh" "$spec" >"$work/out" 2>&1 &&
    [ ! -e .git/keel/user-work ] &&
    git restore -- "$spec" &&
    git switch -q feat/example
}
check "a rewritten branch header cannot restore tracking on an unrelated branch" denies_other_branch
echo app >app
git add app
git commit -qm implement
reviewed=$(git rev-parse HEAD)
printf 'review %s 1: Standards 1 finding; Spec 0 findings\nfinding S1: Exercise a reviewed fix\n' "$reviewed" >>"$ledger"
printf 'fixed\n' >>app
git add app && git commit -qm reviewed-fix
fix=$(git rev-parse HEAD)
printf 'S1 fixed: %s\n' "$fix" >>"$ledger"

guard() {
  printf '{"cwd":"%s","tool_input":{"command":"git merge feat/example"}}' "$PWD" |
    sh "$root/hooks/merge-guard.sh"
}
denied() { guard | grep -q '"permissionDecision":"deny"'; }
allowed() { [ -z "$(guard)" ]; }
bad_check() {
  if sh "$review/finish.sh" verify "$reviewed" "$fix" -- sh -c 'exit 27' >"$work/out" 2>&1; then
    return 1
  else
    code=$?
  fi
  [ "$code" -eq 27 ] && cmp -s "$ledger" "$work/original-ledger" && [ "$(git rev-parse HEAD)" = "$fix" ]
}
cp "$ledger" "$work/original-ledger"
check "fresh review and a reviewed fix still require successful checks" denied
check "failed checks change neither commit nor evidence" bad_check
verified() {
  sh "$review/finish.sh" verify "$reviewed" "$fix" -- grep -qx fixed app &&
    [ "$(tail -n 1 "$ledger")" = "verified $(git rev-parse 'HEAD^{tree}')" ] && allowed
}
check "reviewed fix and required checks verify exactly the final tree" verified
tested=$(git rev-parse 'HEAD^{tree}')
ready() { sh "$review/finish.sh" ready "$tested" >"$work/out" 2>&1; }
check "recorded checks can be used for a finish action" ready
check_merge() { sh "$review/finish.sh" check-merge "$tested" -- "$@"; }
check "an identical merge tree reuses the existing green result" check_merge false
printf 'unreviewed\n' >later
git add later && git commit -qm unreviewed
check "content changed after verification invalidates the old evidence" denied
not_ready() { ! ready; }
check "stale evidence also blocks finish where no hook is installed" not_ready
rejects_unexpected() {
  ! sh "$review/finish.sh" verify "$reviewed" "$fix" -- touch "$work/check-ran" >"$work/out" 2>&1 &&
    [ ! -e "$work/check-ran" ] && [ "$(tail -n 1 "$ledger")" = "verified $tested" ]
}
check "unexpected changes after review prevent writing new evidence" rejects_unexpected

# A true merge with additional starting-branch contents cannot reuse the tested tree.
git branch verified-feature "$fix"
git switch -q main
printf 'new main contents\n' >main-file
git add main-file && git commit -qm main-change
git merge -q --no-ff verified-feature
check "a changed merge tree reruns the suite" check_merge sh -c 'test -f main-file && test -f app && touch "$1"' sh "$work/merge-test"
check "the merge test ran" test -f "$work/merge-test"
changed_failure() {
  if check_merge sh -c 'exit 27'; then return 1; else [ "$?" -eq 27 ]; fi
}
check "failure on a changed merge tree propagates" changed_failure

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
