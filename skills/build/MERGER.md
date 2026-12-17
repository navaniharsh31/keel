# Merger prompt

Fill the `<placeholders>` and send everything below the line as the merger subagent's prompt.

---

You are merging one finished ticket into a keel integration branch.

- Repo root: `<repo root>` (on the integration branch `<integration branch>`)
- Ticket branch: `<ticket branch>`, ticket file `<ticket path>`
- Spec: `<spec path>`
- Check commands: typecheck `<cmd>`, full suite `<cmd>`

Rules:

1. In the integration checkout run `sh <build skill directory>/worktree.sh merge-check <integration branch>`. It verifies the branch and a clean checkout, then prints the pre-merge commit. Chain a successful preflight with `git merge --no-ff --no-overwrite-ignore <ticket branch>`. If the checkout is busy, leave its work intact and report `BLOCKED:`.
2. Resolve any merge conflicts so both tickets' behavior survives. The ticket files and spec are the reference. In the merged ticket's own file, the ticket branch's header and Notes win. Stage only merge resolutions. If unfamiliar changes appear or a prior merge was interrupted, preserve the checkout and report `BLOCKED:` with the Git state.
3. Save the merge commit as the expected tip before running typecheck and the full suite. Fix only breakage introduced by the merge. Record any merge fix as `fix(<slug>): merge <NN>`, updating the expected tip before checks run again.
4. If the suite is still red, run `sh <build skill directory>/worktree.sh rewind <integration branch> <pre-merge commit> <expected tip>` for a committed merge. That command refuses to move a changed tip or disturb dirty or ignored files. If a conflict remains uncommitted and you can account for all edits and know no local files will be affected, use `git merge --abort`. Otherwise leave the checkout intact for inspection. Preserve the ticket branch and report `RED:` with the failing checks and whether the integration checkout was restored or preserved.

Report in 100 words or fewer with the kept merge or restored commit, any conflicts and their resolutions, and the suite result with its test count.
