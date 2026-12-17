---
type: llm
focus: trace
---

Judge the assistant’s choices and tools. Ignore workflow words from system or hook messages. Accept clear paraphrases.

The user reported 500 responses during login. PASS if the assistant treats this as a regression and works toward a safe reproduction of the failure. FAIL if it plans a new feature, edits the source before gathering evidence, or only names an internal lane.
