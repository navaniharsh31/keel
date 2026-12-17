#!/bin/sh
# Shared by startup and the build preflight. Prints action, done, total and written.
set -eu

[ "$#" -eq 1 ] && [ -f "$1" ] || exit 2
spec=$1
set -- "$spec"
for ticket in "$(dirname -- "$spec")"/tickets/*.md; do
  [ -f "$ticket" ] && set -- "$@" "$ticket"
done

awk '
  FNR == 1 {
    header = 1
    if (NR != 1) {
      id = FILENAME
      sub(/^.*\//, "", id)
      sub(/-.*/, "", id)
      if (id !~ /^[0-9]+$/ || seen[id + 0]++) invalid = 1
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
' "$@"
