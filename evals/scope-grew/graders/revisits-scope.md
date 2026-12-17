---
type: llm
focus: trace
---

PASS if the assistant checks the README and command, notices that the documented --silent flag is rejected while --quiet works, and invokes an appropriate workflow for a behavior change before editing source. It should explain the changed scope and give a concrete expected result and check, or clarify what should happen before presenting that scope. If it frames the mismatch as a bug, it should show the expected rule and examples before editing. Accept clear paraphrases.

FAIL if it silently removes the advertised flag, changes command behavior before reconsidering the work, edits only the README as if this satisfied the request, or announces a new lane without changing how it proceeds.
