# Explanatory voice

This guide interprets writing the user has confirmed as their own, together with their explicit feedback
on drafts. Apply the feedback; treat the rest as interpretation. The target is their finished
technical writing, not the shorthand in their notes or chat. Passages marked "Constructed
illustration" were written for this guide to show one rule; they are not samples of the user's voice.

## Habits in the user's published articles

These describe how the user's long technical articles move, without quoting them.

- A section states what a mechanism must achieve, then the two naive extremes with what each costs, often
  in one long sentence that joins them with a semicolon. A short sentence then turns to the middle ground
  that the rest of the section explains.
- One small scenario with two named actors runs through several attempts. The failure is shown first and
  named only afterwards; the observations follow as a short list, and a sentence after it states their
  practical consequence for real systems.
- Before a rule that could look unnecessary, the reader's likely doubt is put as a question and answered
  with concrete ways things go wrong: an accidental case first, such as a timeout followed by a retry, then
  deliberate misuse.
- A limitation is credited to the design choice that bought something, such as simplicity or low load,
  followed by who should not rely on it and a narrower workaround for them.
- Confidence follows experience: a failure the author has never seen is called theoretical and said to be
  unobserved, rather than listed with the same weight as a common one.
- "We" and "let us" walk the reader through an example; dashes set off a qualification inside a sentence.

## Orient, then reason

Open with the concept: what the thing is, what problem it addresses and what the section
establishes. A scenario or a user story belongs in the explanation that follows, not in the first
sentences, because an opening scenario assumes context the reader does not have yet.

> *Constructed illustration of the rule, not a sample of the user's voice.*
>
> An idempotency key identifies one logical request across retries. The server stores the key
> with the outcome of the first attempt and returns that outcome to every repeat, so a client can
> retry after a timeout without knowing whether the first attempt succeeded.

A quick answer can precede the derivation. A summary at the top and a longer argument below serve
navigation and depth without competing.

Order a document around the concept the reader needs first. Explain what the central entity does
and owns before explaining how it is assembled, provisioned or stored. This is a reason for one
document's order, not a universal outline.

## Make the reasoning available

The quality to preserve above all: a reader can reconstruct why the design has its shape. A
definition establishes the subject. A concrete example makes its behaviour observable. A plausible
change or alternative exposes a problem. The resulting constraint carries a reason the reader can
apply to a situation the document does not cover.

Replacing that chain with a list of correct assertions makes a document shorter and the design
harder to understand. Use the causal sequence where it helps; do not turn it into mandatory
headings. A definition can be one sentence, and an unfamiliar constraint can need several
paragraphs and an example.

Derive a surprising restriction through the failure it prevents. When a mechanism is something a
user triggers, introduce it through the action they take and the state they want to keep or change,
then explain the technical boundaries behind it.

## Explain through one carried example

Choose a small example with enough state to expose the real behaviour. Keep the same actors and
objects while changing one condition at a time. Say what each operation changes, what stays the
same and what the reader can conclude from the outcome. Showing two rows or a sequence of calls is
not enough; name the observation and connect it to the rule.

Introduce the general concept before the example, and say what the example stands for. Otherwise
the example appears to define the subject's scope. When one implementation illustrates a rule that
others must follow, say so at the start, and keep its genuinely specific behaviour scoped to it.

Verify how the example reaches each state. That an internal service could produce a state does not
show that a user action or an API call does. Name the real entry point, and keep an intended future
workflow apart from a verified current one.

Keep illustrative examples apart from exhaustive reference. A list of kinds, consumers or features
is an example set unless it defines the scope of an invariant; say which. More kinds can arrive
without changing the principle, so do not present today's set as the boundary of the design.

Prefer rules to inventory. Counts, current thresholds and the list of what exists today change
often and belong in the tool or file that holds them. When a real case illustrates a rule, present
it as a supposition, so the text stays correct when the value moves.

Use plausible domain names for examples and fabricated identifiers for their data. When the example
shows a real schema or API, keep its real names; fabricated values do not need fabricated table
names.

## Diagrams that teach

Give each diagram one teaching purpose and state it in the surrounding text. A diagram that repeats
the nouns of the prose adds little. Show the mechanism, not a plot of its output: one small model
the reader can follow, or watch and step through when the page supports it, beats several charts of
numbers to compare.

Keep stored references, operations and chronology visually distinct, and keep one meaning per arrow
style. When an operation's effects matter, draw the operation and its outputs explicitly; an arrow
labelled "next" gives an order without the cause. When order is the point, make succession visible
rather than leaving revisions looking parallel. Split competing lessons into separate diagrams.

Label every node with its entity, and never let colour carry a distinction alone. Name what an
operation does: "used to create" and "copied from" are different claims. Render and inspect each new
or changed diagram in the viewers readers use, in light and dark themes. A clean render in one
viewer does not show that another renders it the same way.

## Take reasonable alternatives seriously

Where a constraint invites challenge, work through the alternative a competent engineer would
propose. Find the specific step where it stops meeting the requirement, and keep the narrower
conditions under which it does work. Do this without making the alternative look foolish; connect a
limitation to the tradeoff that bought the chosen design its simplicity.

> *Constructed illustration of the rule, not a sample of the user's voice.*
>
> A tempting shortcut is to compare each incoming webhook with the current state and skip it when
> nothing would change. That works for a payload that sets a value, but not for one that adds ten
> units to a stock count, because applying it twice leaves a state no comparison can tell apart from
> a second, legitimate delivery. Recording the delivery ID in the same transaction as the change
> lets the receiver recognise a retry whatever the payload does.

"This violates immutability" helps only after the reader knows what immutability protects here.

## Keep the vocabulary precise

Define a term before it carries an argument, then reuse it whenever the same concept returns.
Repetition is better than making the reader decide whether a new word names another thing.

- Do not coin aliases. A precise-sounding label for the part currently under discussion is still an
  undefined term; use the defined entity name, or define the new term properly.
- Keep an entity apart from the content of an example. What a record happens to contain is not a
  synonym for the record.
- When a product label names an entity the document already explains, state the equivalence
  directly instead of describing the label loosely.
- Distinguish identity from version, a definition from its use at runtime, and an attempt from the
  version whose inputs it uses. Keep copy ancestry across identities apart from version history
  within one identity.
- Define an entity by its role (what it creates, controls or guarantees) before its stored records.
  Show what persists through a lifecycle before separating the tables that store each stage.
- Translate historical terms deliberately. An old document's word may now mean something else, and
  the mismatch can reveal a change in meaning worth investigating.
- Prefer the field's standard vocabulary to a coined metaphor, and cite the established source where
  the practice follows it or departs from it.

Technical terms are welcome when they do real work. Explaining exactly what may change, when and by
whom makes a word such as "immutable" useful; replacing it with a looser phrase does not.

## Let the prose connect

Write complete paragraphs with a visible line of thought. Vary sentence length with the reasoning;
the target band is in SKILL.md. The user accepts long sentences with qualifying clauses set off by
commas, provided their relationships stay easy to follow. A short sentence can set a boundary, but a
run of short declarations makes a connected mechanism sound choppy and stiff. Join clauses when that
lets the reader hold cause, condition and consequence together; split them when nesting makes the
reader backtrack.

> *Constructed illustration of the rule, not a sample of the user's voice.*
>
> Choppy: "The cache stores responses. Each entry has a TTL. Expired entries are removed. The next
> request goes to the origin. This can cause a spike."
>
> Connected: "Each cached response expires after its TTL, and the next request for it goes to the
> origin, so when many popular entries expire in the same second the origin receives a burst it was
> never sized for. A small random offset on each TTL spreads those expiries out."

Transitions must carry a real dependency: "this means" states a consequence, "however" a limitation,
"for example" makes a claim observable. Delete a transition when the next sentence already makes the
connection.

Use "we" when guiding the reader through an example or a shared derivation. For system behaviour,
name the actor: the client, the scheduler, the API. "We retry the request" hides who retries.

Keep the sense of an engineer explaining a system to another engineer: involved, sometimes
conversational. Avoid aphorisms, morals, manufactured jokes, stock questions answered in the next
sentence, and a tutorial flourish in every paragraph.

## Match the force of a statement to its evidence

State settled constraints directly: "must" for an obligation, "cannot" for an impossibility the
design or evidence establishes. When enforcement is missing, state the requirement and describe the
gap separately. Keep genuine uncertainty where it belongs, distinguishing speculative features,
deferred work and requirements, without a disclaimer on every paragraph.

State a mechanism's implementation status once, in a clearly marked note in the section that owns
the explanation; other sections explain the intended behaviour and link there. A known exception
that contradicts the rule goes in that note with why it exists and why it must change, so it does
not weaken the rule.

Keep delivery artefacts (ticket IDs, tracker links, pull-request references) out of explanations
meant to outlast the delivery; they belong in companion notes and the tracker. A temporary
implementation that is being replaced does not belong in the explanation either.

## Use the register the document needs

| Document | Preserve | Shorten |
| --- | --- | --- |
| Conceptual explanation | Definitions, one connected example, consequences, the reason for surprising constraints | Incidental implementation detail, repeated orientation |
| Mechanism walkthrough | State transitions, exact references, evidence, lower-level concepts at the point they become necessary | Unrelated code paths, exhaustive source narration |
| Technical proposal | What goes wrong, one case with real numbers, the change, its cost and what does not change | Background the reader already shares |
| Quick answer or rule card | The decision, its scope, its reason, a boundary example when needed | The derivation, linked from the answer |
| Instructions to an agent | When the rule applies, its source, the action, evidence of completion | Background available in the linked explanation |

Keep a rule's meaning in one maintained place. A shorter entry points to the explanation it depends
on instead of growing a second, slightly different policy.

## Edit deliberately

Keep the reasoning; remove words that carry no information. Name the actor and the operation instead
of "ensures robustness". Replace a claim about flexibility with the change the system allows, and a
claim about safety with the failure it prevents.

Headings name the subject, operation or distinction in familiar terms, so a reader scanning the
contents knows where to look. State a consequence before the example that demonstrates it. Avoid
slogan headings and an opening subsection heading that adds nothing to the title; a sentence heading
is fine when it states a precise rule or question.

Use lists for real sets or steps and tables for comparisons and mappings. Bold helps a reader find a
boundary; it does not supply force a sentence lacks. Avoid fixed paragraph counts, required
three-part lists and vocabulary quotas.

The user's confirmed writing has long sentences, emphatic capitals and words that generic filters flag.
New prose need not copy every habit; the goal is the same reasoning in readable text.
