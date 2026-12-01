# One sandbox machine per agent task

Status: agreed on 2026-12-01

## Problem

Coding agents run on the laptop today. They stop when it sleeps, share its CPU and memory, and can reach
everything the laptop can. There is no way to give one task its own machine that keeps working with the laptop
closed, and no way to start one from herdr with a key, the way a local pane starts. An employer may later need
the same flow on its own infrastructure, so the provider-specific parts must be replaceable without touching
the rest.

The change: an `agent-vm` command with one adapter per sandbox system, Boat first, started from a herdr key.

## Solution

- Each task gets its own machine, made from a prepared base image. It keeps working with the laptop closed and
  stops itself after a quiet period without activity.
- `agent-vm` does what every sandbox system shares: the SSH entry, the clone, the herdr workspace, starting the
  agent and the checks before removal. One adapter program per system does the rest: machines, the base image,
  credentials and the stop timer.
- A herdr key starts a task from the TUI. The agent runs in an ordinary shell on the box.
- Boat is the first adapter, written from its documentation and marked experimental.

Rejected alternatives:

- OrbStack machines on the laptop. They share the laptop's CPU and memory and stop when it sleeps, and an
  ordinary one can read and write the laptop's home folder.
- exe.dev as the first system. Its personal plans share one fixed pool of CPU and memory among all machines, and
  its handling of a Claude subscription was unclear. Its integrations, which keep keys outside the machine,
  remain an option for a later adapter.
- herdr-core and the Herdr desktop app. The Herdr phone app needs them, but the daily tool is the TUI, and the
  TUI reaches a phone through any SSH app.
- A fixed 24-hour limit per box. It bills idle hours and cuts off sessions that run longer.
- Boat's default auto-stop after 1 hour. It stops a box in the middle of work, because SSH and herdr activity do
  not extend it.
- `agent-vm` creating a branch per task. Not every task is branch work; the agent creates one when it needs it.
- Running `agent-box.sh` on every new machine. Every task would wait for a full install.
- Adapters as shell files that `agent-vm` loads, or as herdr plugins. Shell files limit adapters to shell, and
  plugins tie every adapter to herdr.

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

## What exists today

In this repository:

- `agent-box.sh` turns a fresh Debian or Ubuntu machine into an agent box: Docker, gh, gitleaks, mise with Node,
  Codex, Claude Code, this repository and `install.sh`. It does not install herdr.
- `git account` maps a repository's owner to a git account; the `claude` and `codex` fish functions use it to
  pick that account's folders.
- herdr runs as the TUI with ctrl+z as its prefix; prefix+v and prefix+h split panes. Claude Code and Codex
  report their state to herdr through hooks.
- The preparing-repositories skill gives projects a slow `setup` and a fast `start` command.

Boat, from its documentation, read on 2026-12-01 without an account:

- A saved snapshot holds the disk. An environment holds repositories, secrets and logins and is applied at every
  start; a sandbox made from a snapshot gets the environment named when it starts. ([saved
  snapshots](https://docs.boat.dev/snapshots/templates))
- Billing is per second while a sandbox runs. The default size, 4 CPUs and 8 GB, costs $0.036 an hour. A stopped
  sandbox is free and keeps its disk for 14 days. ([pricing](https://docs.boat.dev/pricing),
  [CLI](https://docs.boat.dev/cli-reference))
- A sandbox stops 1 hour after it starts or resumes, unless `--ttl` (up to 30 days) or `--no-auto-stop` says
  otherwise. Only Boat's own agent prompts extend that timer, not SSH. ([CLI](https://docs.boat.dev/cli-reference),
  [long-running tasks](https://docs.boat.dev/long-running-tasks))
- Memory survives a stop only for a resume within about 10 minutes. After that a resume is like a reboot: files
  stay, enabled systemd services and Docker containers start again, and the address and SSH host keys change.
  ([FAQ](https://docs.boat.dev/faq))
- Plain SSH needs an authorized key, the address from `sshEndpoint` or the machine IP, and the host key from the
  API. In the first seconds of a start, SSH can answer `sandbox_restoring`.
  ([SSH](https://docs.boat.dev/ssh-access))
- A sandbox can receive a Boat key that acts only on itself, so that it can stop and resume itself.
  ([access](https://docs.boat.dev/environments/access))
- Anyone with a shell in a sandbox is root there and can read its files and variables, including the GitHub
  token and the logins. ([security](https://docs.boat.dev/security))
- The CLI's source is not public: github.com/ariana-dot-dev/agent-server holds release files only.

herdr TUI 0.9.5, from its documentation:

- `herdr machine add` installs herdr on a remote machine after asking, and fails instead of installing when no
  terminal is attached. The laptop's and the box's versions only need to be compatible.
  ([connecting machines](https://herdr.dev/tui/docs/connecting-machines/))
- `herdr --machine <label>` sends CLI commands such as `workspace create`, `pane run` and `agent list` to a saved
  machine. ([CLI reference](https://herdr.dev/tui/docs/cli-reference/))
- A key binding of type `popup` runs a command in a popup, and the command gets the pane underneath as
  `HERDR_ACTIVE_PANE_ID`. ([configuration](https://herdr.dev/tui/docs/configuration/))
- After a server restart, the layout comes back and agents resume where their integration supports it.
  ([session state](https://herdr.dev/tui/docs/session-state/))
- An agent's status is `idle`, `working`, `blocked`, `done` or `unknown`. ([socket
  API](https://herdr.dev/tui/docs/socket-api/))
- The Herdr phone app works only with herdr-core, not the TUI ([mobile](https://herdr.dev/mobile/)). The TUI
  works from a phone through any SSH app that runs `herdr` on the machine.
  ([how to work](https://herdr.dev/tui/docs/how-to-work/))

Not verified:

- Every Boat fact above in practice: the CLI's JSON output, how soon SSH answers, whether the logins arrive, and
  the call that extends the timer from inside a sandbox.
- Whether herdr restores the Claude Code and Codex conversations on a Boat box after a resume, and whether herdr
  saves its session when Boat stops a box.
- Whether a split in a saved machine's workspace opens on that machine.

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

### How `agent-vm new` runs

The diagram follows one task from the key press to a running agent, with the connection and credential each
step uses. `QUIET` is the quiet period.

```mermaid
sequenceDiagram
    box Laptop
        participant U as User
        participant H as herdr TUI and CLI
        participant V as agent-vm
        participant A as agent-vm-boat
    end
    box Boat
        participant B as Boat API
    end
    box Box, a Boat sandbox
        participant S as sshd, port 22
        participant HS as herdr server
        participant C as claude
        participant K as keep-alive timer
    end
    participant G as GitHub

    U->>H: new-box key, popup asks task, repository, agent
    H->>V: agent-vm new fix-login OWNER/REPO
    V->>V: account for OWNER, adapter from ~/.config/agent-vm/config
    V->>A: create fix-login
    A->>B: boat new --from agent-base --environment NAME --ttl QUIET (HTTPS, Boat API key)
    B->>S: start from snapshot agent-base, write the environment's gh, Claude and Codex logins
    A->>B: authorize the SSH key, read address and host key
    A-->>V: host, port, user, identity file, host key
    V->>V: write the SSH entry and its pinned known_hosts
    V->>S: ssh with that key: gh repo clone OWNER/REPO
    S->>G: clone over HTTPS with the gh login
    V->>H: herdr machine add, then herdr --machine fix-login workspace create and pane run claude
    H->>HS: over SSH: start the server, create the workspace, type claude into its shell
    HS->>C: claude runs in ~/REPO, the TUI shows the pane
    C->>G: push a branch, open a pull request (gh login)
    loop every check, at most 5 minutes apart
        K->>HS: herdr agent list, terminal input times, CPU load
        K->>B: only when active: timer = now + QUIET (in-sandbox Boat key)
    end
```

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

### Box lifecycle

The diagram shows the states of a box and the command or timer that moves it between them.

```mermaid
stateDiagram-v2
    [*] --> running: agent-vm new, timer set to the quiet period
    running --> running: keep-alive finds activity, timer moved to now + quiet period
    running --> stopped: timer runs out after a quiet period without activity
    running --> stopped: agent-vm stop
    stopped --> running: agent-vm resume, SSH entry rewritten for the new address and host key
    running --> removed: agent-vm rm, nothing uncommitted or unpushed, or --force
    removed --> [*]
```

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
- `rm` on a stopped box: resume it for the checks, or refuse and say so.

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
