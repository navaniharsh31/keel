#!/bin/sh
# Tests hooks/session-start.sh against temp repos: no spec, in flight, done, no tickets.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail=0 pass=0

# spec <repo> <slug> <status> [ticket statuses...]
spec() {
  dir="$1/docs/specs/$2"
  mkdir -p "$dir/tickets"
  printf '# Spec: %s\n\nStatus: %s\n' "$2" "$3" >"$dir/spec.md"
  shift 3
  n=0
  for s in "$@"; do
    n=$((n + 1))
    printf '# Ticket %02d\n\n**Status:** %s\n' "$n" "$s" >"$dir/tickets/0$n-t.md"
  done
}

# expect <name> <repo> <pattern or "none">
expect() {
  out=$(CLAUDE_PROJECT_DIR="$2" sh "$root/hooks/session-start.sh")
  case "$out" in "# keel"*) ;; *) echo "FAIL $1: flow.md missing"; fail=$((fail + 1)); return ;; esac
  case "$3" in
    none) case "$out" in *"In flight:"*) ok=0 ;; *) ok=1 ;; esac ;;
    *) case "$out" in *"$3"*) ok=1 ;; *) ok=0 ;; esac ;;
  esac
  if [ "$ok" -eq 1 ]; then echo "ok   $1"; pass=$((pass + 1)); else echo "FAIL $1: $(printf '%s' "$out" | grep 'In flight' || echo 'no In flight line')"; fail=$((fail + 1)); fi
}

mkdir -p "$work/none"
expect "no spec prints only the router" "$work/none" none

spec "$work/flight" tip-calc building done done in-progress ready ready
expect "legacy build can continue" "$work/flight" "In flight: tip-calc (2/5 tasks complete). Continue building with keel:build."

spec "$work/done" tip-calc done done done
expect "a done spec is not in flight" "$work/done" none

spec "$work/history" tip-calc done done done
printf '# Spec: tip-calc\n\nStatus: done\nBase: abc1234\n%s\n' 'This spec is a historical record. Code, GLOSSARY.md and ADRs win on conflict.' >"$work/history/docs/specs/tip-calc/spec.md"
expect "a done spec with the historical-record note is not in flight" "$work/history" none

spec "$work/notickets" dark-mode approved
expect "legacy plan without tickets offers to draft them" "$work/notickets" "Break the plan into tasks with keel:tickets."

spec "$work/short" billing approved ready
printf 'Tickets: 3\n' >>"$work/short/docs/specs/billing/spec.md"
expect "a partially written approved list is repaired before building" "$work/short" "In flight: billing (0/3 tasks complete). Write the remaining approved tasks with keel:tickets."

spec "$work/displaced" billing approved ready ready ready
printf 'Tickets: 3\n' >>"$work/displaced/docs/specs/billing/spec.md"
mv "$work/displaced/docs/specs/billing/tickets/02-t.md" "$work/displaced/docs/specs/billing/tickets/00-t.md"
expect "ticket zero cannot replace an approved ticket" "$work/displaced" "Check the approved task list with keel:tickets."

spec "$work/blocked" billing building done blocked ready
printf 'Tickets: 3\n' >>"$work/blocked/docs/specs/billing/spec.md"
printf '**Blocked by:** 02\n' >>"$work/blocked/docs/specs/billing/tickets/03-t.md"
expect "blocked work asks for the open decision" "$work/blocked" "Resolve the open decisions with keel:build."
printf 'Blocked by: 01\n' >"$work/blocked/docs/specs/billing/tickets/04-t.md"
printf 'Status: ready\n' >>"$work/blocked/docs/specs/billing/tickets/04-t.md"
sed 's/^Tickets: 3$/Tickets: 4/' "$work/blocked/docs/specs/billing/spec.md" >"$work/blocked/spec"
mv "$work/blocked/spec" "$work/blocked/docs/specs/billing/spec.md"
expect "an independent ready ticket can proceed past a blocked ticket" "$work/blocked" "Continue building with keel:build."

spec "$work/review" billing building done done done
printf 'Tickets: 3\n' >>"$work/review/docs/specs/billing/spec.md"
expect "all finished tickets proceed to review" "$work/review" "Check review and test evidence with keel:build."

spec "$work/unmerged" billing building done
git -C "$work/unmerged" init -q -b main
git -C "$work/unmerged" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
base=$(git -C "$work/unmerged" rev-parse HEAD)
printf 'Tickets: 1\nBranch: feat/billing\nBase: %s (main)\n' "$base" >>"$work/unmerged/docs/specs/billing/spec.md"
git -C "$work/unmerged" switch -qc feat/billing
git -C "$work/unmerged" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'docs(billing): spec and tickets'
git -C "$work/unmerged" switch -qc feat/billing-01
git -C "$work/unmerged" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'feat(billing): 01 Close the meter'
git -C "$work/unmerged" switch -q main
expect "a finished ticket still on its own branch needs integration" "$work/unmerged" "Continue building with keel:build."
git -C "$work/unmerged" switch -q feat/billing
git -C "$work/unmerged" -c user.name=t -c user.email=t@t merge -q --no-ff feat/billing-01
expect "the same finished ticket proceeds to review once integrated" "$work/unmerged" "Check review and test evidence with keel:build."

spec "$work/draft" billing draft
expect "a draft spec is not in flight" "$work/draft" none

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
sh "$root/scripts/test-build-worktree.sh"
sh "$root/scripts/test-feature-lifecycle.sh"
