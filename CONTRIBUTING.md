# Contributing to keel

Thanks for helping. keel is small on purpose: twelve skills, one router, three hooks. Most good changes are a sharper sentence in a skill, not a new file.

## Setup

```sh
git clone https://github.com/navaniharsh31/keel
cd keel
claude plugin marketplace add "$PWD"
claude plugin install keel@keel
```

`scripts/lint.sh` needs `python3` with PyYAML (`pip install pyyaml`).

Edits to skills or `hooks/flow.md` take effect only in a **new** session: Claude Code reads them when a session starts. Disable superpowers (or any other SessionStart router) while you test, because two routers fight over every request.

## Checks

Run these before opening a PR. CI runs the first seven.

| Command | What it checks |
|---|---|
| `scripts/lint.sh` | every `keel:<name>` reference resolves, SKILL.md frontmatter parses with PyYAML `safe_load`, SKILL.md ≤ 120 lines, descriptions ≤ 2 sentences, flow.md ≤ 450 words, no em-dashes, the Bug path's always-loaded files ≤ 2.9k words and the Change path's ≤ 3.4k |
| `scripts/test-session-start.sh` | the router and its in-flight line |
| `scripts/test-context-check.sh` | the context note's bands |
| `scripts/test-merge-guard.sh` | the merge guard's allow and deny decisions |
| `scripts/test-new-branch.sh` | `skills/review/new-branch.sh` makes a branch and its ledger (from a worktree too, never over an existing branch), and the merge guard holds that branch until review |
| `scripts/test-graders.sh` | each eval regex grader against its pass and fail fixtures, with no API spend |
| `scripts/validate.sh` | `claude plugin validate --strict` on the marketplace and the plugin |
| `claude plugin eval . ...` | trigger correctness and regression cases; costs about $4 per full run, see [evals/README.md](evals/README.md) |

Run the eval suite when you change the router or a skill description. Include its result in the pull request. When a check cannot run, record the harness version and the blocker.

## House rules

- Skills live flat under `skills/<name>/`. Every one is model-invoked, and cross-skill calls read `Call the Skill tool with "keel:<name>"`.
- Adding, removing, or renaming a skill means updating `hooks/flow.md` and the README flow diagram in the same commit.
- Much of the text is adapted from [Matt Pocock's skills](https://github.com/mattpocock/skills). Keep his leading words, and his wording unless keel needs to differ or to fit its word budget, and diff against his originals when you change adapted text.
- Skill bodies are written once, in Claude Code's terms. Other harnesses are handled by the translation table in `flow.md` and by `adapters/`, never by forking a skill.
- Prose: no em-dashes, short sentences, concrete "Done when" lines.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat(build): ...`, `fix(hooks): ...`, `docs: ...`).
- Add a line to `CHANGELOG.md` under "Unreleased".

Use the terms in `GLOSSARY.md` in workflow instructions and technical records. For user questions, describe the behavior and the effect of each choice in project language.

## Reporting bugs

Open an issue with your harness and version, the keel version, and the relevant part of the transcript, including the request, any skill calls, and the question or action that followed. For security issues, see [SECURITY.md](SECURITY.md).
