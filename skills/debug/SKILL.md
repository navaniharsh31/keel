---
name: debug
description: Reproduces a failure or slowdown, isolates the cause, and tests the fix. Applies to broken behavior, flaky tests, and regressions.
---

# Debug

Skip a phase only when explicitly justified.

**Redact every secret** you show (commands, outputs, artifacts) as `<REDACTED>`: build loops against env vars, quote only an artifact's signal lines, and if redacted output can't diagnose the bug, ask.

## Phase 1: Build a feedback loop

**This is the skill.** A **tight** pass/fail signal that goes red on _this_ bug finds the cause: spend disproportionate effort here and refuse to give up. Reach first for a failing test at a seam that reaches the bug. If that isn't tight at once, **read [LOOPS.md](LOOPS.md)**: nine more kinds of loop, tightening, flaky bugs, and what to do when none can be built.

Done when you have **already run** **one command** (show it and its output, redacted) that is:

- [ ] **Red-capable**: it drives the real bug path and asserts the **user's exact symptom**, not "no error".
- [ ] **Deterministic**: same verdict every run (flaky bugs: a pinned, high reproduction rate).
- [ ] **Fast**: seconds, not minutes.
- [ ] **Agent-runnable**: unattended; a human only via `hitl-loop.template.sh`.

No red-capable command, no Phase 2: theorising from code first is the failure this skill prevents.

## Phase 2: Reproduce + minimise

Run the loop red. Confirm it shows the **user's** failure, not a nearby one, across runs, and capture the exact symptom. Then **minimise**: cut inputs, callers, config, data and steps one at a time, re-running after each, until every remaining element is load-bearing.

### Boundary decision

The fix answers to one rule, settled after the loop is red and before the fix.

**Read first**: the code around the input or state the bug touches, then every existing parser, validator, guard or invariant for the same thing, found by concept (its name, its spec, the type it produces), not by the bug's idiom, which finds more copies of the bug. Read the input's own spec (standard, schema, docs) too. A wide search goes to a sub-agent.

**Then ask one question**, the boundary decision, in this shape, before any edit to source:

```
What should happen here?
Expected behavior: <one exact rule about valid inputs, stable identity, or an enforced limit>
Cases it accepts or preserves: <representative cases near the repro>
Cases it rejects or changes: <a case for each part of the rule, including empty or invalid input where applicable>
Existing rule: <file:line of the rule you will use, or where you checked>
A) <first behavior and its trade-off>
B) <second behavior and its trade-off>
I recommend <letter> because <the project behavior it protects>.
```

Recommend the strictest option the repo's own rules or the input's spec support; a stricter repo rule beats the spec. Always show this in plain text before asking or editing source. In AskUserQuestion use the same details in each preview and put the recommendation first. Without it, proceed with the stated recommendation.

Its accepted and rejected cases are the **near-misses**, each a case in the Phase 5 test. A looser rule elsewhere is a follow-up, named in the commit message and listed for the retro. It never loosens the fix: the changed path follows the decision.

## Phase 3: Hypothesise

List the plausible causes, ranked, with a prediction and a check that could rule out each one. Use enough hypotheses to cover real uncertainty. Show the likely causes and the next check before testing without waiting for an answer.

## Phase 4: Instrument

Each probe tests one prediction, **changing one variable at a time**. **Tag every debug log** with a unique prefix (`[DEBUG-a4f2]`). Before adding logs, or for a performance regression, read [LOOPS.md](LOOPS.md#instrumenting): tool preference and the perf branch.

## Phase 5: Fix + regression test

Call the Skill tool with "keel:tdd" and write the regression test **before the fix**, at a **correct seam**: where it exercises the **real bug pattern** as it occurs at the call site, not shallower (one caller when the bug needs several, a unit test that can't replay the chain). **If no correct seam exists, that is the finding**: flag it for the retro.

1. Turn the minimised repro and the near-misses into the failing regression test.
2. Watch it fail. Red forced by mutating code or a fixture: `diff` against a pristine copy to prove it landed.
3. Apply the fix, enforcing the boundary decision.
4. Watch it pass, then re-run the Phase 1 loop on the original, un-minimised scenario.

## Phase 6: Cleanup

- [ ] The original repro is gone, and the regression test passes (or the missing seam is documented)
- [ ] keel:tdd was loaded, and the regression test went red before the fix
- [ ] Every `[DEBUG-...]` log removed (`grep` the prefix); throwaway prototypes deleted or moved to a marked debug location
- [ ] The confirmed hypothesis is in the commit or PR message

## Phase 7: Commit, review, finish

1. In one Bash call under `set -o pipefail`, run the repo's lint, typecheck and full suite (found as keel:build does), all green, then, from the current branch (the **starting branch**), `sh <this skill's directory>/../review/new-branch.sh fix/<slug>`, which also writes its ledger, and commit the fix and regression test there.
2. Show the Phase 1 loop red before, green after.
3. Call the Skill tool with "keel:review", fixed point the starting branch's `HEAD`, spec the boundary decision, the bug report and the confirmed hypothesis.
4. Reproduce or refute every finding in one scratch script outside the tree, run once, and fix what you reproduced. Then, in one Bash call under `set -o pipefail`, re-run step 1's checks, commit any change as `fix(<slug>): review findings`, and append every disposition (keel:review's step 6; escalated ones await the user).
5. Ask through `AskUserQuestion` on its own, "What should I do with the finished branch?" Offer *Merge into <starting branch> locally* / *Push and open a <draft, if applicable> pull request* / *Leave the branch as is*. In each preview, name the branch and explain the action. Follow the plain-text fallback where needed. Wait for an explicit action before merging or pushing. If there is a concrete prevention idea, add one sentence to each preview and invite the user to ask how to prevent a repeat. An explicit request for prevention ideas (including "retro") calls the Skill tool with "keel:retro", before any finish action selected in the same reply. Ask the finish question again when no action was selected.
6. A merge is one Bash call, `git checkout <starting branch> && git merge --no-ff fix/<slug> && git diff --quiet fix/<slug> HEAD`; re-run the full suite only when the diff check fails: an identical tree is already tested.
