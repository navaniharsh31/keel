---
name: build
description: Implements an agreed change or resumes approved tasks from a saved plan. Includes tests, review, and local commits.
---

# Build

Autonomous from here: between the start and the finish question, stop only for flow.md's stops.

**Check commands** (install, typecheck, lint, single test file, full suite): discover them from the repo every time (`package.json` scripts, a Makefile, the CI workflow), hold them and pass them on.

**Spec mode**, when called with a spec (`docs/specs/<slug>/spec.md`, approved or building): read [SPEC-MODE.md](SPEC-MODE.md) now and follow it (preflight or resume, the frontier loop, review, the fixer), then run Finish. **Inline mode**, called from G1 with no spec, is below.

## Inline mode

1. **Preflight.** The tree may hold only grilling's `GLOSSARY.md` and `docs/adr/` changes; anything else, stop and ask. Note the current branch as the **starting branch** and its `HEAD` as the fixed point. No suite run here.
2. **Build.** Call the Skill tool with "keel:tdd" and build at the seams agreed during grilling. Typecheck and run single test files often. At the end, in one Bash call under `set -o pipefail`, run lint and the full suite and, only if green (`&&`), create `feat/<slug>` and its ledger with `sh <this skill's directory>/../review/new-branch.sh feat/<slug>`, commit any glossary/ADR changes as `docs(<slug>): glossary and ADRs`, and commit the rest as `feat(<slug>): <summary>`. If the suite is red, nothing is committed yet: run the failing tests at the fixed point (`git stash -u`, run, `git stash pop`); failures there too are pre-existing, reported in the summary and not fixed. Fix the rest, then create the branch and commit. Done when the commit exists on `feat/<slug>` and the suite is green apart from pre-existing failures.
3. **Review.** Call the Skill tool with "keel:review" with the noted fixed point; the Spec axis gets the G1 summary as its spec. Done when its summary line gives a count and a worst issue per axis. Reviewing the diff yourself is not this step.
4. **Fix**, in this session with no fixer subagent. Before changing code, reproduce or refute every finding (`C` included) in one scratch script outside the tree, run once; fix what you reproduced; put each escalated one to the user. Keep existing tests and test config except as keel:tdd's probes rule allows, with a reason in your summary; getting green is never that reason, and a test that looks wrong is a question for the user. Run the full suite `&&` commit changes as `fix(<slug>): review findings` `&&` append dispositions in one Bash call with `set -o pipefail`. Keep the reviewed and fix commit SHAs. Done when the suite is green and every finding id is fixed or refuted in the ledger.
5. Run **Finish**.

## Finish

1. Give the summary, with evidence: tickets done (spec mode), test count before → after (inline mode: the tests the diff added, and any pre-existing failures), the full-suite output line, review findings per axis from the ledger (fixed / refuted / escalated), and each refuted or escalated item's evidence or outcome.
2. Spec mode: call the Skill tool with "keel:retro"; its commits land on the feature branch. Inline mode: If there is a concrete prevention idea, add one sentence to each preview and invite the user to ask how to prevent a repeat. An explicit request for prevention ideas (including "retro") calls the Skill tool with "keel:retro", before any finish action selected in the same reply. Ask the finish question again when no action was selected.
3. Verify after retro and final records. Run the required checks through [FINISH.md](../review/FINISH.md) and keep the verified tree SHA. If an optional retro changes the tree after this step, verify again.
4. Ask through `AskUserQuestion` on its own, "What should I do with the finished branch?" Offer *Merge into <starting branch> locally* / *Push and open a <draft, if applicable> pull request* / *Leave the branch as is*. In each preview, name the branch and explain the action. Follow the plain-text fallback where needed. Wait for an explicit action before merging or pushing. Before merging or posting a PR, follow [FINISH.md](../review/FINISH.md). Use the Skill tool with "keel:pr" for a PR body.
5. In spec mode, run `worktree.sh cleanup <integration> <ticket-file>` for this build's done tickets. Report preserved worktrees.

Done when the user's pick is carried out and eligible ticket checkouts are removed.

## Done

- [ ] Every ticket is `done` (spec mode) and the full suite is green on the feature branch, apart from pre-existing failures (inline mode).
- [ ] keel:tdd was loaded, and every new test went red first.
- [ ] The ledger records the verified tree and complete review evidence or a valid waiver.
- [ ] The spec says `Status: done` and retro has run (spec mode), and the user's finish pick is carried out.
