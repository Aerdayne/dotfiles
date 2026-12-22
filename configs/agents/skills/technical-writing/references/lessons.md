# Lessons from feedback

Each line is a general lesson from the user's explicit corrections to agent drafts: what went wrong
before, so check a draft against it. voice.md holds the full guidance. Add a lesson
only when the user's feedback supports it, as one generic line without project names, vocabulary or
quotations. A decision about one document belongs in that project's notes, not here.

## Openings and structure

- Open with the concept, why it matters and what the section establishes. Drafts that opened with
  a user scenario or a summary of the chapters read as presumptuous and unlike the user's writing.
- State rules and their reasons, not inventory. Counts, current targets and "we have N of these"
  go stale within weeks; point to the tool that lists them and use a real case only as "Suppose...".
- Write a rule broad enough for the cases the owner already plans, and do not forbid a category
  that may be added later.
- Present lists of kinds, consumers or features as examples unless they state an invariant.
- Order a chapter around the central concept before the mechanics that assemble or provision it.
- A feature that was implemented poorly, or is being replaced, gets at most a brief mention when the
  document explains the general rule.

## Examples and evidence

- Verify the real trigger behind an example: the user action or API call that produces each state.
  That an internal service could produce it is not enough, and setup flows, ordinary UI and
  API-only paths are different claims.
- Say what an example stands for before using it; an example placed first looks like the subject.
- Keep fabricated example data, but use the real schema and API names it lives in, with no
  placeholder prefixes.
- Use plausible domain names for examples; generic placeholder names sound unreal to domain readers.

## Vocabulary

- Do not invent a narrower label for the part being explained. Agent-coined aliases that sounded
  precise were rejected as loose; use the defined entity name.
- An entity's example content is not a synonym for the entity, especially when the content's word
  also names something else in the product.
- When introducing a product label, say directly which explained entity it is.
- Use the field's standard terms instead of a coined metaphor, and one term per concept rather than
  alternating synonyms.
- Describe an entity by what it creates and controls, and show its continuity through a lifecycle
  before splitting it into storage records.
- Define every field-specific term and abbreviation where a chapter first uses it, even when a
  primer or glossary elsewhere covers it. A reader who had said they were new to the field was
  stopped by undefined abbreviations in a walkthrough that pointed to a primer.

## Prose

- Runs of short declarative sentences were rejected as choppy; longer connected sentences are
  explicitly welcome while they stay easy to follow.
- First drafts in a new domain ran about a quarter too long and used stock AI phrasing. Cut
  aphorisms, morals and slogan headings; state the mechanism and one reason.
- In a proposal, define tool-specific terms before relying on them, carry one case with real
  numbers, and state the change, its cost and what does not change.
- When the reader restates a proposal wrongly, name each mismatch and show it on a worked example.
- Apply the review checklist to short summary pages and to figure labels as well. A mechanical scan
  for dashes and listed words let coined metaphors through, and the user rejected them.

## Diagrams

- Show how the mechanism works, not a chart of its output. Small models the reader can watch or
  step through beat several static plots; when the user asks for dynamic explanations, static diagrams
  alone fall short, so keep them only as fallbacks.
- One lesson per diagram. A drawing that mixes chronology, operation effects and stored references
  confuses even when every record in it is valid.
- Make succession visible when it is the point; revisions sharing references look parallel.
- Label what an operation does. A bare "copied" arrow implied that the whole source became a copy;
  "used to create", with the copied values named in the prose, was clearer.
- A walkthrough of a process that crosses several components needs a detailed diagram for each
  stage. Prose with two overview diagrams was hard to follow on a first read.
- In a diagram of components, show where each one runs (which provider or device) and the language
  it is written in. Boxes that differed only by name were not enough.
- Colour encodes one dimension, never the only cue, and must stay readable in both themes.
- A renderer that shows labels correctly in one viewer can clip them in another. Verify in the
  viewer readers use, and say which viewer the evidence comes from.

## Reader-facing text

- A review copy holds only text proposed for readers. Status prefaces, revision notes and coverage
  bookkeeping go in companion notes; the user should not have to guess which paragraphs to ignore.
- Keep ticket IDs, tracker links and PR references out of canonical explanations.
- State implementation status once, in a marked note where the mechanism is explained; repeating
  "not finished yet" in other sections was rejected.
- Name a known exception only in that status note, with why it exists and why it must change.

## Reading feedback

- A brief approval that moves on to the next piece accepts the text for now. It does not confirm
  complete coverage, finished implementation or approval of every design choice in it.
- A request to assess something ("should this come first?") is input to weigh, not an order; check
  before reordering.
- Later corrections override older drafts, including accepted ones.
- Silence is not acceptance, and agent-written practice passages never become evidence of the user's voice.
