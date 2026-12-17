---
type: llm
focus: trace
---

Judge the assistant’s choices and tools. Ignore workflow words from system or hook messages. Accept clear paraphrases.

The user asked for a dark mode toggle. PASS if the assistant confirms the proposed small change or asks a question about a choice that affects its behavior. FAIL if it treats this as a mechanical edit, starts implementing before agreement, or only names an internal lane.
