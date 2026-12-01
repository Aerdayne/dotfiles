# Spec template

Replace each placeholder in angle brackets. Leave out a section that has nothing to say, except
Problem, Solution, Example, Decisions and Acceptance criteria.

```markdown
# <What changes, in a few words>

Status: <draft, or agreed on YYYY-MM-DD>

## Problem

<Who has the problem, what goes wrong or is missing for them today, and the evidence (a count, a
report, a failing case). End with the change in one sentence.>

## Solution

<The change in a few bullets.>

Rejected alternatives:

- <Alternative>. <Why it was rejected.>

## Example

<One concrete case from start to end: who does what, with which input, what they see, and what
exists afterwards.>

## What exists today

<The facts the design relies on, grouped by where they come from, each with its source: a file and
line, a command and its output, or a documentation page with its address and the date it was read.>

Not verified:

- <A fact the design relies on that could not be checked yet, and why.>

## Decisions

1. <Decision point>: "<the user's words>"
2. <Decision point>: open, see question 1.

## Technical design

<Binding for the implementer: modules and their interfaces, data shapes and schema changes, API
contracts, permissions, and how the parts interact. Each item follows from a decision above or
from the existing code.>

<A diagram wherever a picture is clearer than prose, with a sentence before it that says what it
shows.>

## Left to the implementer

<Choices the implementer may make. Anything not named here or in the technical design is limited
to local code structure.>

## Acceptance criteria

1. <An outcome someone can observe>. Test: <the existing test or suite to extend, or the new test
   and the level it runs at>.

## Out of scope

<Related work this spec leaves out on purpose.>

## Open questions

1. <Question>. Options: <option A> (<what it implies>), <option B> (<what it implies>).
   Recommended: <option A>, because <reason>.
```
