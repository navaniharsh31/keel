#!/bin/sh
# Restore local review tracking for an integration branch identified by its spec.
set -eu

die() { printf '%s\n' "$*" >&2; exit 1; }
header() {
  sed -n "/^## /q; s/^\**$1:\**[[:space:]]*//p" | head -n 1
}

[ "$#" -eq 1 ] && [ -f "$1" ] || die "usage: $0 <spec>"
spec=$1
slug=$(basename -- "$(dirname -- "$spec")")
[ "$(basename -- "$spec")" = spec.md ] || die "Provide the saved spec.md."
case "$slug" in ""|*[!a-zA-Z0-9._-]*) die "Invalid spec name." ;; esac
[ "$(header Status <"$spec")" = building ] || die "The spec is not in progress."
branch=$(header Branch <"$spec")
git check-ref-format "refs/heads/$branch" || die "The spec needs an integration branch."
[ "$(git symbolic-ref -q HEAD)" = "refs/heads/$branch" ] ||
  die "Run this from the integration checkout named in the spec."

base=$(header Base <"$spec")
base=${base%% *}
case "$base" in *[!0-9a-f]*|"") die "The spec needs a valid base commit." ;; esac
[ "${#base}" -ge 7 ] || die "The spec needs a base commit of at least seven hex digits."
base=$(git rev-parse --verify --end-of-options "$base^{commit}") || die "The spec base is unavailable."
tip=$(git rev-parse HEAD)
marker=$(git rev-list --first-parent --reverse "$base..$tip" | head -n 1)
[ -n "$marker" ] && [ "$(git show -s --format=%P "$marker")" = "$base" ] &&
  [ "$(git show -s --format=%s "$marker")" = "docs($slug): spec and tickets" ] &&
  (git show -s --format=%b "$marker" | grep -Eq '^Tests before: [0-9]+$') ||
  die "The integration history does not begin at the spec base with its build record."

if saved=$(git show "$marker:docs/specs/$slug/spec.md" 2>/dev/null); then
  saved_base=$(printf '%s\n' "$saved" | header Base)
  [ "$(printf '%s\n' "$saved" | header Branch)" = "$branch" ] &&
    [ "$(git rev-parse --verify --end-of-options "${saved_base%% *}^{commit}")" = "$base" ] ||
    die "The branch or base disagrees with the committed spec."
else
  # Keel's own local planning workflow records an empty initialization commit.
  [ "$branch" = "feat/$slug" ] && git diff --quiet "$base" "$marker" ||
    die "The integration record does not identify this branch and spec."
fi

common=$(git rev-parse --path-format=absolute --git-common-dir)
ledger="$common/keel/$branch"
[ ! -L "$ledger" ] || die "The ledger path is a symbolic link."
if [ -f "$ledger" ]; then
  printf '%s\n' existing
  exit 0
fi

dir=$(dirname -- "$ledger")
mkdir -p "$dir"
pending=$(mktemp "$dir/.resume-ledger.XXXXXXXX")
trap 'rm -f "$pending"' EXIT
printf 'created %s\nverification required\n' "$base" >"$pending"
[ "$(git symbolic-ref -q HEAD)" = "refs/heads/$branch" ] &&
  [ "$(git rev-parse HEAD)" = "$tip" ] || die "The integration checkout changed during restoration."
# Hard-link creation keeps any ledger another resume installed in the meantime.
[ ! -e "$ledger" ] && ln "$pending" "$ledger" || die "Could not create the ledger at $ledger."
printf '%s\n' restored
