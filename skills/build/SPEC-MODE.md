# Build: spec mode

Read by keel:build when it is called with a spec. Steps 1 and 2 pick the entry; then run steps 3 to 6, and end with the Finish steps in [SKILL.md](SKILL.md).

## Verify the approved tickets

Run `sh <this skill's directory>/ticket-state.sh <spec>` at every entry. It prints the next action, done count, expected count, and file count. For `repair-tickets`, call the Skill tool with "keel:tickets" to restore the missing files from the approved list before continuing. For `check-tickets`, verify the files and edges against the approved list, repairing only an unambiguous discrepancy. `write-tickets` is a legacy spec with no ticket files yet and goes to keel:tickets. Specs with files but no recorded count use the materialized list.

## 1. Preflight (first entry, spec `Status: approved`)

- The working tree may hold only keel's own uncommitted artifacts (`docs/specs/<slug>/`, `GLOSSARY.md`, `docs/adr/`). Anything else: stop and ask.
- Discover the check commands. Run the full suite once and note its test count (the "before" number). A red suite here is pre-existing: stop and ask.
- Note the branch you started on as the **starting branch**. The **integration branch** is `feat/<slug>` (or follow the repo's existing branch naming if it has one).
- In spec.md set `Status: building`, `Branch: <integration branch>`, and `Base: <short SHA of the starting HEAD> (<starting branch>)`.
- In one Bash call, create the integration branch from `HEAD` with its ledger, `sh <this skill's directory>/../review/new-branch.sh <integration branch>`, and commit the spec, tickets, and glossary/ADR changes as `docs(<slug>): spec and tickets`, with `Tests before: <N>` in the commit body. Ticket branches get no ledger: step 3 creates them with `git worktree add`.

Done when the integration branch exists and that commit is its tip.

## 2. Resume (re-entry, spec `Status: building`)

The branches are the truth. Locate the integration checkout using `git worktree list --porcelain` and work there if it already exists. Only switch a different checkout if it has no staged, unstaged, or untracked changes. Use `git checkout --no-overwrite-ignore <integration branch>` to protect ignored files as well. Read the "before" count from the body of the `docs(<slug>): spec and tickets` commit. If the local ledger is missing, run `sh <this skill's directory>/../review/resume-ledger.sh <spec>` in this checkout. A restored ledger requires fresh review here, including when all tickets are already done. If the helper cannot establish the branch and its base from the initialization commit, leave local tracking untouched and resolve the history before finishing. For each ticket marked `in-progress` or `done`, find its `feat(<slug>): <NN> ` commit:

- On the integration branch: the ticket is done.
- Only on its ticket branch: dispatch its merger when the integration checkout is clean.
- Nowhere: resume unfinished work at its original location, as described below. A `done` header with no matching commit needs reconciliation before moving to review.

If uncommitted work belongs to the in-progress ticket that used the integration checkout, continue that ticket there and finish it before merging. If the owner of work in the integration checkout is unclear, preserve the changes and resolve the ambiguity before merging. Tickets marked `blocked` carry their question in Notes and rejoin the blocked protocol below.

Done when each interrupted ticket is identified as merged, ready to merge, or assigned its original checkout or branch for implementation.

## 3. Frontier loop

The **frontier** is every `ready` ticket whose blockers are all `done`. Repeat until every ticket is `done`:

- **Bookkeeping commit.** Before each dispatch wave, write every header change since the last one (`in-progress` for the tickets about to go, `blocked` or `ready` transitions with their Notes, `Commit: <SHA>` on tickets that finished) and commit as `chore(<slug>): dispatch <NN, NN>`. This keeps the tree clean for merges and worktrees.
- **Existing ticket checkout or branch:** Before the fresh placement rules, run `sh <this skill's directory>/worktree.sh find <integration branch> <NN>` and check for the local `<integration branch>-<NN>` ref. Reuse the checkout including its edits. When the ref exists without a checkout, use `worktree.sh open <integration branch> <NN> <path>` to reattach it at its existing commit. If Git still registers an unavailable checkout, preserve its registration and resolve the location. When the interrupted ticket holds work in the integration checkout, continue it there.
- **One fresh ticket, nothing else in flight:** dispatch one implementer subagent on the integration branch itself.
- **Otherwise:** for each fresh frontier ticket, up to 3 in flight at once, use `worktree.sh open <integration branch> <NN> <path>` with the harness's worktree location (default: `<repo>-keel-<slug>-<NN>` beside the repository). This records ownership for cleanup. Dispatch implementers in parallel where the harness allows.
- Build each implementer prompt from [IMPLEMENTER.md](IMPLEMENTER.md): context pointers, never copies, except the hard constraints, which you quote word for word from the spec.
- **When an implementer reports done** from a worktree, dispatch a merger subagent from [MERGER.md](MERGER.md), one merger at a time, after the integration checkout is available and clean. After a green merge and recording `Status: done` in the integration ticket, run `worktree.sh cleanup <integration branch> <ticket-file>`. Then recompute the frontier and dispatch newly unblocked tickets.
- **Blocked protocol.** An implementer that reports `BLOCKED: <question>` has guessed nothing. Set its ticket to `blocked` with the question in its Notes, and keep working the rest of the frontier. When nothing else can move, put every open question to the user at once (an unplanned stop), set each ticket back to `ready` with the answer in its Notes, and re-dispatch it into its existing worktree with the answer in `Continue from:`.
- An implementer or merger that reports `RED:` after a real attempt is an unplanned stop: show the failing tests and ask. A merger's `RED:` reports whether it safely restored the prior tip or preserved unexpected changes for inspection. Keep the ticket branch and worktree for the retry.

Done when every ticket is `done` on the integration branch and the full suite is green there.

## 4. Review

For a legacy ledger, follow [LEDGER.md](../review/LEDGER.md) to upgrade before review. Call the Skill tool with "keel:review" with the fixed point = the `Base:` SHA and the spec path. Keep the reviewed commit SHA. Done when its summary line gives a count and a worst issue per axis.

## 5. Fix

Dispatch one fixer subagent with the review report, the spec path, the ledger path, and the check commands. **Fixer brief:**

1. Before changing code, reproduce or refute every finding in the ledger, including `C` findings, in one scratch script outside the tree, run once.
2. Fix what you reproduced.
3. Write one disposition line per finding in the forms and by the rules of `<this skill's directory>/../review/SKILL.md` step 6 (and its LEDGER.md before refuting).
4. Keep existing tests and test config as they are, except where a test's expectation is what the work changes (keel:tdd's probes rule, with a reason in your report). Getting green is never that reason; if a test looks wrong, report `BLOCKED:`.
5. In one Bash call under `set -o pipefail`, run the full suite `&&` commit as `fix(<slug>): review findings` (if files changed) `&&` append the dispositions. Report the fix commit SHA for final verification. If the suite stays red after a real attempt, report `RED:` with the failing tests.
6. Report in 150 words or fewer, with every escalated question.

A fixer that reports `BLOCKED:`, `RED:` or an escalated finding is an unplanned stop: show it and ask, then write each answer to the ledger as keel:review's step 6 says.

Done when the fixer reports green and every finding id is fixed or refuted in the ledger.

## 6. Close the spec

Set the spec's `Status: done` with the header line `This spec is a historical record. Code, GLOSSARY.md and ADRs win on conflict.` below `Base:`, add the last `Commit:` notes, and commit as `docs(<slug>): done` where planning files are tracked. Keep the SHA of each closing commit. Then run Finish in SKILL.md, including checks after retro.
