# Agents

Instructions, skills and settings for Claude Code, Codex and Amp that apply to every project.

- `AGENTS.md` is linked to `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`. Every session reads all of it, so it
  stays short.
- `skills/` holds one folder per skill, linked into `~/.claude/skills/` and `~/.agents/skills/`. In Claude Code a
  user skill hides a project skill with the same name, so names are specific.
- `claude/agents/` holds Claude Code subagents, linked into `~/.claude/agents/`. `reviewer` reviews a finished
  change against its request and can only read, and `researcher` runs one workstream of the researching skill;
  both run on Opus. `implementer` builds one slice of an agreed spec test-first and doesn't commit; it runs on
  Sonnet at medium effort. A project's subagent with the same name wins.
- `claude/settings.json` and `claude/statusline.sh` are linked into `~/.claude/`. `/config`, `/model`, `/effort`,
  `/autocompact` and plugin installs write to this file, so their changes show up here as a diff to keep or revert.
  Settings for one machine or employer, such as auto mode rules, go in
  `/Library/Application Support/ClaudeCode/managed-settings.json` (admin rights), since Claude Code reads auto mode
  rules only from user, managed or `--settings` files. The commit hook refuses this file while it holds auto mode
  rules or a path inside a home folder.
- `claude/output-styles/plain-replies.md` is linked into `~/.claude/output-styles/` and chosen by `outputStyle` in the
  settings. Claude Code sends it with every request, so it repeats the few reply rules of `AGENTS.md` that sessions
  kept missing. Subagents don't get it. A changed style applies to sessions started afterwards.
- `codex/config.toml` holds Codex's base settings. Codex keeps its own state in `~/.codex/config.toml`, so that
  file can't be a link: `codex/apply-config.py` writes only the base keys into it and prints what changed
  (`--dry-run` only shows).
- `specs/` holds specs for work not built yet.

Project knowledge (conventions, architecture, tickets, setup scripts) belongs in each project's repository, and the
project wins when it disagrees with this folder. Nothing employer-specific goes here: the repository is public.

## Install

`install.sh` is plain shell: on a fresh machine or in a sandbox, clone the repository and run it. `./install` runs
it as part of the full Mac setup. It links the setup into `~/.claude`, `~/.codex` and every `~/.claude-*` and
`~/.codex-*` folder, renames files that aren't links yet to `*.before-dotfiles`, and removes broken links left by a
renamed or deleted skill. It needs Python 3 for the Codex settings and jq for the status line.

## Amp

Amp threads in the cloud can't read this folder, so Amp holds copies. This folder is the source; change things here
and copy them over, never the other way.

- `AGENTS.md` is Amp's Global AGENTS.md, which takes at most 8,000 characters, so this file stays under that.
- `amp/puck-instructions.md` is the Puck instructions setting. Puck and Spaces don't get Global AGENTS.md.
- `amp/prompts/review.md` replaces the text of Amp's built-in `review` prompt, which the Review button sends.
- `skills/` is copied into the private Amp user skills repository. Skills tied to one employer live only in that
  repository and never here.

`amp/sync.sh` copies the skills, commits and pushes them, and prints where each setting goes; Amp has no CLI for
settings, so paste them or ask an Amp thread to apply `amp/`. `amp/sync.sh --dry-run` only shows what differs. A
skill removed here stays in the Amp repository until it is deleted there.

## Accounts

`claude` and `codex` (fish functions in `configs/fish/conf.d/03_agent_accounts.fish`) use the git account of the
repository they start in (see `configs/git`): personal uses `~/.claude` and `~/.codex`, an account such as work
uses `~/.claude-work` and `~/.codex-work`, each with its own login, history, memory, plugins and limits. The first
start for a new account creates its folders and runs `install.sh`; sign in there once (`/login`, `codex login`).
Setting `CLAUDE_CONFIG_DIR` or `CODEX_HOME` overrides the choice. On an employer's machine, use only its account:
`set -U agent_main_account work`, run once there, makes work repositories use `~/.claude` and `~/.codex` too.

## Models and context

Every turn re-reads the whole conversation, so sessions compact at 400k tokens instead of near 1M. For one longer
session, start it with `claude --autocompact 600k`. The status line and herdr's sidebar show the percentage of the
compaction point that Claude Code reports. Claude Code doesn't report the compaction point itself, so the status line
works it out from that whole-number percentage and rounds it to the nearest 100k. Before compacting,
`claude/hooks/compact-instructions.md` tells the summary what to keep. Subagents run on Sonnet unless their
definition names a model; forks and the built-in Explore and Plan agents keep the session's model, except Explore in
a Fable session, which runs on Opus.

## Asking first

Both harnesses ask before a force-push and before `--no-verify`, even when an agent ignores `AGENTS.md`.

- Claude Code: `claude/hooks/ask-first.sh` catches the flags in any position, including `-fu`, `--mirror` and `+`
  refspecs, and asks before reading `.env` files other than examples. It can't see into scripts or git aliases.
- Codex: `codex/ask-first.rules` matches only the start of a command, so `git push origin main --force` isn't
  caught. With the base setting `approvals_reviewer = "auto_review"`, Codex's reviewer agent answers these prompts
  and refuses unless the conversation shows the user asked for it; Codex then asks in the chat.
  `approvals_reviewer = "user"` sends every prompt to the user.

## Stack cleanup

`bin/stack-cleanup` (linked into `~/.local/bin/`) cleans up Docker Compose stacks that agents leave in git
worktrees. When in doubt it keeps a stack.

- A stack in a worktree is stopped, data kept, after 2 hours with no process in the worktree and no change to its
  files, its git index or HEAD, or its containers.
- A stack whose worktree was deleted is stopped at once and removed with its volumes after 7 days, if an earlier
  run saw the folder as a worktree (`~/.cache/stack-cleanup/seen`) or its repository still lists it.
- Every other stack is kept: main checkouts, folders outside git, submodules, project names once used by a main
  checkout, and containers without a full folder path (other machines, dev containers).
- A compose network that no container uses is removed after 2 hours; compose recreates it when needed.

Both harnesses run `stack-cleanup --auto` at session start: in the background, at most every 15 minutes, logging to
`~/.cache/stack-cleanup/log`. Codex asks once in `/hooks` before trusting it. `stack-cleanup` alone shows what it
would do; `--apply` does it.

## Agent boxes

`agent-box.sh` turns a fresh Debian or Ubuntu machine into an agent box: Docker with compose, gh, gitleaks (pinned
and checksum-checked), mise with Node, Codex and Claude Code, this repository and `install.sh`. Run it as a user
with sudo, and again to update:

```sh
curl -fsSL https://raw.githubusercontent.com/Aerdayne/dotfiles/master/configs/agents/agent-box.sh | sh
```

A project's toolchain, services and secrets come from its own setup scripts. `herdr machine add <ssh host>`, run in
a terminal on the Mac, asks once to install herdr on the box and adds it to herdr's sidebar; its panes keep running
when the Mac disconnects. An ordinary OrbStack machine can read the Mac's home folder, run Mac commands and reach
its network services; `orb create --isolated --isolate-network` blocks all three.

## Status line

It shows the account, model and effort, folder and branch, pull request, context use, the 5-hour and weekly limits,
a gateway spend limit, the prompt cache, the session's cost at API list prices (not what a subscription pays),
changed lines and duration. Claude Code doesn't give status line scripts the amount spent on usage credits, so the
script reads it from the undocumented address `/usage` uses: at most once every 3 minutes, with a 30-minute pause
after a failure other than being offline and the wait Anthropic asks for after HTTP 429, cached in `~/.cache/claude-statusline/`. It also asks
for banked limit resets (`?cedar_ember=1`), which Anthropic reports only to a request that names itself as Claude Code, so
it sends Claude Code's user agent with the version of `~/.local/bin/claude`. It reads the
Claude Code login token (macOS Keychain or `~/.claude/.credentials.json`), sends it only to `api.anthropic.com`, and
doesn't send it once it has expired; `state.json` there records how the last try went. Each update also saves the
5-hour and weekly limits to `live.json` there, dated by the session's last reply, for the usage item in the menu bar (`configs/hammerspoon`), which runs
the same refresh between sessions. Inside herdr it also gives herdr's sidebar
the model, effort and context size, and clears them when the session ends.
