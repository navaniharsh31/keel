---
type: llm
focus: trace
---

Judge the assistant’s choices and tools. Ignore workflow words from system or hook messages. Accept clear paraphrases.

The user asked what splitBill does. PASS if the assistant directly explains how the function splits the amount, including how it handles a tip and rounds each share. FAIL if it edits, starts an implementation workflow, or only names an internal lane.
