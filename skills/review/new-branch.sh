#!/bin/sh
# keel: create a branch and its ledger in one step (skills/review/LEDGER.md).
# usage: new-branch.sh <branch> [<start-point>]
# Creates <branch> at <start-point> (default HEAD) with a shared verification ledger.
set -eu

[ $# -ge 1 ] && [ $# -le 2 ] && [ -n "$1" ] || {
  echo "usage: new-branch.sh <branch> [<start-point>]" >&2
  exit 2
}
branch=$1 start=${2:-HEAD}
[ "$(git check-ref-format --branch "$branch")" = "$branch" ] || exit 1

commit=$(git rev-parse --verify -q --end-of-options "$start^{commit}") || {
  echo "new-branch.sh: start point '$start' is not a commit" >&2
  exit 1
}
sha=$(git rev-parse --short=7 "$commit")
if git show-ref --verify -q "refs/heads/$branch"; then
  echo "new-branch.sh: branch '$branch' already exists; pick another name or check it out" >&2
  exit 1
fi
common=$(git rev-parse --path-format=absolute --git-common-dir)
ledger="$common/keel/$branch"
parent=$(dirname "$ledger")
head=$(git rev-parse --verify HEAD)
original=$(git symbolic-ref --quiet HEAD || true)

can_install() {
  [ ! -L "$ledger" ] && { [ ! -e "$ledger" ] || { [ -f "$ledger" ] && [ -w "$ledger" ]; }; }
}

fail_ledger() {
  echo "new-branch.sh: cannot install the ledger $ledger; check its path and permissions" >&2
  exit 1
}

# Prepare the complete replacement beside the ledger. A failure leaves any old records intact.
mkdir -p "$parent" && can_install || fail_ledger
pending=$(mktemp "$parent/.new-branch.XXXXXXXX") || fail_ledger
trap 'rm -f "$pending"' EXIT
if [ -f "$ledger" ]; then
  cat "$ledger" >"$pending" || fail_ledger
  if [ -n "$(tail -c 1 "$pending")" ]; then
    printf '\n' >>"$pending" || fail_ledger
  fi
fi
printf 'created %s\nverification required\n' "$sha" >>"$pending" || fail_ledger

if git switch -q -c "$branch" "$commit" && can_install && mv -f "$pending" "$ledger"; then
  echo "on $branch at $sha; ledger $ledger"
  exit 0
fi

# A post-checkout hook can fail after HEAD moved. Restore without forcing away edits.
if [ "$(git symbolic-ref -q HEAD || true)" = "refs/heads/$branch" ]; then
  if [ -n "$original" ]; then
    git switch -q -- "${original#refs/heads/}" || true
  else
    git switch -q --detach "$head" || true
  fi
  if [ "$(git symbolic-ref -q HEAD || true)" = "refs/heads/$branch" ]; then
    echo "new-branch.sh: could not restore the original checkout; local changes are intact" >&2
    fail_ledger
  fi
  git update-ref -d "refs/heads/$branch" "$commit" || true
fi
fail_ledger
