<h1 align="center">Keel</h1>

<p align="center"><strong>Plan, build, and review code.</strong></p>

<p align="center">
<a href="https://github.com/navaniharsh31/keel/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/navaniharsh31/keel/actions/workflows/ci.yml/badge.svg"></a>
<a href="https://github.com/navaniharsh31/keel/releases"><img alt="Release" src="https://img.shields.io/github/v/release/navaniharsh31/keel"></a>
<a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue.svg"></a>
<img alt="Claude Code plugin" src="https://img.shields.io/badge/Claude_Code-plugin-d97757">
</p>

Tell your coding agent what you want to change. Keel uses the same skills in Claude Code, Codex, and OpenCode to match the amount of planning to the work.

- “Fix the typo in the setup guide.” Keel makes the edit.
- “Export crashes when the list is empty.” Keel reproduces the crash, asks what should happen, and tests the fix.
- “Let customers export their invoices.” Keel helps you decide what to include, plans the work, and builds it on a separate branch.

For larger changes you confirm the scope, tests, written plan, and task list. After tests and review, you decide what to do with the branch.

## Contents

[Install](#install) · [Example](#example-invoice-export) · [The flow](#the-flow) · [Decisions](#decisions) · [State](#state-lives-in-your-repo) · [Long sessions](#long-sessions) · [Other harnesses](#other-harnesses) · [Contributing](#contributing) · [Credits](#credits)

## Install

### Claude Code (full support)

```sh
claude plugin marketplace add navaniharsh31/keel
claude plugin install keel@keel
```

Update later with `claude plugin marketplace update keel && claude plugin update keel@keel`.

Start a new chat in your repository and describe what you want to do.

**Disable superpowers while using keel.** Both plugins inject a SessionStart router, and two routers fight over every request. Disable it per project in `.claude/settings.json`:

```json
{ "enabledPlugins": { "superpowers@claude-plugins-official": false } }
```

(or `claude plugin disable superpowers@claude-plugins-official` to turn it off everywhere).

Other harnesses are covered in [Other harnesses](#other-harnesses).

## Example invoice export

Say “Let customers export their invoices.” Keel checks how invoices work and asks which rows to include. Here is what you might see next.

| What Keel asks you to decide | Choices |
|---|---|
| Export all rows that match the filters, including rows on other pages, from the customer's account. Does that match what you want? | Write a plan first · Build now for a small change · Change the scope |
| Check the downloaded file for matching rows, account access, and an empty result. Are these the right tests? | Use these tests · Change the tests |
| The plan covers the download format, access rules, and empty results. Does it cover what you want? | Approve the plan · Revise the plan |
| Build a working download first. Then add filters and handle empty results in parallel. Does that order work? | Approve the tasks · Split a task · Combine tasks · Change the order |
| Where should I start building? | New chat · Stay here |
| The changes are reviewed and tested on `feat/invoice-export`. What should I do with it? | Merge into main locally · Push and open a draft pull request · Leave the branch as is |

After a pause, you can say “Continue the invoice export from `docs/specs/invoice-export/spec.md`.” Keel reads the saved work and picks up where it left off.

## The flow

```
user describes work
      │
      ▼  flow.md picks a route
 ┌─────────────┬──────────────┬───────────────┬──────────────┬─────────────┐
 Trivial       Bug            Change          Feature        No repo
 just do it    keel:debug     keel:grill      main flow      keel:grill
               → keel:review  → G1            ↓              (stateless)
               → finish       → keel:build inline
                                ↓
 MAIN FLOW (steps 1–3 in one unbroken context window)
 1. keel:grill  (+ keel:domain: GLOSSARY.md, ADRs)
      detour: unsettleable question → keel:prototype on a prototype/<name> worktree
      ── G1  Confirm scope
 2. keel:spec   ── G2  Confirm tests   (write spec)   ── G3  Approve the plan
 3. keel:tickets ── G4  Approve the tasks and choose where to build
      fresh session: prints a one-line prompt → /clear → paste
 ═══════════ autonomous from here ═══════════
 4. keel:build  feat/<slug> → frontier loop → implementer subagents (each drives keel:tdd)
                → merger subagent per parallel ticket → keel:review (two axes) → fixer subagent
                → keel:retro → finish: merge locally / push and open a pull request / keep the branch
```

| Skill | What it does |
|---|---|
| `keel:grill` | Clarifies the goal and asks about choices that affect the result |
| `keel:domain` | Records project terms and important design decisions |
| `keel:spec` | Writes the feature plan and explains how to test it |
| `keel:tickets` | Splits the plan into tasks and shows which can run in parallel |
| `keel:build` | Builds or resumes the change, runs tests, and arranges review |
| `keel:tdd` | Starts each agreed behavior with a failing test |
| `keel:review` | Checks that the work meets its goals and follows project standards |
| `keel:retro` | Suggests checks or project guidance that could prevent a repeat |
| `keel:debug` | Reproduces a failure, finds the cause, and tests the fix |
| `keel:prototype` | Tries an idea in a disposable demo |
| `keel:pr` | Writes a pull request description with evidence and risks |
| `keel:handoff` | Saves progress and supplies a prompt for a new chat |

## Decisions

The labels G1 to G4 refer to the scope, tests, plan, and tasks in the example. Keel shows the details for each choice. When questions appear as a numbered list, answer with the option you want. Name the specific action to authorize a merge or push.

For a bug, Keel shows the expected behavior and examples before editing source. When the client has no question tool, Keel shows its recommendation and proceeds with it. You can ask “How can we prevent this next time?” to see suggestions. Keel applies only the suggestions you select.

**The merge guard.** A hook (`hooks/merge-guard.sh`) checks recognizable local merge, pull, branch delete, push and PR commands for branches with a Keel ledger. It requires recorded review and resolved findings, or an explicit waiver in the user's words. New and upgraded ledgers also require a passing check record for the Git tree being shipped. Name the PR head when you know it. With a PR number or URL, the guard can check the current local branch, and identifying the remote head requires a separate lookup. The [ledger format](skills/review/LEDGER.md) covers verification and existing records.

## State lives in your repo

```
GLOSSARY.md                              # keel:domain, created lazily
CODING_STANDARDS.md                      # keel:retro, judgement-call rules only
docs/adr/0001-slug.md                    # keel:domain
docs/specs/<slug>/spec.md                # Status: draft | approved | building | done
docs/specs/<slug>/tickets/01-<slug>.md   # Status: ready | in-progress | done | blocked
```

Keel can pick up after a crash, `/clear`, or a new day. It checks the saved plan, task files, and Git state to explain what is ready and what still needs a decision.

## Long sessions

Answers get worse as a context window fills ([context rot](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)), so keel watches the session size. A hook runs when you send a message and after each question or subagent returns. It reads the current size from the transcript and sends the agent one note when the session passes 100k tokens, and a firmer one at 140k. The bands are absolute token counts, not a share of the window, because quality drops with length even in a 1M window.

When you approve the tasks, Keel recommends starting the build in a new chat. Open one in the same repository, or run `/clear`, and use the continuation prompt Keel provides. The saved plan and tasks carry the decisions into the new chat.

If a chat grows long during another phase, Keel offers to save the progress and give you a prompt for a fresh chat. Set `KEEL_CONTEXT_SOFT` and `KEEL_CONTEXT_HARD` (in tokens) to adjust Claude Code's warnings. Other hosts can offer a handoff at the next decision point.

## Other harnesses

The skills are written once, in Claude Code's terms. flow.md carries a short translation table (skill loader, question tool, subagent tool) for everything else.

Claude Code and Codex's bundled hooks run the merge guard. OpenCode and the legacy Codex router use the ledger as workflow guidance.

### Codex (native install verified on CLI 0.177.4)

```sh
codex plugin marketplace add navaniharsh31/keel
codex plugin add keel@keel
```

Run `/hooks` in Codex to review and trust Keel's bundled hook definitions, then start a fresh session. The plugin supplies the `keel:<name>` skills, the router, and the command guard. If you previously installed the separate router, remove Keel's `SessionStart` entry from your user or project `hooks.json` so the router runs once. Decisions use numbered choices when the structured question tool is unavailable. The [installation smoke test](evals/README.md#codex-native-install-verified-on-2026-12-17) records the observed behavior. See also the [Codex hook guide](https://learn.chatgpt.com/docs/hooks).

Use the following legacy fallback only if your Codex version cannot load the plugin's bundled hooks. The manual router was tested on CLI 0.142.3.

```sh
git clone https://github.com/navaniharsh31/keel ~/keel
~/keel/scripts/install.sh codex ~/.codex   # or <repo>/.codex
```

This adds the router to `hooks.json`. Review and trust it with `/hooks`.

### OpenCode (tested on 1.18.30 and 2.0.20)

```sh
git clone https://github.com/navaniharsh31/keel ~/keel
~/keel/scripts/install.sh opencode ~/.config/opencode   # or <repo>/.opencode
```

This installs the skills as `keel-<name>` (OpenCode has no plugin namespaces) and a plugin, `plugins/keel.js`, that adds the router to the system prompt on every request. Gates use OpenCode's `question` tool.

### Anything that reads `.agents/skills` (Cursor, Gemini CLI, Copilot, Amp, Pi: best effort, untested)

```sh
git clone https://github.com/navaniharsh31/keel ~/keel
~/keel/scripts/install.sh agents ~/.agents/skills
```

It prints a short paragraph to paste into your `AGENTS.md`, so the router loads without a hook.

## Contributing

Issues and PRs are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md) for setup, the checks, and the house rules, and [CHANGELOG.md](CHANGELOG.md) for what changed. The short version:

- `scripts/lint.sh`: references resolve, SKILL.md frontmatter is strict YAML (needs PyYAML), SKILL.md ≤ 120 lines, flow.md ≤ 450 words, no em-dashes, and a word budget over the files each path always loads (Bug ≤ 2.9k, Change ≤ 3.4k).
- `scripts/test-session-start.sh`, `scripts/test-context-check.sh` and `scripts/test-merge-guard.sh`: the three hooks.
- `scripts/test-new-branch.sh`: the script that makes a keel branch and its ledger, and the merge guard holding that branch until review.
- `scripts/test-graders.sh`: each eval regex grader against small pass and fail fixtures, with no API spend.
- `scripts/validate.sh`: strict validation of the marketplace and the plugin.
- `evals/`: trigger-correctness and regression suite (`claude plugin eval`); see [evals/README.md](evals/README.md).

keel follows the [Contributor Covenant](CODE_OF_CONDUCT.md). Report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md).

## Credits

- **[Matt Pocock](https://github.com/mattpocock/skills)**: keel's skills are adapted from his `grilling`, `domain-modeling`, `to-spec`, `to-tickets`, `implement-spec`, `implement`, `tdd`, `codebase-design`, `code-review`, `pr`, `retro`, `prototype`, `diagnosing-bugs` and `handoff`, keeping his leading words, and his wording wherever keel doesn't need to differ or to fit its word budget. MIT licensed; see [LICENSE](LICENSE).
- **[Dex Horthy](https://github.com/dexhorthy) / [Humanlayer](https://github.com/humanlayer/skills)**: the PR Summary visuals in `keel:pr` come from his `show-me` skill.
- **[compound-engineering](https://github.com/EveryInc/compound-engineering-plugin)** (Every): the Spec reviewer's break attempts in `keel:review` adapt its adversarial reviewer's failure scenarios, and the line naming an existing guard and whether the change is looser or stricter adapts its "reference an existing guard". The finding bar (a probe or a quoted line proves each finding, zero findings is valid, unproven concerns go to `## Residual risks`) adapts its reviewer calibration and residual-risk list. MIT licensed.
- **[BMAD-METHOD](https://github.com/bmad-code-org/BMAD-METHOD)**: the refutation rule in `keel:review`'s ledger (a true fact about nearby code that doesn't disprove a finding is not a refutation; no finding is silently skipped) adapts its review triage. MIT licensed; BMad is a trademark of BMad Code, LLC, named here only as a credit.
- **[Jesse Vincent](https://github.com/obra) / [superpowers](https://github.com/obra/superpowers)**: the ledger's one disposition per finding adapts its "a silent discard is forbidden", and `keel:tdd`'s "existing tests are probes" adapts its "Test fails? Fix code, not test", with a written reason allowed when the work changes a test's expectation. MIT licensed.
- **[spec-kit](https://github.com/github/spec-kit)** (GitHub): `keel:grill`'s option costs and recommendation rule adapt its clarify command's "Recommended: Option X" format. MIT licensed.

## License

[MIT](LICENSE). keel is a derived work of Matt Pocock's skills, also MIT; see [NOTICE](NOTICE).
