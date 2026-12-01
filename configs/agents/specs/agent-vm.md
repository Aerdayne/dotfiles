# One sandbox machine per agent task

Status: agreed on 2026-12-01

## Problem

Coding agents run on the laptop today. They stop when it sleeps, share its CPU and memory, and can reach
everything the laptop can. There is no way to give one task its own machine that keeps working with the laptop
closed, and no way to start one from herdr with a key, the way a local pane starts. An employer may later need
the same flow on its own infrastructure, so the provider-specific parts must be replaceable without touching
the rest.

The change: an `agent-vm` command with one adapter per sandbox system, Boat first, started from a herdr key.

## Example

1. In herdr on the laptop, the user is in a pane inside a clone of `OWNER/REPO` and presses the new-box key.
2. A popup asks for a task name, a repository and an agent. The user types `fix-login`, keeps the prefilled
   `OWNER/REPO` and the default agent, Claude Code.
3. The git account for `OWNER` is `personal`, and `~/.config/agent-vm/config` maps `personal` to the adapter
   `boat`. `agent-vm-boat create fix-login` starts a Boat sandbox from the saved snapshot `agent-base`, with the
   GitHub, Claude and ChatGPT logins from the Boat environment.
4. `agent-vm` clones the default branch of `OWNER/REPO` on the box, adds the box to herdr as the machine
   `fix-login`, opens a workspace `fix-login` on it in `~/REPO`, and types `claude` into its shell.
5. The user gives the first prompt and closes the laptop. The agent creates a branch, works, pushes and opens
   a pull request. Pressing ctrl+d in that pane returns to the box's shell, where `codex` can be started.
6. Two hours after the last agent turn, terminal input or CPU activity, the box's keep-alive stops extending
   Boat's timer and Boat stops the box. The disk is kept; billing stops.
7. The next day, `agent-vm resume fix-login` starts the box again and rewrites its SSH entry. herdr reconnects,
   and the box's herdr server restores the workspace and resumes the Claude Code conversation.
8. After the pull request is merged, `agent-vm rm fix-login` checks that nothing is uncommitted or unpushed on
   the box, deletes the sandbox, and removes the herdr machine and the SSH entry.

## Decisions

1. Shape: "I want our solution to be as generic as possible with clear seams for adapters/plugins for specific
   logic."
2. Goal: agents keep running with the laptop closed ("yes, that's ultimately the goal"); "the phone is not the
   goal, I'm going to do 90% of work here on my laptop via tui, phone is just nice to have."
3. First adapter, Boat, without an account: "build it as a best effort (by looking at their whole documentation
   and maybe finding their source code/repos) and explicitly mention briefly in a readme or somewhere that this
   is experimental".
4. Branches: "shouldn't the agent/llm in the box figure this out itself when it actually need to create a branch
   and commit". `agent-vm` creates no branch.
5. Code on the box: an optional `OWNER/REPO` whose default branch is cloned; the owner picks the git account and
   with it the adapter; without a repository, the default account (answer "A").
6. Adapter seam: a program `agent-vm-<name>` on PATH with fixed commands, chosen per git account in a local file
   `~/.config/agent-vm/config` (answer "A").
7. Machine preparation: adapters return a ready machine made from a base image that an adapter command `base`
   builds once (answer "A").
8. Lifetime: a keep-alive with a quiet period, 2 hours by default and settable per task: "A as long as we can
   make it 'correct' and efficient".
9. Removing: `rm` deletes the machine but refuses while the box has uncommitted or unpushed work, unless
   `--force` (answer "A").
10. Pausing: `stop` and `resume` as optional adapter commands ("would we still be able to 'sleep'/'pause' for
    boat?", then "yes").
11. Starting a task: "I almost never want to run explicit commands like that in my usual flow, just a hotkey or
    something in herdr ... open alacritty, ctrl+z v or h, and then invoke claude or something in that window".
    Both a herdr key and the `agent-vm` command.
12. Agent: "explicit flag, claude by default - need an ability to also just ctrl+d and enter the cli in that
    sandbox to launch codex - exactly how I'd do this in my local terminal".
13. herdr: the TUI, on the laptop and on the boxes (decision 2).
14. Tests: a test adapter on a local isolated OrbStack machine for the shared part, and a fake `boat` command for
    the Boat adapter (answer "A").
15. This change is the spec only: "right now we just do the spec AND once we done we commit it to dotfiles, I
    don't want to start building this now."
16. Where the spec lives: "configs/agents/specs/agent-vm.md".
17. An `agent-vm list` command showing each task, its adapter and its state: "yes".
18. An agent waiting for the user (herdr status `blocked`) counts as idle: "yes".
19. The popup prefills the repository of the pane it is opened from: "yes".

## Technical design

### Parts

- `agent-vm`: the shared command. Plain POSIX shell, like `stack-cleanup` and `agent-box.sh`, runnable by hand
  and printing what it did. It needs only ssh, git and herdr on the machine that runs it, so it is not tied to
  the laptop.
- Adapters: programs named `agent-vm-<name>` on PATH, in any language. `agent-vm` finds them by name, the way
  git finds `git-<name>`. The Boat adapter lives in the dotfiles; an employer's adapter lives in the employer's
  repository and only has to be on PATH.
- The keep-alive: a systemd timer and script in the base image, on every box.
- A herdr key binding of type `popup` in `configs/herdr/config.toml` that runs `agent-vm new` interactively.

### Commands

- `agent-vm new <task> [OWNER/REPO] [--agent claude|codex] [--quiet HOURS]`
- `agent-vm stop <task>` and `agent-vm resume <task>`
- `agent-vm rm <task> [--force]`
- `agent-vm list`: every task with its adapter, account and state
- `agent-vm base [<adapter>]`

### Adapter contract

Every adapter implements `base`, `create <task>` and `remove <task>`. `stop <task>`, `resume <task>`,
`status <task>` and `keepalive <seconds>` are optional; an adapter that lacks one exits with a reserved exit
code, and `agent-vm` says the system does not support it.

- `base`: builds or refreshes the base image (see Base image).
- `create <task>`: returns a running machine made from the base image, with its credentials in place. It prints
  what `agent-vm` needs to reach it: host, port, user, identity file and host key.
- `resume <task>`: prints the same fields again, because the address and host key can change.
- `status <task>`: prints `running`, `stopped` or `gone`. `agent-vm list` shows `unknown` for an adapter
  without it.
- `keepalive <seconds>`: runs on the box. It moves the system's own stop timer to that many seconds from now.
- Credentials are the adapter's job: `agent-vm` never handles a secret. The README lists what each harness needs
  so an adapter can provide it: Claude Code (`CLAUDE_CODE_OAUTH_TOKEN`, an API key or a `/login`), Codex
  (`~/.codex/auth.json` or an API key), GitHub (a gh login or `GH_TOKEN`).

### Choosing the adapter

- With `OWNER/REPO`, the account is the one `git account` uses for `OWNER`; without one, the default account.
- `~/.config/agent-vm/config` maps accounts to adapters, for example `personal=boat`. It is local and never in the
  repository. A missing mapping stops `agent-vm` with the file and the line to add.
- Adapter settings (for Boat: the environment name and machine size) live in the same file under the adapter's
  name.

### SSH and herdr

- `agent-vm` keeps one SSH host entry per task, with the host key pinned in its own known_hosts file, in a folder
  that `~/.ssh/config` includes. It never edits `~/.ssh/config`: when the `Include` line is missing, it stops and
  prints the line.
- herdr's saved machine points at that host entry, so a resume rewrites only the entry. Open herdr clients
  recheck failed connections by themselves.
- `new` then runs `herdr machine add <host entry> --label <task>`, `herdr --machine <task> workspace create` in the
  repository folder (or the home folder), and `herdr --machine <task> pane run` to type the agent command into
  the pane's shell. Exiting the agent leaves that shell open in the same folder.
- Splits (prefix+v, prefix+h) in a box workspace open shells on the box.
- The key's popup asks for the task name, the repository and the agent, then runs `agent-vm new`. The
  repository is prefilled from the folder of the pane the popup was opened from (herdr passes that pane to
  popup commands as `HERDR_ACTIVE_PANE_ID`), when that folder is a GitHub clone.

### Base image

The adapter's `base` command produces an image with:

- everything `agent-box.sh` installs (tools, the dotfiles and their agent setup);
- herdr, at a version compatible with the laptop's, because `herdr machine add` cannot install it without a
  person at a terminal; and herdr's Claude Code and Codex integrations, which report each agent's state and
  session for restore;
- the herdr server as an enabled user service, so it starts again after a resume;
- the keep-alive timer.

Credentials never go into the base image.

### Keep-alive

- A check runs at a fixed interval of at most 5 minutes. The box counts as active when any of these holds:
  - an agent in `herdr agent list` on the box has the status `working` (an agent waiting for the user,
    `blocked`, counts as idle);
  - a terminal on the box received input within the quiet period;
  - the CPU was busy within the quiet period.
- When the box is active, the check calls the adapter's `keepalive` with the quiet period. Otherwise it does
  nothing. The system's own timer then stops the box once nothing was active for the quiet period. If the
  keep-alive itself fails, the box still stops at the end of the quiet period.
- `new` starts the machine with its timer set to the quiet period.

### Remove

- `rm` looks at every git repository in the box's home folder. Uncommitted changes, or commits that no remote
  has, make it refuse and list them, unless `--force` is given.
- It then calls the adapter's `remove`, runs `herdr machine remove`, and deletes the SSH entry and the local task
  record.

### Boat adapter

Experimental. The README says so, and that it has not been run against a real account. Facts from Boat's
documentation that it relies on:

- The base: `boat new`, run `agent-box.sh`, `boat snapshot <id> agent-base`, then delete that sandbox.
- `create`: `boat new --from agent-base --environment <name> --name <task> --ttl <quiet period>` with `--json`.
  The environment holds the GitHub access, the Claude and ChatGPT logins and the secrets.
- SSH: authorize a key, then connect to `sshEndpoint` when it is set, else to the machine IP on port 22, with
  the host key from the API. In the first seconds of a start or resume, SSH can answer `sandbox_restoring` or
  `sandbox_securing`; retry.
- `stop` is free and keeps the disk for 14 days. Memory survives only a resume within about 10 minutes.
  `resume` gives a new address and host key.
- `remove`: `boat delete <id> --yes`.
- `keepalive`: the in-sandbox Boat key, which acts only on its own sandbox, sets the sandbox's remaining time.
  The environment must pass Boat credentials to the sandbox. The exact call is not in the docs that were read;
  confirm it on first real use.
- Boat's own repository setup scripts and integrated agents are not used.

## Left to the implementer

- File layout, the task record format, and the exact output format between `agent-vm` and adapters (documented
  in the README).
- The keep-alive interval (at most 5 minutes), the CPU threshold and how terminal input is measured.
- The herdr key: a prefix key not used yet in `configs/herdr/config.toml`.
- Names of the SSH host entries and the folder that holds them.

## Acceptance criteria

1. `agent-vm new demo OWNER/REPO` with the OrbStack test adapter leaves a box with the repository's default
   branch cloned and no new branch, the box in herdr as `demo`, and a focused workspace on it with Claude Code
   running in the repository folder. Test: a new end-to-end script against an isolated OrbStack machine, run by
   hand.
2. Without a repository, the workspace opens in the box's home folder and the default account's adapter is used.
   Test: the end-to-end script.
3. `--agent codex` starts Codex. Exiting the agent leaves a shell on the box in the same folder. Test: the
   end-to-end script, reading the pane with `herdr pane read`.
4. A split in the box workspace opens a shell on the box. Test: the end-to-end script, running `hostname` in the
   new pane.
5. The herdr key opens a popup that asks for the task, repository and agent, with the repository prefilled
   from the pane it was opened from, and then does what criterion 1 describes. Test: a manual step printed by
   the end-to-end script.
6. An account without a mapping stops `agent-vm` with the file and line to add; a second adapter on PATH works
   without changing `agent-vm`. Test: a new script with stub adapters that record their calls.
7. `rm` refuses while a repository on the box has uncommitted changes or unpushed commits, lists them, and removes
   everything with `--force`: the machine, the herdr machine, the SSH entry and the task record. Test: the
   end-to-end script.
8. After `stop` and `resume`, the SSH entry holds the new address and host key, the workspace is back in herdr,
   and the agent's conversation is resumed. Test: the stub script for the rewritten entry (the stub returns a new
   address and host key); the end-to-end script with `orb stop` and `orb start` for the restore.
9. The keep-alive calls `keepalive` at every check while an agent works, while terminals receive input or while
   the CPU is busy, and makes no call once all three have been quiet for the quiet period, so the box stops at
   most one interval after the quiet period ends. An agent with the status `blocked` counts as idle. Test: a
   new keep-alive test with faked herdr status, terminal times and load.
10. The Boat adapter sends the documented commands and flags, retries `sandbox_restoring`, and reads the new
    address and host key on resume. Test: a new script with a fake `boat` on PATH that returns outputs from
    Boat's docs.
11. `agent-vm list` shows every task with its adapter, account and state, and `unknown` as the state for an
    adapter without `status`. Test: the stub script.
12. The README documents the adapter contract, the credentials each harness needs and the `Include` line, marks the
    Boat adapter experimental, and names no employer or person. Test: a read-through review.

## Out of scope

- The phone. herdr's TUI docs describe the path: an SSH app on the phone that runs `herdr` on the box. A stable
  address for a box (for example Tailscale) comes with that later piece.
- The Herdr desktop app and herdr-core.
- Other adapters, including any employer's.
- Starting or resuming tasks from the phone.
