#!/bin/sh
# Select and clean ticket worktrees without moving work out of an existing checkout.
set -eu

die() { printf '%s\n' "$*" >&2; exit 1; }
usage() {
  die "usage: $0 find <integration> <NN> | open <integration> <NN> <path> | cleanup <integration> <ticket-file> | merge-check <integration> | rewind <integration> <before> <expected-head>"
}

[ "$#" -ge 2 ] || usage
action=$1 integration=$2
git check-ref-format "refs/heads/$integration" >/dev/null || die "Invalid integration branch."
git show-ref --verify --quiet "refs/heads/$integration" || die "Integration branch $integration is missing."

ticket_branch() {
  case "$1" in
    [0-9][0-9]|[0-9][0-9][0-9]*) ;;
    *) die "Invalid ticket number: $1" ;;
  esac
  case "$1" in
    *[!0-9]*) die "Invalid ticket number: $1" ;;
  esac
  branch=$integration-$1
}

find_checkout() {
  registered=$(git worktree list --porcelain) || exit 1
  printf '%s\n' "$registered" | awk -v ref="refs/heads/$branch" '
    /^worktree / { path = substr($0, 10) }
    $0 == "branch " ref { print path; exit }
  '
}

confirm_checkout() {
  actual=$(git -C "$1" symbolic-ref -q HEAD 2>/dev/null) || actual=
  [ "$actual" = "refs/heads/$branch" ] ||
    die "The registered checkout for $branch is unavailable. Check its location before recovering it."
}

owner_file() {
  admin=$(git -C "$1" rev-parse --absolute-git-dir) || exit 1
  printf '%s/keel-ticket-owner\n' "$admin"
}

clean_merge_checkout() {
  [ "$(git symbolic-ref -q HEAD)" = "refs/heads/$integration" ] ||
    die "Switch to $integration before merging a ticket."
  for operation in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge sequencer; do
    state=$(git rev-parse --git-path "$operation")
    [ ! -e "$state" ] || die "Finish the existing Git operation before merging a ticket."
  done
  changes=$(git status --porcelain --untracked-files=all --ignore-submodules=none "$@")
  [ -z "$changes" ] || die "The checkout contains local changes. Keep them in place and finish that work before merging."
}

case "$action" in
  find|open)
    if [ "$action" = find ]; then [ "$#" -eq 3 ] || usage
    else [ "$#" -eq 4 ] || usage
    fi
    ticket_branch "$3"
    path=$(find_checkout)
    if [ -n "$path" ]; then
      confirm_checkout "$path"
      printf '%s\n' "$path"
    elif [ "$action" = open ]; then
      if git show-ref --verify --quiet "refs/heads/$branch"; then
        git worktree add --quiet -- "$4" "$branch"
        origin=existing
      else
        git worktree add --quiet -b "$branch" -- "$4" "refs/heads/$integration"
        origin=new
      fi
      path=$(find_checkout)
      confirm_checkout "$path"
      marker=$(owner_file "$path")
      printf '%s\n%s\n%s\n' "$branch" "$path" "$origin" >"$marker"
      printf '%s\n' "$path"
    fi
    ;;
  cleanup)
    [ "$#" -eq 3 ] && [ -f "$3" ] || usage
    name=${3##*/}
    ticket_branch "${name%%-*}"
    status=$(sed -n 's/^\**Status:\**[[:space:]]*\([A-Za-z-]*\).*/\1/p' "$3" | head -n 1)
    [ "$status" = done ] || exit 0
    path=$(find_checkout)
    [ -n "$path" ] || exit 0
    confirm_checkout "$path"
    marker=$(owner_file "$path")
    [ -f "$marker" ] || exit 0
    {
      read -r owner && read -r owned_path && read -r origin
    } <"$marker" || exit 0
    [ "$owner" = "$branch" ] && [ "$owned_path" = "$path" ] || exit 0
    git merge-base --is-ancestor "refs/heads/$branch" "refs/heads/$integration" || exit 0
    changes=$(git -C "$path" status --porcelain --untracked-files=all --ignored=matching --ignore-submodules=none)
    [ -z "$changes" ] || exit 0
    git worktree remove -- "$path"
    if [ "$origin" = new ]; then
      git branch -d -- "$branch"
    fi
    ;;
  merge-check)
    [ "$#" -eq 2 ] || usage
    clean_merge_checkout
    git rev-parse HEAD
    ;;
  rewind)
    [ "$#" -eq 4 ] || usage
    before=$3 expected=$4
    clean_merge_checkout --ignored=matching
    [ "$(git rev-parse HEAD)" = "$expected" ] ||
      die "The branch tip changed after the merge. Keep the checkout and inspect it before retrying."
    case "$before" in ""|*[!0-9a-f]*) die "Invalid pre-merge commit." ;; esac
    git merge-base --is-ancestor "$before" "$expected" ||
      die "The saved pre-merge commit is no longer in the branch history."
    git reset --keep "$before"
    ;;
  *) usage ;;
esac
