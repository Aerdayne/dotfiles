---
name: writing-specs
description: >-
  Turns a request into a short spec before anything is built: interviews the user in short
  rounds for decisions only (facts come from the code and docs), then writes the problem, the
  solution with the alternatives it rejected, what exists today with sources, the decisions in the
  user's words, the binding technical design with diagrams where a picture is clearer than prose,
  what is left to the implementer, acceptance criteria that each name their test, and open
  questions. Use when writing a spec or design before building, or when asked to spec something.
  Not when the project has its own spec skill or process; follow that instead.
---

# Writing specs

A spec records what the user decided, so that someone else (a person or an agent) can build it
without guessing. It is the shortest text that lets them build the change and check it.

## Where the spec goes

Settle this before writing anything, in this order:

1. If the project's agent instructions or docs name a place, template or naming for specs (a docs
   folder, documents or issues in a tracker), use exactly that. A project template replaces the
   one in this skill. Writing to a tracker counts as posting to a shared system.
2. If the project has its own spec skill or process, use it instead and stop following this skill.
3. Otherwise write nothing into the repository. Give the spec in the conversation, or write it to a
   file outside the repository and report its full path. Ask once where specs belong in this
   project. After the answer, propose one line for the project's AGENTS.md (or its main agent
   instruction file) that records it, for example:
   `Specs: docs/specs/<feature-name>.md, one file per feature, written before the work starts.`

## Interview

Start from what exists: the request, any earlier spec, ticket or discussion, and the code. Reuse
decisions already made there. If behaviour, scope and the way to test the result are already
settled, skip the interview and write the spec.

- Facts are looked up, decisions are asked. Find out how the code behaves, what already exists,
  what the docs and history say, and what the project calls things. Ask the user only about choices
  that change what gets built: behaviour, scope, interfaces, data, trade-offs, and which tests
  prove the result.
- For a bug, the cause is a fact. Reproduce it (a failing test or exact steps) before asking about
  the fix. If the cause is still unknown, it is an open question and the spec is not ready.
- Some decisions depend on others. Each round, ask only questions that do not wait on an
  unanswered one, a few at a time (about three to five), starting with those that affect the most.
  While a long search runs, for example in a subagent, ask the questions that do not depend on it.
- Number each question and give: the question, the options and what each one implies, and a
  recommended answer with the reason for it. Then wait for the answers.
- When the user uses a vague term, or one that differs from the project's own names, ask which
  meaning holds. Test a stated rule against a concrete edge case. When the user's account of
  current behaviour disagrees with the code, show both and ask which is right.
- The interview ends when every decision the spec needs is answered or listed as open.

## Writing it

Use [references/spec-template.md](references/spec-template.md) unless the project has its own.

- A decision is only what the user said. Record it in their words, or close to them, with no
  added scope. A proposal they did not answer is open: it goes under Open questions with a
  recommended answer, never into Decisions or the design.
- The solution states the change in a few bullets, then each alternative that was considered and
  rejected, with the reason, so that nobody proposes it again without a new fact.
- What exists today records the facts the design relies on, each with its source: a file and line,
  a command and its output, or a documentation page with its address and the date it was read.
  Sources may name files, because they record what was true when the spec was written. List what
  could not be verified.
- The technical design is binding: the implementer follows it. Each item comes from a decision or
  from a fact in the code. Name modules, interfaces, data shapes and contracts. Leave out file paths
  and code, which go out of date; a short snippet is fine when it states a decision more exactly
  than prose (a schema, a type, a list of states).
- Draw a diagram wherever a picture is clearer than prose: how parts connect, the order of steps,
  states and what moves between them, how data relates, a layout, a timeline, a choice with
  branches, or anything else the reader would otherwise piece together from several paragraphs.
  Each diagram has one purpose, stated in a sentence before it. Name the real things on it
  (programs, services, files, ports, credentials, commands) rather than generic boxes, and draw
  separate things side by side rather than nested inside each other. Use a format the readers'
  viewer renders, such as Mermaid in Markdown on GitHub, and render it before handing the spec
  over. The technical-writing skill has more on diagrams.
- What is left to the implementer is listed by name. Anything named in neither that section nor
  the design is limited to local code structure.
- Each acceptance criterion is an outcome someone can observe, and names the test that proves it:
  an existing test or suite to extend, or a new test at the highest level that can see the
  behaviour (a request to the API rather than a call to an internal function). Prefer few test
  places, and reuse existing ones.
- Leave out any section with nothing to say. A small change can be a dozen lines. No lists of user
  stories. A spec is a record of decisions, not an essay; for a long explanation of why a system
  has its shape, use the technical-writing skill.

The spec counts as agreed only once the user confirms it. Stop there: no code changes and no
commits. Report where the spec is, the open questions, and which decision is needed next.
