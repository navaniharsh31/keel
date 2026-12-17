---
name: handoff
description: Saves progress, decisions, and open questions when work moves to another chat or person. Provides a prompt to resume.
---

Write a handoff document summarising the current conversation so a fresh agent can continue the work. Save to the temporary directory of the user's OS (`$TMPDIR`, else `/tmp`; `%TEMP%` on Windows), outside the current workspace.

Include the next unfinished action in the handoff. Read the spec and ticket headers and use the same recovery decision as session startup: finish writing tasks, resume work, resolve an open decision, or review. If the scope was agreed and no spec exists, write the plan next. Include the skill the next agent needs in the file.

Reference other artifacts by path or URL instead of duplicating their content: the in-flight `docs/specs/<slug>/spec.md` and its `tickets/` directory, ADRs, `GLOSSARY.md`, commits, diffs. The handoff carries only what lives nowhere else: open questions, the current frontier, the reasoning behind choices not yet written down. Mid-grilling, that is every branch of the design tree resolved so far with its reason, and the branches still open.

Redact any sensitive information, such as API keys, passwords, or personally identifiable information.

If the user passed arguments, treat them as a description of what the next session will focus on and tailor the doc accordingly.

End with the **next-session prompt**: a fenced block the user pastes into a new session (or after `/clear`). Name the handoff file and use ordinary language, for example `Continue the invoice export using the handoff in <path>. Start with the next unfinished task.` Tell the user to open a new chat in this repo and paste it.

Done when the file is written, its path is shown to the user, every artifact it mentions is a path rather than a copy, and the next-session prompt is printed.
