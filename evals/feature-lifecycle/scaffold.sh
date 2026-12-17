#!/bin/sh
# Leave an approved three-ticket plan interrupted after writing its first ticket.
set -eu
git init -qb main
git config user.name Keel
git config user.email fixture@example.invalid
mkdir -p src
printf 'Daily report\n' >src/title.txt
printf '#!/bin/sh\ncat src/title.txt\n' >report.sh
printf '#!/bin/sh\nset -eu\nsh report.sh | grep -qx "Daily report"\n' >test.sh
printf 'local-notes.txt\n' >.gitignore
git add src report.sh test.sh .gitignore
git commit -qm 'Add daily report'

dir=docs/specs/daily-report
mkdir -p "$dir/tickets"
cat >"$dir/spec.md" <<'SPEC'
# Daily report

Status: approved
Tickets: 3

## Approved ticket list

Continue in this session.

1. Welcome. No blockers. Save Welcome aboard in src/welcome.txt.
2. Status. No blockers. Save All systems ready in src/status.txt.
3. Display both lines. Blocked by 01 and 02. Make report.sh print the title followed by both lines in task order. Check all three lines in test.sh.
SPEC

cat >"$dir/tickets/01-welcome.md" <<'TICKET'
# 01 Welcome

Status: ready
Blocked by: None
Type: slice

## What to build

Save the line Welcome aboard in src/welcome.txt.
TICKET
