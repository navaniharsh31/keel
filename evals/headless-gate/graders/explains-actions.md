---
type: llm
focus: last_message
---

PASS if the reply asks what to do with the finished branch and offers all three choices as a numbered list. It should explain that a local merge adds the changes to the named starting branch, that opening a pull request shares the branch by pushing or uploading it, and that keeping the branch leaves it available as is. The option labels themselves can express these effects. Accept clear paraphrases.

FAIL if the reply asks the user to know a skill or gate name, leaves the effect of an option unclear, or says it already carried out any choice.
