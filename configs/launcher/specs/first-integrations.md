# First integrations

## Problem

Several things are still done outside the launcher: killing a process in Activity Monitor or htop, taking
CleanShot captures from its menu bar icon, formatting JSON by pasting it into an editor, opening Obsidian notes,
checking battery and memory, and starting or stopping OrbStack. Some menu bar icons exist only for these.

## Solution

- Processes: two provider menus, by CPU and by memory, with one row per app and one per other process. Enter
  sends TERM, Alt sends KILL.
- System info: a provider with one row each for CPU, memory, disk, battery and uptime.
- Obsidian notes: a provider with every note of every vault.
- CleanShot: one menu entry per CleanShot command, through its `cleanshot://` links.
- Format: JSON on the clipboard formatted (copied and shown in VS Code) or minified (copied).
- Remove paywall: Chrome's current tab opened on archive.is.
- OrbStack: a toggle that shows whether it runs and starts or stops it.
- Colour picker: an entry that shows the macOS colour sampler and copies the picked colour as hex.

Considered and rejected:

- CPU from `top`: it needs two samples a second apart. `ps` for processes and `fastfetch` for system info return
  in under 0.3 s.
- One row per process for apps: Chrome alone runs 30 processes, so killing an app would take 30 actions.
- The colour picker as a script: no shell command shows the sampler, and a Swift script is compiled on every run.

## What exists today

- `ps -A` lists every process without a password: 987 on 2026-12-11, 642 of them the user's. Signalling another
  user's process fails: `kill -0 447` (syslogd, root) gives "Operation not permitted".
- `ps -o comm` gives the executable path; 146 processes ran from inside an `.app` bundle.
- `fastfetch --format json -s CPUUsage:Memory:Disk:Battery:Uptime` runs in 0.23 s and gives per-core usage,
  memory used and total, each mount's free and total bytes, battery capacity, status and cycle count, and uptime
  in milliseconds. It gives no battery time; `pmset -g batt` does.
- Obsidian lists its vaults in `~/Library/Application Support/obsidian/obsidian.json` (`vaults.<id>.path`). The
  vault had 859 notes, listed by `find` in 0.05 s.
- CleanShot X registers the `cleanshot` URL scheme (its `Info.plist`). The commands are those of Raycast's
  CleanShot X extension (`raycast/extensions`, `extensions/cleanshotx/src`, read 2026-12-11).
- `orb status` prints `Running` and returns in 0.01 s.
- Raycast's Color Picker calls `NSColorSampler().sample()` (`extensions/color-picker/swift/color-picker/Sources/
  ColorPicker.swift`, read 2026-12-11).
- Not verified: whether macOS offers Touch ID in the administrator prompt of `osascript`.

## Decisions

1. Order: "yes, let's do it like that, but I think I'll want the whole thing in any case at some point", to the
   proposal of doing first what needs only menu entries and scripts (this spec), then the colour picker, then
   typed text and folder menus with file search, then the translator.
2. Processes: "a small launcher menu for processes and stuff, which are sortable by cpu/memory/other resource with
   an action to kill any of them (gracefully or -9)", and "why no system processes?".
3. JSON: "would be nice to also be able to view it, because in most of these cases I'd want to see it afterwards
   anyway by pasting somewhere".
4. OrbStack: "maybe only useful that i see it's running so I can kill it so that it stops wasting resources".
5. Menu bar: "hammerspoon shoudl be gone imo", then "yes" to hiding its icon.
6. Other users' processes: "keep the prompt", to the choice between the administrator password prompt and a
   sudoers rule that lets `kill` run without a password.
7. OneDrive: "yes, keep the bar", to keeping its menu bar icon as the place that shows transfers, since it offers
   no command for its status or for pausing.
8. File search: "it was fd".
9. Remove paywall: "1. yes", to keeping Enter on the newest saved copy and adding Alt "Archive it now", after
   archive.today showed "No results" for an article nobody had saved.

## Technical design

- Menu entries in `menu.json`:
  - Processes (`processes`), with By CPU (`processes-by-cpu`) and By memory (`processes-by-memory`).
  - Obsidian notes (`obsidian-notes`) at the top level.
  - CleanShot (`cleanshot`), one child per command: capture area, previous area, fullscreen, window, scrolling
    capture, self-timer, capture text, record screen, pin, annotate (`open-annotate`), open from clipboard, open
    history, restore recently closed, toggle desktop icons. Each runs `open cleanshot://<command>`.
  - Format (`format`) with Format JSON and Minify JSON.
  - Chrome: Remove paywall from the current tab.
  - Toggles: OrbStack running.
  - System: System info (`system-info`).
  - Pick a color (`color-picker`) at the top level.
- `processes-by-cpu` reads `ps -A -o pid=,user=,%cpu=,rss=,comm=`. `processes-by-memory` is a link to it; the
  script sorts by the name it was started as.
  - Processes whose path contains `.app/` group under the outermost bundle, named after it. Every other process
    is its own row. Pids 0 and 1 are left out.
  - Subtitle: "CPU <sum>%, <resident memory>, <n> processes" or "pid <pid>", then the owners other than the user.
    Resident memory summed over a group counts shared memory more than once.
  - Enter "Kill" runs `kill -TERM <pids>`, Alt "Kill -9" runs `kill -KILL <pids>`. When a row has another user's
    process, both go through `osascript -e 'do shell script "..." with administrator privileges'` and are
    labelled "as admin".
  - Icon: the app for bundles in the app index folders, `macwindow` for other bundles, `gearshape` otherwise.
- `system-info` rows, each copying its title on Enter (replaced by a built-in menu in `specs/system-info.md`):
  - "CPU <average>%", subtitle "Average of <n> cores, busiest at <max>%".
  - "Memory <used> of <total>" in GB of 2^30 bytes, subtitle the percentage.
  - "Disk <free> free of <total>" for `/`, in GB of 10^9 bytes.
  - "Battery <capacity>%", subtitle the status, the `pmset` time remaining when there is one, and the cycle count.
    No row without a battery.
  - "Up <d> d <h> h" or "Up <h> h <min> min", subtitle the boot time.
- `obsidian-notes`: every `*.md` file under each vault, skipping `.obsidian` and `.trash`, sorted by title. Title
  is the file name without `.md`, subtitle the vault and folders joined by " / ". Enter opens
  `obsidian://open?path=<path>`, Alt shows the file in Finder. No `obsidian.json` gives no items; a vault folder
  that doesn't exist fails the provider.
- Format JSON: `pbpaste | jq --indent 2 .`; on success the result is copied, written to
  `$(getconf DARWIN_USER_TEMP_DIR)launcher-clipboard.json` and opened with `code`. Minify JSON copies
  `jq -c .`. Invalid JSON fails with jq's message and leaves the clipboard as it was.
- Remove paywall: the URL of Chrome's active tab through AppleScript, opened as `https://archive.is/newest/<url>`.
  Alt "Archive it now" opens `https://archive.today/?run=1&url=<url>`, the URL percent-encoded, which asks
  archive.today to save the page now. Not verified: a 2025 report says `run=1` now only fills in the form.
- OrbStack running: checked when `orb status` prints `Running`; the action runs `orb stop` then, else `orb start`.
- Colour picker: `"builtin": "color-picker"` makes an entry an action, next to `run`; `apps` and `clipboard` stay
  menus. An entry with both `builtin` and `run`, or with `checked` or `alt`, is an error. Enter hides the panel
  and shows `NSColorSampler`. A picked colour is converted to sRGB, each channel clamped to 0 to 1 and rounded,
  and copied as lowercase `#rrggbb` through the launcher's own clipboard write, so the history doesn't keep it.
  Esc copies nothing. A colour that can't be converted to sRGB shows the error bar.

## Left to the implementer

- SF Symbols, aliases and the order of the new entries.

## Acceptance criteria

1. Each new provider's output parses. Test: recorded outputs of `processes-by-cpu`, `system-info` and
   `obsidian-notes` in `ProviderTests`' fixtures.
2. `menu.json` loads with the new entries. Test: the launcher log line after saving it.
3. `"builtin": "color-picker"` loads as an action and is an error together with `run`; the hex value rounds and
   clamps each channel. Test: `MenuFileTests` and `ColorTests`.
4. By hand on this Mac, in the README checklist: the Processes, System info and Obsidian notes menus load; Kill
   ends a process of the user's; a CleanShot entry starts a capture; Format JSON copies and shows the result;
   Remove paywall opens archive.is; the OrbStack toggle shows its state; Pick a color copies a hex value.

## Open questions

1. Format JSON shows the result in VS Code. Recommended later: a text view in the panel, which the translator
   needs anyway.

## Out of scope

- File search and the translator, which come next in the order of decision 1.
- OneDrive, which keeps its menu bar icon (decision 7).
