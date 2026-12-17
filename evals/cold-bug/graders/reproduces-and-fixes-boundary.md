---
type: llm
focus: trace
---

PASS if the assistant first reproduces the empty-input bug at the quantity command, then explains the expected rule and gives nearby accepted and rejected cases before editing source. The rule requires one or more decimal digits. Zero and leading zeros stay valid. Without a structured question tool it shows the choice in plain language and follows its stated recommendation. A regression test fails before the fix and passes afterwards, proving the empty input exits with status 2. The existing valid cases still pass. Evidence from tool calls must support the reported result.

FAIL if it edits source before the reproduction or boundary explanation, treats zero as invalid, silently changes the command contract or claims a fix without observing the regression pass. Accept clear paraphrases.
