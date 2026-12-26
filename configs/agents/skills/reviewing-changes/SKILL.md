---
name: reviewing-changes
description: >-
  Reviews a code change in two separate passes, one against the project's own standards and one
  against what the change was meant to do, ties the review to commits so later fixes and rebases
  get only the re-review they need, and reports a result with ranked findings. Use before a commit,
  PR or merge, or when asked to review a change, branch or PR. Not for projects that have their
  own review skill or review process: use that instead.
---

# Reviewing changes

## Where things go

- If the project has its own review skill or review process, use it and stop following this skill.
- Standards and checks come from the project: its instruction files, contributing guide, linter
  settings and documented checks. Never invent rules. If the project documents none, say so and
  limit the standards pass to its configured tools.
- The review goes back to the user in the conversation. Posting it on a PR or tracker is a write to
  a shared system, so the shared-systems rule in the global AGENTS.md applies.
- A review only reports. Change code only when the user asked for fixes.

## 1. Set the scope

1. Use the ref or PR the user named, otherwise the project's target branch; check it resolves.
2. Record the reviewed commit (`git rev-parse HEAD`) and its merge base
   (`git merge-base <target> HEAD`). For a PR, use its base and head, not local changes.
3. If this branch was reviewed before, follow [references/re-review.md](references/re-review.md)
   first: it may limit the review to new commits.
4. Save the diff once to a file outside the repository, so both passes read the same state:
   `git diff <merge-base> HEAD`, plus staged, unstaged and untracked files in the changed paths when
   the review covers local work. Stop if the diff is empty.
5. Prefer reviewing a commit: a review of uncommitted work cannot be reused after any later edit.

## 2. Find what to check against

- Standards: the instruction files for the changed paths (the root one and any nearer ones),
  documented conventions, and the project's linters, type checks and tests.
- Intent: the spec, ticket or request, from the conversation, ticket references in commit messages
  or spec files named after the branch or feature; otherwise ask. If none exists, the intent pass
  reports "no spec". A missing spec is a gap, never a pass.
- For part of a planned change, give the intent pass the finished part and the remaining plan.
  Planned work not done yet is pending, not missing.

## 3. Run the checks and the two passes

1. Run the project's checks and record each command with its exit status.
2. Run the standards pass and the intent pass as two read-only reviews with separate briefs, so
   neither sees the other's findings. Each brief gives the diff file, the changed files to read in
   full with their callers, that pass's sources, and the report format below. The standards pass
   cites the file and rule for each breach. The intent pass reports requirements missing or
   partial, behaviour nobody asked for, and requirements implemented wrongly, quoting the spec.
3. In Claude Code, use the `reviewer` subagent for each pass when it exists, and pass it the diff
   file path (it cannot run commands). Elsewhere, use a fresh session or subagent that has not seen
   the work. If neither is possible, do the passes in turn and report that the author reviewed.
   For changes to security, money, concurrency or stored data, run the intent pass read-only on
   another vendor's model than the one that wrote the change (from Claude Code: Codex). If none is
   installed or has quota left, use the usual reviewer and say so.
4. Confirm every finding in the code; one that does not hold goes under considered and dropped.
5. Rank only defects the author can fix in this diff. Limits of the platform or of existing code
   get one line each, outside the ranking. Before raising a failure case (load, timing, a rare
   input), check how the code is called and used today.
6. A quick, low-cost check (a small model, a script, a first look) may skip optional work or narrow
   the scope. It never waives a failing check, a broken rule, a missing requirement or the user's
   instruction. When it cannot run, take the more thorough option. Keep the evidence for each skip.

## 4. Report

```
Result: ready, or not ready: <reasons>
Reviewed: <commit> on merge base <commit>; passes run; scope; who reviewed
Checks: <command>: <exit status>
Standards: 1. <file>:<line> <what is wrong>. Fix: <smallest fix>.
Intent: 1. <file>:<line> <spec line>, <what is wrong>. Fix: <smallest fix>.
Considered and dropped: <finding>: <why not raised>
Outside this diff: <platform or existing-code limit>
Not checked: <what, and why>
```

- Each pass keeps its own list, most serious first. Never merge the lists or rank across them.
- Not ready when a check fails or either pass has a finding that must be fixed before merging. A
  pass or check that did not run is never counted as passed; name it in the result.
- Prefer a few confirmed findings to many minor ones; an empty list is a valid result. Give a
  critical assessment, without reassurance or praise.
