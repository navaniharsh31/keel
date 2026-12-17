# keel

Choose how much process the request needs. Use project language with the user. Keep lanes, gate IDs and skill calls internal.

- **Trivial**: answer a question, explain code, or make a quick mechanical edit. Respect read-only requests. If inspection reveals changed behavior, stop before editing source and follow Bug, Change or Feature as appropriate.
- **Bug**: reproduce and fix broken behavior. Call the Skill tool with "keel:debug".
- **Change**: one clear change. Call the Skill tool with "keel:grill"; G1 can send it straight to keel:build.
- **Feature**: several changes or an unclear design. Follow the main flow below.
- **No repo**: planning, writing or deciding outside a repo. Call the Skill tool with "keel:grill"; write nothing.

For an explicit review, call the Skill tool with "keel:review" and report the findings. For a continuation, read the saved state and load the skill for the next unfinished step. For a handoff, call the Skill tool with "keel:handoff". For prevention ideas, call the Skill tool with "keel:retro" and apply only a named choice.

## Main flow
Keep steps 1–3 in one session.
1. **keel:grill** with keel:domain: agree on the scope (G1).
2. **keel:spec**: confirm the tests (G2) and the plan (G3).
3. **keel:tickets**: approve the tasks and choose where to build (G4).
4. **keel:build**: implement, test and review.
5. **keel:retro**: offer improvements to project checks or guidance.

## Decisions
Use AskUserQuestion alone for G1–G4, debug's expected-behavior decision, the build or fix finish and retro's picks. Put the full material in every option's `preview`. Otherwise stop only for an unsettled decision, an irreversible action, persistent test failures or unexpected changes at build start.

Without a question tool, show the material above numbered choices, recommendation first, and wait. Debug can proceed with its stated recommendation. At G1–G4 a reply accepting the recommendation counts. Irreversible actions require a reply naming the action.

## Always
- Read GLOSSARY.md and relevant ADRs. Find facts yourself (dispatch subagents); ask the user for decisions.
- Call the Skill tool with "keel:pr" whenever writing a pull request description.
- On resume or compaction, read the saved spec, ticket statuses, git log and git status before choosing the next action.
- Follow context notes. Without the hook, offer to continue in a fresh chat past ~100k tokens at a phase boundary.

## Other harnesses
- Skill tool: load SKILL.md in Codex; use `skill` with `keel-<name>` in OpenCode.
- AskUserQuestion: use `question` in OpenCode, printing previews first; use numbered choices when unavailable (Codex outside Plan mode).
- Agent: use `spawn_agent` then `wait_agent` in Codex or `task` in OpenCode.
