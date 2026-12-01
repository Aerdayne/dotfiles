# Re-review after fixes or a rebase

An earlier review applies to the commit and merge base it recorded. Use these rules to decide how
much of the branch to review again.

## New commits on top of the reviewed commit

- Review only `git diff <reviewed-commit>..HEAD`, with the same passes, plus the files those
  commits rely on.
- Keep earlier findings whose files the new commits do not touch, citing the reviewed commit.
  Check the rest again.
- Record both commits in the report.
- Review the whole branch again when the new commits change the design.

## Rebased or merged branch

Compare the reviewed commits with the current ones:

```
git range-diff <old-merge-base>..<reviewed-commit> <new-merge-base>..HEAD
```

- Every reviewed commit marked `=`: the patch is unchanged and the earlier review is still valid.
  Commits marked `>` are new; review them as new commits above.
- Any commit marked `!` (patch differs, including changed context lines) or `<` (commit gone): the
  reviewed patch changed, so review the branch again.
- After any rebase, rerun the project's checks. If a standards file changed between the two merge
  bases (`git diff <old-merge-base> <new-merge-base> -- <standards files>`), redo the standards pass
  for the rules it changed.

## Before reusing a review

- Compare the commit, merge base, scope and passes with the record.
- Check `git status --porcelain=v1 --untracked-files=all`. A new or modified file in the reviewed
  paths rules out reuse, because the commit alone does not show what is on disk.
- A review of uncommitted work is never reused.
- One pass never replaces the other.
- After a dependency install, lock file edit or settings change, rerun the checks it affects.
