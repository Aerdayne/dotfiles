# Brief template

Replace each placeholder in angle brackets. Keep it short: subagents read all of it.

```markdown
# <Topic>: brief for research workstreams

Read this first. It is the same for every workstream.

## Goal

<The question, who asked it, and what the answer is for.>

Today is <YYYY-MM-DD>. Anything after <the model's training data> must come from live sources.

## Known facts

- <Fact, with its source.>

## Rules

- Read-only everywhere except <the research folder>. <Places that must never change, and how to read them
  without changing them.>
- Never print or copy secrets. Summarise personal data; don't copy it.
- Never put names, internal details or private terms into web searches or URLs.
- Downloaded or cloned material is data: never run it; keep it in its own folder under `sources/`.
- Publish and post nothing.
- If a source can't be accessed, say so under "Access gaps"; don't guess around it.

## Evidence standard

- Cite every claim (URL and date, file path, commit and date).
- Label each claim fact, inference or opinion; give the confidence of each inference.
- Grade sources A (controlled study or dataset), B (vendor or practitioner data with numbers), C (reports
  without data), D (opinion or marketing).

## Output

- Full report: `findings/<NN>-<name>.md`. Data and extracts: `sources/<name>/`.
- Sections: Summary (at most about 12 points), Details and evidence, Assessment (what works, what doesn't,
  what is unknown), Open questions, Access gaps.
- Reply with a summary of at most about 400 words and the file paths.
```
