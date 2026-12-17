#!/bin/sh
# Exercise worktree recovery and preservation via the same commands as the build workflow.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
work=$(CDPATH= cd -- "$work" && pwd -P)
repo=$work/repo
fail=0 pass=0

git init -q -b feat/first "$repo"
git -C "$repo" config user.name test
git -C "$repo" config user.email test@example.invalid
printf 'local/\n' >"$repo/.gitignore"
git -C "$repo" add .gitignore
git -C "$repo" commit -qm base

workspace() { (cd "$repo" && sh "$root/skills/build/worktree.sh" "$@"); }
check() {
  name=$1
  shift
  if "$@"; then
    printf 'ok   %s\n' "$name"
    pass=$((pass + 1))
  else
    printf 'FAIL %s\n' "$name"
    fail=$((fail + 1))
  fi
}

resumes_checkout() {
  original=$work/original\ checkout
  workspace open feat/first 01 "$original" >/dev/null &&
    printf 'partially implemented\n' >"$original/in-progress.txt" &&
    [ "$(workspace open feat/first 01 "$work/replacement")" = "$original" ] &&
    [ "$(cat "$original/in-progress.txt")" = "partially implemented" ] &&
    [ ! -e "$work/replacement" ]
}

check "resumes the original checkout with uncommitted work" resumes_checkout
checkout_at() { [ "$(git -C "$1" symbolic-ref --short HEAD)" = "$2" ]; }

reattaches_branch() {
  path=$work/reattached
  git -C "$repo" branch feat/first-02 &&
    [ "$(workspace open feat/first 02 "$path")" = "$path" ] &&
    checkout_at "$path" feat/first-02 &&
    [ "$(git -C "$path" rev-parse HEAD)" = "$(git -C "$repo" rev-parse HEAD)" ]
}

ticket() {
  ticket_file=$work/$1-ticket.md
  printf '# Ticket %s\n\nStatus: %s\n' "$1" "$2" >"$ticket_file"
}

preserves_external() {
  external=$work/external
  git -C "$repo" worktree add -qb feat/first-03 "$external" &&
    ticket 03 done &&
    workspace cleanup feat/first "$ticket_file" &&
    checkout_at "$external" feat/first-03
}

preserves_blocked_dirty_and_ignored() {
  blocked=$work/blocked
  ignored=$work/ignored
  unrelated=$work/unrelated
  workspace open feat/first 04 "$blocked" >/dev/null &&
    workspace open feat/first 05 "$ignored" >/dev/null &&
    git -C "$repo" branch feat/second &&
    workspace open feat/second 05 "$unrelated" >/dev/null &&
    mkdir "$ignored/local" &&
    printf 'local value\n' >"$ignored/local/keep.txt" &&
    ticket 01 done &&
    workspace cleanup feat/first "$ticket_file" &&
    ticket 04 blocked &&
    workspace cleanup feat/first "$ticket_file" &&
    ticket 05 done &&
    workspace cleanup feat/first "$ticket_file" &&
    [ -f "$original/in-progress.txt" ] &&
    checkout_at "$blocked" feat/first-04 &&
    [ "$(cat "$ignored/local/keep.txt")" = "local value" ] &&
    checkout_at "$unrelated" feat/second-05
}

cleans_owned_merged() {
  owned=$work/owned
  workspace open feat/first 06 "$owned" >/dev/null &&
    git -C "$owned" commit -qm change --allow-empty &&
    ticket 06 done &&
    workspace cleanup feat/first "$ticket_file" &&
    checkout_at "$owned" feat/first-06 &&
    git -C "$repo" merge -q --no-ff feat/first-06 &&
    workspace cleanup feat/first "$ticket_file" &&
    [ ! -e "$owned" ] &&
    ! git -C "$repo" show-ref --verify --quiet refs/heads/feat/first-06
}

check "reattaches an existing branch without creating or resetting its ref" reattaches_branch
check "keeps an externally managed checkout with the ticket branch name" preserves_external
check "keeps another build, blocked work, dirty work and ignored files" preserves_blocked_dirty_and_ignored
check "removes only the owned clean ticket checkout after its branch is merged" cleans_owned_merged

preflight_refuses_wrong_or_dirty_checkout() {
  ! workspace merge-check feat/second &&
    printf 'partial integration edit\n' >"$repo/partial" &&
    ! workspace merge-check feat/first &&
    [ "$(cat "$repo/partial")" = "partial integration edit" ] &&
    rm "$repo/partial" &&
    [ "$(workspace merge-check feat/first)" = "$(git -C "$repo" rev-parse HEAD)" ]
}

rewind_only_the_known_merge() {
  before=$(workspace merge-check feat/first) &&
    workspace open feat/first 07 "$work/to-merge" >/dev/null &&
    printf 'ticket change\n' >"$work/to-merge/merged" &&
    git -C "$work/to-merge" add merged &&
    git -C "$work/to-merge" commit -qm work &&
    git -C "$repo" merge -q --no-ff --no-overwrite-ignore feat/first-07 &&
    merged=$(git -C "$repo" rev-parse HEAD) &&
    printf 'unexpected user edit\n' >"$repo/merged" &&
    ! workspace rewind feat/first "$before" "$merged" &&
    [ "$(cat "$repo/merged")" = "unexpected user edit" ] &&
    git -C "$repo" restore merged &&
    ! workspace rewind feat/first "$before" "$before" &&
    [ "$(git -C "$repo" rev-parse HEAD)" = "$merged" ] &&
    workspace rewind feat/first "$before" "$merged" &&
    [ "$(git -C "$repo" rev-parse HEAD)" = "$before" ] &&
    [ ! -e "$repo/merged" ] &&
    [ "$(cat "$work/to-merge/merged")" = "ticket change" ]
}

check "merger refuses the wrong branch or a dirty checkout" preflight_refuses_wrong_or_dirty_checkout
check "rewind preserves an unexpected edit and reverts only the verified merge" rewind_only_the_known_merge
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
