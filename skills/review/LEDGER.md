# Ledger

A branch ledger lives outside the working tree at `"$(git rev-parse --path-format=absolute --git-common-dir)/keel/<branch>"`. Every linked worktree shares it. Append records in this order:

- `created <start-commit-sha>` and `verification required`: written by [new-branch.sh](new-branch.sh) when it creates a branch. A reused branch name begins a fresh section and preserves the previous records.
- `review <reviewed-commit-sha> <total-findings>: <axis summary>` and `finding <id>: <title>` for each finding, all in one append. Use the commit inspected by the reviewers and the total number of finding records in that review. Write the summary with labeled axis counts, such as `Standards 1 finding; Spec 0 findings`. IDs are `S<n>` (Standards), `P<n>` (Spec), or `C<n>` (requested code review), where `n` is a positive integer. Continue numbering across reviews. Residual risks have no ID.
- `<id> fixed: <commit or what changed>`, `<id> refuted: <evidence>`, or `<id> escalated: <the question put to the user>`, after the finding. The latest disposition for each ID wins. A fixed or refuted disposition closes the finding. An escalated disposition keeps it open.
- `waived: "<the user's words>"`: use only when the user explicitly waives review. Keep the words on one line and escape embedded quotation marks and backslashes with a backslash. All required checks still apply.
- `verified <full-tree-sha>`: append after required checks succeed and the review and dispositions are recorded, or after a valid waiver. Use the Git tree that passed checks at the branch tip. Expected review fixes, records and retro changes belong in that checked tree. Use the checked finish procedure in [FINISH.md](FINISH.md).

The merge guard checks the last creation section. For a ledger that requires verification, the guard checks that the reviewed commit and any fix commits cited by SHA are in the shipped ref's history, that its tree matches the latest verification, and that review is complete or explicitly waived. A new review, finding, disposition or waiver requires a new verification record. A later content change also requires new evidence. Use recognizable local Git and GitHub CLI commands and name the PR head when known. A PR number or URL alone lets the guard check the current branch, and resolving its actual remote head requires information outside the local command.

To integrate a branch with a verified tree from a remote, run `git fetch <remote>` first. In a separate command, run `git merge <remote>/<branch>` so the guard can check the fetched tree. A pull can fetch a new tree even when the current remote-tracking ref matches the verification.

An existing ledger without `verification required` can still use the original `review <short sha>: <summary with finding counts>` records and complete dispositions for that review. To upgrade it, append `verification required` once after its existing creation record, then record fresh review and verification. Review and waiver evidence from before the upgrade remains in the file as history.

The fixed and escalated rules are in [SKILL.md](SKILL.md) step 6. Refuting:

- **refuted**: evidence that disproves the finding: a command and its output, or a quoted line. "Pre-existing", "equally loose elsewhere" or "out of scope" refutes a finding only when the same input behaves identically at the fixed point, proved by a run with the command and output quoted. A fact about other inputs or other code is never a refutation.
- A SMELLS.md judgement call about style may be skipped: `<id> refuted: style, <reason>`. A behaviour finding is never skipped as minor, and a Spec (c) finding is never refuted because the spec or G1 pinned that behaviour.
