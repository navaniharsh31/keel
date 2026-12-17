# Verify the branch before finishing

Use the SHA pinned by the reviewers or, for an explicit user waiver, pin HEAD when recording the quoted waiver. Pin each expected follow-up commit when it is made. Follow-ups are limited to changes you checked against the review findings, closing spec records and selected retro changes. Begin fresh review if any other changes reached the branch.

After dispositions, final records and any selected retro, verify the committed tree in a clean checkout:

```sh
sh <review skill directory>/finish.sh verify <pinned-sha> [<follow-up-sha> ...] -- bash -o pipefail -c '<lint> && <typecheck> && <full suite>'
```

List follow-up SHAs in order. Use the actual check commands for the repository and carry forward any established pre-existing failures from inline mode. Verification requires successful checks and an unchanged checkout and ledger. Capture the full tree SHA from the last line. If verification fails, resolve the cause and run it again before offering to merge or post a pull request.

For an explicitly approved local merge, chain a check of the current evidence in the feature checkout, the checkout, merge and tree comparison in one Bash call:

```sh
sh <review skill directory>/finish.sh ready <verified-tree-sha> &&
  git checkout --no-overwrite-ignore <starting-branch> &&
  git merge --no-ff <feature-branch> &&
  sh <review skill directory>/finish.sh check-merge <verified-tree-sha> -- bash -o pipefail -c '<full suite>'
```

A matching merge tree reuses the checks. A different merge tree runs the full suite. If it fails, keep the failed result visible and resolve it before reporting completion or shipping the merge. For an approved PR, run the same `ready` check from the verified branch before pushing, and name the head branch in the PR command.
