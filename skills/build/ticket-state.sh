#!/bin/sh
# Shared by startup and the build preflight. Prints action, done, total and written.
set -eu

[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
spec=$1
set -- "$spec"
for ticket in "$(dirname -- "$spec")"/tickets/*.md; do
  [ -f "$ticket" ] && set -- "$@" "$ticket"
done

report=$(awk '
  FNR == 1 {
    header = 1
    if (NR != 1) {
      id = FILENAME
      sub(/^.*\//, "", id)
      sub(/-.*/, "", id)
      if (id !~ /^[0-9]+$/ || id + 0 < 1 || seen[id + 0]++) invalid = 1
      if (id + 0 > highest) highest = id + 0
      ids[++written] = id
    }
  }
  /^## / { header = 0 }
  !header { next }
  {
    line = $0
    sub(/^\*\*/, "", line)
    sub(/:\*\*/, ":", line)
    if (NR == FNR) {
      if (line ~ /^Tickets:/) {
        sub(/^Tickets:[[:space:]]*/, "", line)
        sub(/[[:space:]]+$/, "", line)
        approved = line
        declared = 1
      }
    } else if (line ~ /^Status:/) {
      sub(/^Status:[[:space:]]*/, "", line)
      sub(/[[:space:]].*$/, "", line)
      status[id] = tolower(line)
    } else if (line ~ /^Blocked by:/) {
      sub(/^Blocked by:[[:space:]]*/, "", line)
      blockers[id] = tolower(line)
    }
  }
  END {
    for (i = 1; i <= written; i++) {
      id = ids[i]
      if (status[id] == "done") done++
      if (status[id] == "blocked") blocked++
      if (status[id] == "in-progress") active++
      if (status[id] != "ready") continue
      n = split(blockers[id], needs, /[,[:space:]]+/)
      for (j = 1; j <= n; j++) {
        if (needs[j] != "" && needs[j] != "none" && status[needs[j]] != "done") break
      }
      if (j > n) ready++
    }
    total = written
    if (declared) {
      if (approved ~ /^[1-9][0-9]*$/) total = approved + 0
      else invalid = 1
      if (highest > total) invalid = 1
    }
    if (declared && (invalid || written > total)) action = "check-tickets"
    else if (written < total) action = "repair-tickets"
    else if (!written) action = "write-tickets"
    else if (done == written) action = "review"
    else if (active || ready) action = "build"
    else if (blocked) action = "blocked"
    else action = "check-tickets"
    printf "%s %d %d %d\n", action, done, total, written
  }
' "$@")

spec_value() {
  sed -n "/^## /q; s/^\**$1:\**[[:space:]]*//p" "$spec" | head -n 1
}

# A done ticket file can precede its merge. Check the integration history
# before offering review, including when startup runs from a different branch.
tickets_integrated() {
  [ "$(spec_value Status | tr '[:upper:]' '[:lower:]')" = building ] || return 0
  spec_dir=$(dirname -- "$spec")
  branch=$(spec_value Branch)
  [ -n "$branch" ] || return 0
  integration=$(git -C "$spec_dir" rev-parse --verify -q "refs/heads/$branch" 2>/dev/null) || return 0
  base=$(spec_value Base)
  range=$integration
  if [ -n "$base" ]; then
    base=${base%% *}
    base=$(git -C "$spec_dir" rev-parse --verify -q --end-of-options "$base^{commit}") || return 1
    range="$base..$integration"
  fi
  subjects=$(git -C "$spec_dir" log --format=%s "$range" --) || return 1
  slug=$(basename -- "$spec_dir")
  shift
  for ticket do
    id=${ticket##*/}
    id=${id%%-*}
    printf '%s\n' "$subjects" | awk -v "prefix=feat($slug): $id " '
      index($0, prefix) == 1 { found = 1; exit }
      END { exit !found }
    ' || return 1
  done
}

case "$report" in
  'review '*) tickets_integrated "$@" || report="build ${report#review }" ;;
esac
printf '%s\n' "$report"
