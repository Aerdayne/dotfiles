# Agents

Instructions, skills and settings for coding agents (Claude Code and Codex) that apply to every project.

- `AGENTS.md` is linked to `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`, so both load it in every session.
  It stays short, because every line is read in every session. Claude Code reads `AGENTS.md` only inside
  projects; its user-level file is still `~/.claude/CLAUDE.md`.
- `skills/` holds one folder per skill, linked into `~/.claude/skills/` and `~/.agents/skills/`. In Claude Code
  a user skill hides a project skill with the same name, so names should be specific.
- `claude/agents/` holds Claude Code subagents, linked into `~/.claude/agents/`. `reviewer` reviews a finished
  change against its request and can only read. A project's own subagent with the same name wins.
- `claude/settings.json` and `claude/statusline.sh` are linked to `~/.claude/`. Changes Claude Code makes to its
  settings (from `/config`, `/model` or a plugin install) show up here as a diff to keep or revert. Settings that
  belong to one machine or one employer, such as auto mode rules, go in
  `/Library/Application Support/ClaudeCode/managed-settings.json` instead (it needs admin rights); Claude Code
  reads auto mode rules only from user, managed or `--settings` files, never from a project. The commit hook
  refuses this file while it contains auto mode rules or a path inside a home folder.
- Both harnesses ask before a force-push and before `--no-verify` (which skips a repository's git hooks), even
  when an agent ignores AGENTS.md. In Claude Code, `claude/hooks/ask-first.sh` catches the flags in any
  position, bundled short flags such as `-fu`, `--mirror` and `+` refspecs, and also asks before reading `.env`
  files (example and template files are allowed). It can't see into scripts or git aliases. In Codex,
  `codex/ask-first.rules` (linked into `~/.codex/rules/`) only matches the start of a command, so
  `git push origin main --force` is not caught; Codex hooks can't ask, only block. With the base setting
  `approvals_reviewer = "auto_review"`, Codex sends these prompts to its reviewer agent instead of the user: it
  lets a high-risk command run only when the conversation shows enough authorization from the user, and
  otherwise refuses, after which Codex asks in the chat. `approvals_reviewer = "user"` sends every approval
  prompt to the user instead.
- `codex/config.toml` holds Codex's base settings. Codex keeps its own state in `~/.codex/config.toml` (trusted
  projects with absolute paths, plugins, hook hashes, MCP servers), so that file can't be a link:
  `codex/apply-config.py` writes only the base keys into it and prints what it changed. `--dry-run` shows the
  changes without writing.

`bin/stack-cleanup`, linked to `~/.local/bin/`, cleans up Docker Compose stacks that agents leave behind in git
worktrees. When in doubt it keeps a stack: losing ongoing work costs more than a stack left running. A stack in
a worktree is stopped, with its data kept, only when no process uses the worktree as its current folder and
nothing changed for 2 hours: no file in the worktree, no git index or HEAD update, no container start. A stack
whose worktree was deleted is stopped at once and removed with its volumes after 7 days, and only when there is
evidence the folder was a git worktree: an earlier run saw it as one (recorded in `~/.cache/stack-cleanup/seen`),
or its repository still lists it. Every other stack is kept: a main checkout, a folder outside git, a submodule,
a folder that vanished without that evidence, a project name once used by a main checkout, and containers
without a full folder path (other machines, dev containers). A compose network that no container uses (running,
stopped or only created) is removed once it is 2 hours old; networks hold no data, and compose creates them
again when a stack starts. Both harnesses run `stack-cleanup --auto` when a
session starts (`claude/settings.json`, `codex/hooks.json`); it runs in the background at most once every 15
minutes and logs what it stopped, removed or failed to change in `~/.cache/stack-cleanup/log`. `stack-cleanup`
on its own shows what it would do and changes nothing; `--apply` does it now.
Codex asks once in `/hooks` before trusting a new hook.

`agent-box.sh` turns a fresh Debian or Ubuntu machine (a VM or a sandbox) into an agent box: Docker with compose,
gh, gitleaks (pinned and checksum-checked), mise with Node, Codex and Claude Code, then a clone of this
repository and `install.sh`. Run it as a user with sudo, and again at any time to bring the box up to date:
`curl -fsSL https://raw.githubusercontent.com/Aerdayne/dotfiles/master/configs/agents/agent-box.sh | sh`. A
project's own toolchain, services and secrets come from that project's setup scripts, not from here. To work on
the box from herdr on the Mac, run `herdr machine add <ssh host>` in a terminal there (`<name>@orb` for an
OrbStack machine; create it with `orb create --isolated --isolate-network`, since an ordinary OrbStack machine
can read and write the Mac's home folder, run Mac commands and reach the Mac's network services): it asks once to install the Mac's herdr version on the box, starts herdr's server there and
adds the box to the sidebar, so its panes keep running when the Mac disconnects.

Each account gets its own folders. `claude` and `codex` (fish functions in
`configs/fish/conf.d/03_agent_accounts.fish`) use the git account of the repository they start in (see
`configs/git`): personal uses `~/.claude` and `~/.codex`, and another account, say work, uses `~/.claude-work`
and `~/.codex-work`. Each account then keeps its own login, history, memory, plugins and limits. The first start
for a new account creates its folders and runs `install.sh`, which links the same setup into every
`~/.claude-*` and `~/.codex-*` folder; sign in there once (`/login`, `codex login`). Setting `CLAUDE_CONFIG_DIR`
or `CODEX_HOME` yourself overrides the choice. The status line shows the account and reads that account's
usage. On a machine the employer provides, use only its account.

Project knowledge (conventions, architecture, tickets, plans, setup scripts) belongs to each project's
repository, and the project wins when it disagrees with this folder. Nothing employer-specific goes here: the
repository is public.

`configs/agents/install.sh` makes the links. It's plain shell with no dotbot, so in a sandbox or on a fresh
machine, cloning the repository and running it is enough. Python 3 applies the Codex settings and jq runs the
status line; the script says when either is missing. `./install` runs the same script as part of the full Mac
setup. Existing files that aren't links yet are renamed with the suffix `.before-dotfiles`, and broken links left
by a renamed or deleted skill are removed.

The status line needs jq. It shows the model and effort, the folder and branch, the pull request, context use,
the 5-hour and weekly limits with their resets, a gateway spend limit when there is one, the prompt cache, and
the session's cost at API list prices (what it would cost on the API, not what a subscription is charged),
changed lines and duration. Claude Code doesn't pass the amount spent on usage
credits to status line scripts, so the script reads it in the background from the address Claude Code's `/usage`
command uses. That address is undocumented and may change, so this is best effort: at most one request every
5 minutes across all sessions, a 30-minute pause after a failure, and the answer cached in
`~/.cache/claude-statusline/`. It reads the Claude Code login token (macOS Keychain or
`~/.claude/.credentials.json`) and sends it only to `api.anthropic.com`.
