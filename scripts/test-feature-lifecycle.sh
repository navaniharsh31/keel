#!/bin/sh
# Exercise an interrupted three-ticket feature through startup, Git, and finish.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
build=$root/skills/build
review=$root/skills/review
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tmp=$(CDPATH= cd -- "$tmp" && pwd -P)
mkdir "$tmp/repo"
cd "$tmp/repo"
sh "$root/evals/feature-lifecycle/scaffold.sh"
spec=docs/specs/daily-report/spec.md
tickets=docs/specs/daily-report/tickets
integration=feat/daily-report
other=feat/weekly-report
pass=0

expect() {
  name=$1
  shift
  if "$@"; then
    printf 'ok   %s\n' "$name"
    pass=$((pass + 1))
  else
    printf 'FAIL %s\n' "$name" >&2
    exit 1
  fi
}
hook_offers() {
  CLAUDE_PROJECT_DIR=$PWD sh "$root/hooks/session-start.sh" | grep -Fqx "$1"
}
ticket() {
  printf '# %s\n\nStatus: ready\nBlocked by: %s\nType: slice\n\n## What to build\n\n%s\n' \
    "$2" "$3" "$4" >"$tickets/$1"
}
status() {
  sed "s/^Status: .*/Status: $2/" "$tickets/$1" >"$tmp/ticket"
  mv "$tmp/ticket" "$tickets/$1"
}
state_is() {
  [ "$(sh "$build/ticket-state.sh" "$spec")" = "$1" ]
}

expect 'startup sends an interrupted approved feature to repair' hook_offers \
  'In flight: daily-report (0/3 tasks complete). Write the remaining approved tasks with keel:tickets.'
cp "$tickets/01-welcome.md" "$tmp/approved-first"
ticket 02-status.md '02 Status' None 'Save All systems ready in src/status.txt.'
ticket 03-display.md '03 Display both lines' '01, 02' 'Print the title, welcome line, and status line in order.'
repaired() { cmp -s "$tmp/approved-first" "$tickets/01-welcome.md" && state_is 'build 0 3 3'; }
expect 'the repaired plan keeps the first ticket and begins the build' repaired
expect 'the starting report passes its existing check' sh test.sh

base=$(git rev-parse HEAD)
git branch "$other"
external=$(sh "$build/worktree.sh" open "$other" 01 "$tmp/weekly")
printf 'a separate project in progress\n' >"$external/local-notes.txt"
sh "$review/new-branch.sh" "$integration" >/dev/null
awk -v branch="$integration" -v base="$base" '
  /^Status: approved$/ {
    printf "Status: building\nBranch: %s\nBase: %s (main)\n", branch, base
    next
  }
  { print }
' "$spec" >"$tmp/spec"
mv "$tmp/spec" "$spec"
git add "$spec" "$tickets"
git commit -qm 'docs(daily-report): spec and tickets' -m 'Tests before: 1'
first=$(sh "$build/worktree.sh" open "$integration" 01 "$tmp/welcome")
second=$(sh "$build/worktree.sh" open "$integration" 02 "$tmp/status")
parallel_tickets() {
  [ "$first" != "$second" ] &&
    [ "$(git -C "$first" rev-parse HEAD)" = "$(git -C "$second" rev-parse HEAD)" ]
}
expect 'the two independent tickets have separate checkouts at the same starting commit' parallel_tickets

status 01-welcome.md in-progress
status 02-status.md in-progress
git commit -qam 'chore(daily-report): dispatch 01, 02'
printf 'Welcome aboard\n' >"$first/src/welcome.txt"
git -C "$first" add src/welcome.txt
printf 'welcome draft notes\n' >"$first/local-notes.txt"
printf 'All systems ready\n' >"$second/src/status.txt"
git -C "$second" add src/status.txt
git -C "$second" commit -qm 'feat(daily-report): 02 Status'

expect 'startup offers to continue the paused build' hook_offers \
  'In flight: daily-report (0/3 tasks complete). Continue building with keel:build.'
reused=$(sh "$build/worktree.sh" open "$integration" 01 "$tmp/replacement")
resume_original() {
  [ "$reused" = "$first" ] &&
    [ ! -e "$tmp/replacement" ] &&
    [ "$(git -C "$reused" show :src/welcome.txt)" = 'Welcome aboard' ] &&
    [ "$(cat "$reused/local-notes.txt")" = 'welcome draft notes' ]
}
expect 'resume reuses the original checkout with its staged work and ignored notes' resume_original
git -C "$reused" commit -qm 'feat(daily-report): 01 Welcome'
sh "$build/worktree.sh" merge-check "$integration" >/dev/null
git merge -q --no-ff "$integration-02"
status 02-status.md done
expect 'startup reports one completed ticket while welcome is in progress' state_is 'build 1 3 3'
git commit -qam 'chore(daily-report): record status completion'
sh "$build/worktree.sh" merge-check "$integration" >/dev/null
git merge -q --no-ff "$integration-01"
status 01-welcome.md done
status 03-display.md in-progress
cat >test.sh <<'TEST'
#!/bin/sh
set -eu
[ "$(sh report.sh)" = 'Daily report
Welcome aboard
All systems ready' ]
TEST
report_repro() { ! sh test.sh; }
expect 'the three-line report check fails before implementation' report_repro
printf '#!/bin/sh\ncat src/title.txt src/welcome.txt src/status.txt\n' >report.sh
git add report.sh test.sh "$tickets"
git commit -qm 'feat(daily-report): 03 Display both lines'
# Uncommitted completion records are expected until the spec closes.
status 03-display.md done
expect 'completed tickets move the feature to review' hook_offers \
  'In flight: daily-report (3/3 tasks complete). Check review and test evidence with keel:build.'

ledger=$(git rev-parse --git-common-dir)/keel/$integration
reviewed=$(git rev-parse HEAD)
printf 'review %s 0: Standards 0 findings; Spec 0 findings\n' "$reviewed" >>"$ledger"
guard() {
  printf '{"tool_input":{"command":"git merge feat/daily-report"}}' | sh "$root/hooks/merge-guard.sh"
}
guard_denies() { guard | grep -q '"permissionDecision":"deny"'; }
expect 'review alone does not clear the merge guard' guard_denies
sed 's/^Status: building$/Status: done/' "$spec" >"$tmp/spec"
mv "$tmp/spec" "$spec"
git commit -qam 'docs(daily-report): done'
closed=$(git rev-parse HEAD)
tree=$(git rev-parse 'HEAD^{tree}')
verified() {
  sh "$review/finish.sh" verify "$reviewed" "$closed" -- sh test.sh &&
    [ "$(tail -n 1 "$ledger")" = "verified $tree" ] &&
    sh "$review/finish.sh" ready "$tree" &&
    [ -z "$(guard)" ]
}
expect 'the verified tree includes the reviewed feature and its completion records' verified
expect 'all three feature lines appear in the report' sh test.sh

sh "$build/worktree.sh" cleanup "$integration" "$tickets/01-welcome.md"
sh "$build/worktree.sh" cleanup "$integration" "$tickets/02-status.md"
preserved() {
  [ "$(sh "$build/worktree.sh" find "$integration" 01)" = "$first" ] &&
    [ "$(cat "$first/local-notes.txt")" = 'welcome draft notes' ] &&
    [ "$(sh "$build/worktree.sh" find "$other" 01)" = "$external" ] &&
    [ "$(cat "$external/local-notes.txt")" = 'a separate project in progress' ]
}
expect 'cleanup keeps the resumed ticket notes and the separate build' preserved
pruned() {
  [ ! -e "$second" ] && ! git show-ref --verify --quiet "refs/heads/$integration-02"
}
expect 'cleanup removes the clean merged ticket checkout and branch' pruned
starting_branch_unchanged() { [ "$(git rev-parse main)" = "$base" ]; }
expect 'the starting branch tip is unchanged while awaiting a finish choice' starting_branch_unchanged
printf '%s passed, 0 failed\n' "$pass"
