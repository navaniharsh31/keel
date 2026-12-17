---
name: review
description: Checks a branch, pull request, or diff against project standards and the agreed behavior. Reports verified defects separately from open concerns.
---

Review the diff between `HEAD` and a fixed point on two axes:

- **Standards**: does the code conform to this repo's documented coding standards?
- **Spec**: does the code faithfully implement the originating spec?

A change can pass one axis and fail the other, so each runs as one of two **parallel sub-agents** and reports separately. Only proven defects are findings; unproven concerns are residual risks.

### 1. Pin the fixed point

Use the fixed point the caller or user gave (a SHA, branch, tag, `HEAD~5`), else the `Base:` SHA of the spec under `docs/specs/` whose `Branch:` matches the current branch, else ask. Resolve the fixed point and pin the reviewed commit with `git rev-parse HEAD`. Confirm the three-dot diff between those two commits is non-empty. Give reviewers that pinned diff and its commit list. In the same call, print the branch's ledger if it has one (step 6).

### 2. Identify the spec source

What the caller passed (a spec path, the G1 summary in inline mode, or a bug's boundary decision with its report and confirmed hypothesis), else the `docs/specs/<slug>/` whose `Branch:` or slug matches the current branch (its `spec.md` and every file under `tickets/`), else ask. With no spec at all, skip the Spec sub-agent and report "no spec available".

### 3. Identify the standards sources

Every file that documents how code should be written here, always including `CODING_STANDARDS.md` and `CONTRIBUTING.md` when they exist.

### 4. Spawn both sub-agents in parallel

Issue both calls together, in the foreground. Each prompt names its brief by absolute path and adds only the inputs below; never restate, summarise or trim a brief.

- **Standards**: "Read `<this skill's dir>/STANDARDS.md` and follow it." Then the diff command, the commit list and the standards files.
- **Spec**: "Read `<this skill's dir>/SPEC.md` and follow it." Then the diff command, the commit list, and the spec: its paths, or the G1 summary or boundary decision text.

**Claude Code's bundled `/code-review` runs only on the user's ask**; then read [CODE-REVIEW.md](CODE-REVIEW.md) and follow it.

### 5. Aggregate

Present the reports under `## Standards` and `## Spec`, verbatim or lightly cleaned, then `## Code review` if it ran. Gather both axes' residual risks under one `## Residual risks` heading, each tagged with its axis. Move any finding without its probe or quoted line there.

End with a one-line summary: findings per axis and the worst issue _within each axis_ (if any), the residual risk count, then the code review's count if it ran. Never pick one winner across axes or rank the code review against them: the separation exists to prevent that reranking.

Number every finding: `S<n>` Standards, `P<n>` Spec, `C<n>` code review, continuing any ids already in the ledger. Residual risks get no id.

### 6. Ledger

For an explicit read-only review, stop after the report and leave the ledger untouched. For a branch keel created, find the ledger at `"$(git rev-parse --path-format=absolute --git-common-dir)/keel/<branch>"`. If the branch has a ledger, append records in the forms the merge guard parses:

- **Review**: `review <reviewed-commit-sha> <total-findings>: <axis summary>`, then `finding <id>: <title>` per ID, all in one append. Return the pinned commit to the caller and count only the finding records.
- **Fix step**: one disposition per id, all in one append, in the same Bash call as the fix commit (after it, so a red suite writes nothing; with nothing to commit, after the suite alone): `<id> fixed: <commit or what changed>`, `<id> refuted: <evidence>`, or `<id> escalated: <the question put to the user>`. The latest line for an id wins; only fixed or refuted closes it.

- **Waived**: `waived: "<the user's words>"`, only when the user explicitly tells you to skip review. Follow [LEDGER.md](LEDGER.md) for quoting and verification.

- **fixed**: the reviewer's suggested fix as written, or the line says why not; the regression test gains the finding's failing input. On the changed path, a finding that the code breaks the boundary decision or the spec, or accepts what the input's own rule rejects, is fixed, and a Spec (c) finding is fixed or escalated even when the spec or G1 pinned that behaviour.
- **escalated**: a decision the spec doesn't settle. Ask the user, recommending the fix; deferral is the option that carries the cost, so a reply taking the recommendation fixes it. Write the answer as its fixed or refuted line.
- **refuted**: read [LEDGER.md](LEDGER.md) first for what counts as evidence.

Done when both axes have reported (or the Spec axis is skipped), the summary line names a count and a worst issue per axis, and a branch with a ledger holds the `review` line and every `finding` line.
