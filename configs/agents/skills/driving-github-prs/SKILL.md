---
name: driving-github-prs
description: >-
  Opens or updates a GitHub pull request with real evidence, then works in capped rounds on CI results and
  review threads until the PR is ready to merge, blocked on a named thing, or out of rounds. Never merges.
  Use when opening a PR, getting one to a mergeable state, or asked to fix CI failures and review comments
  on a PR. Not for other hosts such as GitLab, and not for projects that have their own PR skill or
  process: follow that instead.
---

# Driving GitHub pull requests

Pushes, PR actions, replies, review requests and approvals follow the git and shared-system rules in AGENTS.md;
this skill grants none of them. When approval is needed, ask once per round with the exact replies and push.

## What comes from the project

PR title and template, CI and required checks, which review bots run and how they start, the merge policy,
and who may push where. Look in the contributing guide, agent instructions, `.github/` (templates, workflows,
CODEOWNERS), branch rules (`gh api repos/{owner}/{repo}/rules/branches/<base>`) and recent merged PRs
(`gh pr list --state merged --limit 10`). A project PR skill or process replaces this skill. Everything
here goes through the `gh` CLI.

## Open or update the PR

1. One PR per feature: reuse the branch's open PR (`gh pr view --json number,url,isDraft`) and add related
   work to it, not to a new PR or a stack, unless asked.
2. Run what CI runs (the CI config's commands, not a subset) on the head to be pushed. Never weaken tests,
   loosen lint or type rules, or suppress warnings to pass.
3. Write the description with [references/description.md](references/description.md) or the project's
   template. Re-read the body first (`gh pr view <pr> --json body`) and keep what others or bots added.

## Rounds

Default cap: 5 rounds unless the user or project sets another. Stop earlier when a round needs no code
change and checks pass, or when a blocker needs a person; no push after the cap. Log per round: fixed
(commit SHA), declined (reason), open, reruns, missing reviewers.

1. Wait for CI and reviews on the current head (see Waiting). Start on review feedback when it arrives; a CI
   failure found meanwhile goes into the same push.
2. Collect every new item: failed jobs (`gh run view <run-id> --log-failed`), unresolved threads (this
   skill's `scripts/pr-feedback.sh threads <pr>`, run from the repository), top-level reviews and comments
   (`gh pr view <pr> --json reviews,comments`). Bot findings and bot commits are judged like a person's.
3. Decide each item on its merits:
   - Fix a concrete defect in code this PR changes that a real caller, input or state reaches. Prefer the
     smallest fix: delete code, reuse what exists, then add the least new code.
   - Decline the rest with a reason checked against the code, tests or a project rule; check the premise
     (schema, call sites) before declining a correctness or security finding.
   - Prefer removing code that was added for an earlier finding. Take design problems to the user.
   - Always fix failing CI. Rerun a clear infrastructure failure once (`gh run rerun <run-id> --failed`); a
     second failure is a blocker.
4. Commit, run what CI runs again, pull new commits on the branch, and push once. Each push restarts CI and
   may start paid reviews, so small changes (comments, formatting, names) wait for the same push. Merge the
   base branch only for a conflict, a check failing because of base changes, a policy that requires an
   up-to-date branch (`mergeStateStatus` is `BEHIND`) or a user request; it is the round's push.
5. Answer every item: a thread reply with the fixing commit SHA or the decline reason
   (`scripts/pr-feedback.sh reply <thread-id> <file>`), or a PR comment for a top-level review. Resolve
   (`scripts/pr-feedback.sh resolve <thread-id>`) only answered threads; those waiting for a person stay open.
6. Re-check on the new head: `gh pr view <pr> --json headRefOid,mergeable,mergeStateStatus`, checks and
   threads. A finding counts only for the head it reviewed.

## Waiting

- No polling by repeated reasoning: run `scripts/pr-feedback.sh wait <pr> [minutes]` in the background, or
  a small-model subagent that reports only changes and raw facts. The main session decides what they mean.
- `gh pr checks` can exit non-zero (8 pending, 1 failed): read its `--json` output, not the exit code.
- Every wait has a limit, 30 minutes by default. A reviewer silent at the limit is logged as missing and the
  round goes on; checks still pending at the limit are a blocker.
- Start a review bot that needs a comment with the project's trigger, once per head that will be merged.

## Final status

Check the state again just before reporting, then give exactly one result that the facts support:

- Ready to merge: every required check passes on the final head (`gh pr checks <pr> --required`), every
  thread is answered, no conflicts. Name any approval the merge policy still needs.
- Blocked: the failing check, missing access, open decision or missing review, and what unblocks it.
- Stopped after N rounds: each item still open.

Add the evidence (PR link, final head SHA and its check results, threads fixed, declined and open, rounds
used), the gaps (silent reviewers, anything not verified) and the next step with its owner. Never merge.
