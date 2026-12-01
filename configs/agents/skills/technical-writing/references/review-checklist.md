# Review a draft

Before drafting, identify the document's central concept, its source decisions and its unresolved
questions. Before handing the draft back, apply these checks to the prose and the diagrams together,
then the project profile's own checks if it has any.

1. **Terminology.** Check every entity, version and label against the defined vocabulary. No coined
   aliases, no example content standing in for an entity name, no product label left unexplained.
   Identity, version and stored records are explained as separate things.
2. **Order and scope.** The opening defines the concept and says why it matters. The general concept
   comes before its example, and the central model before creation or access mechanics. Illustrative
   examples and lists are marked as such; exhaustive kind-specific rules sit in a scoped reference
   section.
3. **Example evidence.** For an example presented as current behaviour, trace the stated user action
   or API call to each effect. A helper's capability is not enough. Intended behaviour and
   implementation gaps stay attributable in companion notes.
4. **Diagram meaning.** Each diagram has a stated teaching purpose and one lesson. Stored
   references, operations and chronology are distinguishable; operations with several effects are
   drawn explicitly; versions of one entity are explained as such; colour is never the only cue.
5. **Names and data.** Example values are fabricated and plausible; real schema and API names are
   verified and unprefixed; required fields and constraints are explicit; a simplified diagram says
   what it omits.
6. **Reader-facing text.** Headings are concrete. Every constraint has its reason. Authoring status,
   revision notes, coverage bookkeeping and delivery artefacts are in companion notes, not the text.
7. **Coverage and authority.** Compare the draft with the source notes and later clarifications.
   Record omissions and deliberate deferrals in companion notes. Keep the raw source wording
   separately, and keep approved decisions, proposals and observed behaviour distinguishable. A
   positive prose review does not establish complete coverage or implementation.
8. **Verification.** Render and inspect new or changed diagrams in the viewers readers use, in both
   themes. Check labels against the prose, and check links and source references. Reuse unchanged
   verification evidence; say which viewer each piece of evidence comes from.

Then read the draft as one connected explanation:

- Can a reader reconstruct why each constraint exists, and apply it to a case the text never shows?
- Did shortening lose a premise, or did a smooth transition introduce an unsupported claim?
- Is any rationale there because it makes the paragraph flow rather than because a source
  supplied it?
- Does the prose sit near the sentence-length band in SKILL.md, with real variation, or has it
  drifted into short declarations?
- Did a coined metaphor, aphorism or slogan heading slip in?

Fix what these checks find before returning the draft. Mechanical checks support the review; they do
not prove voice, technical accuracy or completeness.
