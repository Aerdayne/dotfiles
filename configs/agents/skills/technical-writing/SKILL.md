---
name: technical-writing
description: >-
  Writes, edits or reviews long-form technical explanations in the user's explanatory voice:
  design docs, ADRs, architecture chapters, technical proposals and concept guides that
  a reader studies to understand why a system has its shape. Use for those, or when asked
  to write in the user's voice. Not for PR bodies, tickets, commit messages, changelogs or
  step-by-step runbooks.
---

# Technical writing

Read [references/voice.md](references/voice.md) before drafting. Read
[references/lessons.md](references/lessons.md) before drafting in a new subject and whenever the user
gives feedback. Apply [references/review-checklist.md](references/review-checklist.md)
before handing back any new or revised text.

## Precedence

- A project may provide its own writing profile: glossary, entity naming, diagram rules,
  document structure and what its canonical docs may reference. Look for it in the project's
  agent instructions and docs before drafting. The project's rules win on project matters;
  this skill covers voice and reasoning.
- Where the text goes: an edit stays in the document being edited. A new document goes where the
  project's instructions or docs put documents of its kind. Otherwise give it in the conversation,
  or write it to a file outside the repository and report its full path. Companion notes go next
  to the draft, never into it.
- Anti-filler and controlled-English skills handle vocabulary and filler; this guide wins on
  sentence length and voice.

## Sentence length

In prose paragraphs, aim for a mean of about 20 to 24 words per sentence, with real variation:
short sentences to set a boundary, long ones to hold a cause, a condition and a consequence
together. The band comes from the user's own confirmed writing, where over a third of sentences run
past 25 words. Agent drafts drift to 14 to 18 words and read as choppy. Measure prose only, not
headings, lists, tables or code. The band is a check, not a quota; split a sentence whenever its
references make the reader backtrack.

## Evidence and authority

- Keep historical design, approved intent and observed implementation apart. An old document
  records what was proposed, the owner's decision records what is intended, and the code shows
  what happens today. A polished sentence must not turn a proposal into policy or make a known
  violation look intentional.
- A missing premise is a question, not permission to invent a decision or a rationale. Draft
  the supported part and list the open question separately.
- Agent-written text is never evidence of the user's voice, even after it was accepted. Only writing
  the user identifies as their own counts.
- Silence, a successful tool run, a passing check or a clean render is not approval of the prose
  or the design. Claim only the feedback you actually received.

## Drafting

1. Establish the meaning before polishing it: the decision, its scope, the reason given and the
   unresolved questions. Classify each claim as historical, approved, observed or open in the
   working notes.
2. Choose the register from the table in voice.md. Open with the concept and why it matters;
   develop it through one carried example, the alternatives a competent engineer would try, and
   the consequences that justify each constraint.
3. When turning rough notes into prose, preserve their technical meaning. Keep the new draft
   separate from the source unless the task is to edit that source.
4. Keep authoring status, coverage and open questions in companion notes, so the draft holds
   only text proposed for readers.

## Review and feedback

- Review meaning first: scope, modality, lifecycle, examples, exceptions and source status must
  survive the rewrite. Then review reasoning and voice. Mechanical checks support the review;
  they do not prove voice, accuracy or completeness.
- Hand back a concrete passage for feedback. Record unresolved coverage or design questions in
  companion notes.
- When the user corrects the writing, put a project decision in the project's notes or profile. Put a
  general writing lesson into lessons.md as one generic line, and say so. This folder is a
  public repository: never write project or company names, domain vocabulary, quotations, ticket
  numbers or paths into it. Describe what the user's writing does; never copy passages from it.
- When delegating writing or review, pass this skill's name and the brief. The other agent loads
  the same references and the project's profile.
- If the references folder is missing, say so instead of claiming the calibrated style.
