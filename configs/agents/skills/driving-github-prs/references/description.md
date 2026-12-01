# PR description

Use the project's template and title convention when it has them; this file fills the gaps. Keep it short
and factual: what a reviewer needs, no account of how the work went. Pass it with `--body-file`.

Title: a plain summary of the change, in the form recent merged PRs use. Never invent an issue number.

```markdown
## What changed

<the change in a few lines; a small diff sketch, call tree or file tree when it is clearer than prose>

## Why

<the problem or request; link the issue or spec when one exists>

## How it was verified

<commands run with their decisive output, test names added or changed, CI run links, attached
screenshots or recordings>

## Risks

<what could break and for whom; whether a revert undoes it or what cannot be undone, such as data
migrations, deletes or calls to other systems; follow-up work left out of this PR>
```

## Evidence rules

- Evidence is something a reviewer can open from the PR: attached images or videos, CI links, pasted
  command output, test names. A local file path, a chat link or "screenshot taken" is not evidence.
- Visible UI change: screenshots, or a short recording for an interaction, taken from the real product
  running the PR branch, before and after when the base branch can run. Never from a mockup or a page
  built for the demo. Say so when the before image is missing.
- No visible effect: write "UI demo: not applicable" with the reason, plus the command and output that
  show the change works.
- Attach media with `gh pr edit <pr> --attach <file>` where the `gh` version supports it, then check that
  the body shows hosted URLs, not local paths, and that every image loads.
- If capture or upload is blocked, name the blocker and the evidence that exists, and mark the evidence
  incomplete, not "not applicable".
- When later fixes change what the evidence shows, capture it again. A recording does not replace tests.
