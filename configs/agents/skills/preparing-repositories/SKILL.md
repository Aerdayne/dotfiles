---
name: preparing-repositories
description: >-
  Makes a repository ready for coding agents: a pinned toolchain, one slow setup and one fast start command,
  local services that several worktrees can run side by side, checks that match CI, secrets kept out of the
  repository, and a short project AGENTS.md. Use when starting a new project, joining an existing one, or when
  agents keep failing to install, run or test a project. Not for projects that already have their own setup
  process: extend that instead.
---

# Preparing repositories

The goal: on a fresh machine, in a sandbox or in a new worktree, an agent or a person installs, starts and
tests the project with a few documented commands, without secrets for most work, and several copies run at
the same time without getting in each other's way.

## Where things go

- Everything goes into the repository, in the places the project already uses: its task runner (Makefile,
  justfile, package scripts), its toolchain file, its compose file, its agent instructions. Add a new
  mechanism only where none exists.
- Adding a tool, a service or a CI change is a decision for the user: propose it with its cost and wait.
- Nothing personal or machine-specific goes in: no home paths, accounts, tokens or local hostnames.
- Commit the way the project commits.

## 1. Take stock first

Read before changing anything, and keep evidence for each point:

- setup steps in the README or contributing guide, and whether they still work;
- toolchain files (`mise.toml`, `.tool-versions`, `.nvmrc`, `.python-version`, dev container, Nix);
- task runner commands and package scripts;
- compose files: services, published ports, volumes, project names;
- CI configuration: the commands CI runs are the real definition of "the checks pass";
- how configuration is loaded, and `.env.example` or its equivalent;
- every external service the code talks to;
- existing agent instruction files.

Run the documented setup in a fresh worktree and note each failure. When the repository isn't the user's
alone, report the gaps and the proposed changes before making them.

## 2. Pin the toolchain

Each tool the project needs is pinned in a toolchain file in the repository, with one command that installs
them all. Use the project's mechanism; if there is none, use mise (`mise.toml` with exact versions). Nothing
may rely on what happens to be installed on the machine.

## 3. Two entry points: setup and start

- `setup` is slow, safe to run again and needs no secrets: tools, dependencies, builds, container images. Its
  result can be cached as a sandbox image, so it must not depend on anything that changes per session.
- `start` is fast and runs at the beginning of each session: it starts local services, waits until they
  answer, applies migrations to local databases, fetches development secrets when they are available, and
  writes the session's values (ports, URLs) to a git-ignored env file the app reads.
- When the project already has commands for these (`make setup`, `make dev`), use them. Otherwise add
  `scripts/setup` and `scripts/start`; skeletons are in [references/scripts.md](references/scripts.md).
- The same commands work on a laptop, in a worktree, in a VM and in a vendor's cloud environment.

## 4. Local services and parallel copies

- Prefer local services for development and tests: databases, caches, queues, storage emulators, and the local
  version of a hosted platform where its own tooling offers one.
- Several worktrees run at once. Publish no fixed host ports: let Docker choose and read the port with
  `docker compose port`. Keep compose's default project name, which comes from the folder, so each worktree
  gets its own containers and volumes. Share nothing between copies except read-only caches.
- Leave compose's own labels alone; cleanup tools find leftover stacks through them.

## 5. External services and secrets

- Sort each external dependency into one of three kinds: replaceable by a local service; needs a shared
  development or preview environment; production only. Agents never get production access.
- Tests and most work run with no secrets at all. Configuration comes from the environment, with a clear
  error naming any missing value, and `.env.example` lists every name with a fake value.
- When development secrets are needed, `start` fetches them from the team's secret manager with a
  development-only identity, short-lived and narrow where the platform allows. Secrets never go into the
  repository or into long-lived files.
- For each shared environment, write down what it is, who owns it and how access is granted.

## 6. Checks agents can run

One command each, matching CI exactly: fast tests, full tests, lint and format, type checks, build. Each exits
non-zero on failure and runs without network access unless it truly needs it. Note slow or flaky commands so
agents set timeouts and don't chase noise.

## 7. Project instructions

Write or update the project's `AGENTS.md` from [references/agents-md.md](references/agents-md.md): the commands
above, the layout, where specs, plans and notes go, conventions that can't be read from the code, and what
needs a person. Keep it short, because every line is read in every session. Claude Code reads `AGENTS.md` when
the project has no `CLAUDE.md`; if one exists, it imports the other with an `@AGENTS.md` line.

## 8. Prove it

In a fresh worktree, and in a clean container or sandbox when one is available:

1. Run `setup` twice; the second run changes nothing.
2. Run `start`, then every check.
3. Start a second worktree at the same time; both work.
4. Stop and start again.

Record the times, and everything that still needs a person, such as logins or secrets.

## New projects

Settle the stack with the user first. Then put the same pieces in from the first commit: toolchain file,
`setup` and `start`, compose for services, checks in CI, `AGENTS.md`. Begin without external services and add
each one together with its local replacement.

## Report

What exists now (files and commands), what was verified and how, the times, what still needs a person, and the
open questions.
