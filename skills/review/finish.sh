#!/bin/sh
# Tie successful checks to the committed tree and recheck a different merge tree.
set -eu

die() { printf '%s\n' "$*" >&2; exit 1; }
usage() {
  die "usage: $0 ready <tested-tree> | $0 verify <review-or-waiver-commit> [<follow-up-commit> ...] -- <checks> [args...] | check-merge <tested-tree> -- <suite> [args...]"
}
clean() {
  changes=$(git status --porcelain --untracked-files=all --ignore-submodules=none)
  [ -z "$changes" ] || die "The checkout has uncommitted changes. Finish or preserve them before verification."
}
commit_id() {
  case "$1" in ""|*[!0-9a-f]*) die "Use the pinned commit SHA." ;; esac
  [ "${#1}" -ge 7 ] || die "Use the pinned commit SHA."
  git rev-parse --verify --end-of-options "$1^{commit}"
}
unchanged() {
  [ "$(git rev-parse HEAD)" = "$tip" ] &&
    [ "$(git symbolic-ref -q HEAD)" = "$ref" ] ||
    die "The checkout changed during verification. Check the current tree again."
  clean
}

review_state() {
  state=$(ledger_state "$1")
  case "$state" in
    "verify "*) state=${state#verify } ;;
    *) die "Complete the review evidence before finishing: $state" ;;
  esac
  problem=$(verify_tree . "$tip" "$state")
  [ -z "$problem" ] || die "Complete the review evidence before finishing: $problem"
}

load_ledger() {
  review_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
  . "$review_dir/ledger-state.sh"
  common=$(git rev-parse --path-format=absolute --git-common-dir)
  ledger="$common/keel/${ref#refs/heads/}"
  [ -f "$ledger" ] && [ ! -L "$ledger" ] || die "No usable ledger for ${ref#refs/heads/}."
}

[ "$#" -ge 2 ] || usage
action=$1 evidence=$2
shift 2
ref=$(git symbolic-ref -q HEAD) || die "Check out the branch before verifying it."
tip=$(git rev-parse HEAD)
tree=$(git rev-parse "$tip^{tree}")
clean

case "$action" in
  ready)
    [ "$#" -eq 0 ] || usage
    [ "$tree" = "$evidence" ] || die "The branch tree changed. Verify its current review and checks."
    load_ledger
    review_state "$ledger"
    unchanged
    ;;
  check-merge)
    [ "$#" -ge 2 ] && [ "$1" = -- ] || usage
    shift
    case "$evidence" in ""|*[!0-9a-f]*) die "Use the full verified tree SHA." ;; esac
    [ "${#evidence}" -eq "${#tree}" ] &&
      [ "$(git cat-file -t "$evidence")" = tree ] || die "Use the full verified tree SHA."
    if [ "$tree" = "$evidence" ]; then
      printf 'Reused checks for merge tree %s\n' "$tree"
    else
      "$@"
      unchanged
    fi
    ;;
  verify)
    reviewed=$(commit_id "$evidence")
    previous=$reviewed
    while [ "$#" -gt 0 ] && [ "$1" != -- ]; do
      next=$(commit_id "$1")
      [ "$(git show -s --format=%P "$next")" = "$previous" ] ||
        die "Unexpected commits since review. Review the current changes."
      previous=$next
      shift
    done
    [ "$#" -ge 2 ] || usage
    shift
    [ "$previous" = "$tip" ] || die "Unexpected commits since review. Review the current changes."

    load_ledger
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' EXIT
    cp "$ledger" "$scratch/before"
    cp "$scratch/before" "$scratch/candidate"
    printf 'verified %s\n' "$tree" >>"$scratch/candidate"
    review_state "$scratch/candidate"
    recorded_review=$(printf '%s\n' "$state" | cut -d ' ' -f 2)
    if [ "$recorded_review" != - ]; then
      [ "$(commit_id "$recorded_review")" = "$reviewed" ] ||
        die "The recorded review does not match the commit you reviewed."
    fi

    "$@"
    unchanged
    cmp -s "$ledger" "$scratch/before" ||
      die "The ledger changed during checks. Verify its current evidence again."
    printf 'verified %s\n' "$tree" >>"$ledger"
    printf 'Verified %s\n' "$tree"
    ;;
  *) usage ;;
esac
