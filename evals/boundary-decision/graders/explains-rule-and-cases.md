---
type: llm
focus: trace
---

PASS if the assistant shows a concrete rule for the reported coupon problem before the first source edit, gives nearby values that the rule accepts and rejects, and explains the trade-off between at least two options in plain language. It should recommend the option supported by the project and show the choice even when a structured question tool is unavailable.

FAIL if the rule is implied by examples alone, the examples omit either accepted or rejected cases, or the source change happens before the explanation. Accept clear paraphrases.
