# Template for a project AGENTS.md

Fill in what applies and delete the rest. Every line is read in every session, so leave out anything an agent
can learn from the code itself.

```markdown
# <Project>

## Commands

- Setup, safe to rerun: `scripts/setup`
- Start local services for a session: `scripts/start` (writes `.env.local`)
- Fast tests: `<command>`; all tests: `<command>`
- Lint and format: `<command>`; type checks: `<command>`; build: `<command>`

## Layout

- `<folder>`: <what lives there>

## Where things go

- Specs: <folder or tracker>. Plans and working notes: <folder>, or outside the repository.

## Services and access

- Local, from compose: <services>
- Shared development or preview environments: <name, owner, how access is granted>
- Never production.

## Conventions

- <rules that can't be read from the code>

## Ask a person before

- <for example: migrations on shared data, releases, changes to CI or infrastructure>
```
