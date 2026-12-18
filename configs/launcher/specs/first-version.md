# Launcher on cmd + space

Status: agreed on 2026-12-11 (the user asked to build it straight after the spec: "do the spec and then implement
the first version immediately without waiting for me")

## Problem

Spotlight opens on cmd + space and mixes files, web results and apps, while the user only wants apps and their own
actions. The actions they use today are spread over skhd keys, Hammerspoon keys and shell scripts, and there is no
single place to search them. Raycast and Hammerspoon were considered and declined.

The change: a native launcher on cmd + space that finds apps, runs actions from a menu file, keeps a clipboard
history and fills menus from small provider scripts.

## Solution

- One AppKit app, `Launcher.app`, started by a LaunchAgent, written in Swift and built with SwiftPM and the Command
  Line Tools.
- Before typing it shows the top-level menus. Typing searches apps and every menu entry in one ranked list, with
  Omarchy 4's ranking.
- Apps come from a folder scan, kept current by an FSEvents watch. Actions, menus and exceptions come from
  `menu.json`.
- The clipboard is checked every 0.25 s and kept in a history menu with a preview.
- Integrations are executables in `providers/` that print JSON. They run when their menu opens.
- Colours, sizes and fonts come from one tokens file shared by every app built in these dotfiles, read through a
  small Swift package.

Rejected alternatives:

- Raycast or a Hammerspoon web view. The user wants their own UI ("can we just build our own raycast?").
- SwiftUI. Its macros don't compile with the Command Line Tools only ("external macro implementation type
  'SwiftUIMacros.StateMacro' could not be found").
- Electron or Tauri. They draw the UI in a web view and cost more memory.
- Watching cmd + C to catch every copy. It needs Input Monitoring and misses copies from menus and apps.
- Spotlight's own clipboard history. Other apps can't read it.

## Example

The user presses cmd + space in Slack, types `bal` and sees "Balance windows" (yabai) at the top, with its skhd key
shown as keycaps. They press Enter: the panel hides, `yabai -m space --balance` runs. They press cmd + space again,
open Clipboard, pick a copy from Alacritty and press Enter: it is pasted into Slack. They open "herdr agents", see
which agents wait for them, and press Enter on one: herdr comes to the front on that agent.

## What exists today

- Visual design: the Hyper + Space overlay CSS, `configs/hammerspoon/shortcuts.lua` from line 865 (Gruvbox, dark
  and light through `prefers-color-scheme`). The reviewed design: https://claude.ai/artifact/RxicBDKk8JdVGeaUCQauLT,
  version 1796936824-1f11, read on 2026-12-10.
- Ranking: Omarchy 4 `searchScore` in MenuModel.js, ported to JavaScript for the design canvas and checked with
  node on 2026-12-10.
- Toolchain: Swift 6.4.2 from `/Library/Developer/CommandLineTools`, no Xcode. `swift build` works. `swift test` runs Swift Testing (`import Testing`) tests only with
  `-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing`
  (checked 2026-12-11). XCTest is not there.
- Signing: `security find-identity -p codesigning` lists `yabai-cert` (self-signed, made by
  `configs/yabai/install.sh` line 38). macOS ties an Accessibility grant to the signature, so one certificate keeps
  the grant across builds (same file, line 35).
- cmd + space belongs to Spotlight: symbolic hotkey 64 is at its default. `configs/macos/set-defaults.sh` line 143
  shows how hotkeys are switched off. `activateSettings -u` exists in
  `/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/`.
- Links and start-up: `workflows/configs.conf.yml` links files, `workflows/startup.conf.yml` runs build scripts
  such as `configs/yabai/install.sh`.
- Tools, from `command -v`: yabai, jq and herdr in `/opt/homebrew/bin`, gh in `~/.local/bin`, sqlite3 and osascript
  in `/usr/bin`. A LaunchAgent gets only `/usr/bin:/bin:/usr/sbin:/sbin`.
- Clipboard: Maccy (`Maccy/Clipboard.swift`) and Clipy (`ClipService.swift`, every 500 ms) poll
  `NSPasteboard.general.changeCount` and skip concealed, transient and auto-generated types. On this Mac a probe
  checking every 0.25 s woke the processor from idle 16 times in 15 s and used 0.3 ms of CPU in 20 s (`top -c d`,
  2026-12-10).
- App folders on 2026-12-10: `/Applications` (and one level of subfolders), `/System/Applications` and its
  `Utilities`, `~/Applications`, `/System/Library/CoreServices/Applications`, plus
  `/System/Library/CoreServices/Finder.app`: 102 apps.
- Provider sources:
  - `yabai -m query --windows` gives `id`, `app`, `title`, `space`, `is-minimized`, `is-hidden`, `has-focus`.
  - `herdr agent list` prints `{"result": {"agents": [...]}}`. Each agent has `agent`, `agent_status` (seen:
    idle, working, blocked), `pane_id`, `workspace_id`, `cwd`, `focused` and `terminal_title_stripped`. Agents are
    focused with `herdr agent focus <target>`.
  - `configs/herdr/open-window.sh` brings the herdr window to the front.
  - Chrome keeps `~/Library/Application Support/Google/Chrome/Default/History` (SQLite, locked while Chrome runs).
    There is no `Bookmarks` file on this Mac.
  - `gh search prs --review-requested=@me` works with the current login.
  - VS Code is installed (`code` in `/opt/homebrew/bin`), but `~/Library/Application Support/Code/User/
    globalStorage` doesn't exist yet.

Not verified:

- Whether a Carbon hotkey on cmd + space works while Spotlight's hotkey is still on. The design switches
  Spotlight's off first.
- Which `<target>` forms `herdr agent focus` accepts; its help names only `<target>`.
- Chrome's AppleScript tab access from the launcher (it asks for Automation permission once). Not run here, to
  avoid a permission dialog.
- Where VS Code keeps recent projects: `state.vscdb`, key `history.recentlyOpenedPathsList`, is taken from VS
  Code's source and not seen on this Mac.
- Whether yabai tiles the launcher's panel.

## Decisions

1. Own native app: "can we just build our own raycast?", "as efficient in terms of resources and fast as possible".
2. Apps are dynamic: "when I download an app or something I expect it to be immediately (or on indexing)
   avaialbe"; "some special exceptions are fine".
3. Before typing: "menu groups".
4. Results: "let's stick with ranked list for now".
5. Hotkey: cmd + space ("would we be able to use cmd + space hotkey for it?"); name "launcher is fine as
   placeholder".
6. Toggles keep the launcher open, Esc closes it: "no, esc in that case I guess?".
7. The second action on Alt stays: "keep". It shows on the selected row while Alt is held (canvas, reviewed).
8. Clipboard history is in the first version: "I want clipboard history"; checked every 0.25 s: "yes".
9. One design system for all custom apps, light and dark following the system: "let's make our design system
   support both", "ideally somehow make it actually reusable across apps in code". Tokens file plus a shared Swift
   package: "yes".
10. Integrations as provider scripts: "yes, if we can create an efficient and ergonomic api for that (we'll be the
    only implementors...)". Format: "I think so, would check it out once you implement first stuff".
11. First integrations: yabai window search, herdr agents, Chrome (tabs, history, bookmarks), VS Code recent
    projects, GitHub (review requests, own pull requests, notifications): "1. yes".
12. After first use (2026-12-11): Enter on the Accessibility error bar opens the settings page ("yes").
13. Comfortable rows and a solid background; the newest 200 clipboard copies with no time limit; `#665c54` as
    light-mode `muted`, for the overlay too once it moves onto the tokens ("yes", 2026-12-11).
14. Toggle marks follow changes made elsewhere by re-checking every second while the panel is open ("yes",
    2026-12-11).
15. The clipboard history never keeps copies made in Passwords or Keychain Access, through a list of ignored apps
    ("yes"); no Touch ID or password in front of the history ("no need for touch id/password then"), 2026-12-11.

## Technical design

### Parts

How the parts connect and which files each one reads.

```mermaid
flowchart LR
  hotkey["cmd + space (Carbon hotkey)"] --> panel["Panel (NSPanel)"]
  apps["App index"] -->|FSEvents on app folders| panel
  menu["~/.config/launcher/menu.json"] -->|FSEvents, reload| panel
  tokens["~/.config/design/tokens.json"] --> design["Design package"] --> panel
  clip["Clipboard watcher, every 0.25 s"] --> store["~/Library/Application Support/Launcher/clipboard"]
  store --> panel
  panel -->|menu opens| providers["~/.config/launcher/providers/NAME"]
  providers -->|JSON on stdout| panel
  panel -->|run, open, copy, paste| system["shell, NSWorkspace, pasteboard"]
```

- `configs/design/`: `tokens.json` and the Swift package `Design`. `configs/launcher/`: the Swift package with the
  library `LauncherCore` (Foundation only, all logic that can be tested) and the executable `Launcher` (AppKit).
  `Launcher` depends on `Design` through a local package path.
- `configs/launcher/install.sh` builds a release, assembles `~/Applications/Launcher.app` (`LSUIElement`, bundle id
  `local.dotfiles.launcher`), signs it with `yabai-cert`, writes the LaunchAgent and restarts it. It prints each
  step and stops with an error when the certificate is missing.
- The LaunchAgent (`~/Library/LaunchAgents/local.dotfiles.launcher.plist`) has RunAtLoad, KeepAlive and ProcessType
  Interactive: without it launchd throttles the launcher as a background job, so it lags while other programs keep
  the CPU busy. Its PATH is
  `~/.local/bin:/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin`, and stdout and
  stderr go to `~/Library/Logs/launcher.log`.
- dotbot links `~/.config/launcher/menu.json`, `~/.config/launcher/providers/` and `~/.config/design/tokens.json`.
  `workflows/startup.conf.yml` runs `install.sh` after the yabai build.
- `set-defaults.sh` switches off Spotlight's hotkey 64 and runs `activateSettings -u`.

### Tokens

`tokens.json` holds every colour as a dark and a light value (`#rrggbb` or `#rrggbbaa`). The names are the
overlay's CSS variables plus `selection`:

- `bg`: dark `#1d2021f7`, light `#fbf1c7f7`
- `fg`: dark `#ebdbb2`, light `#3c3836`
- `muted`: dark `#a89984`, light `#665c54`
- `faint`: dark `#7c6f64`, light `#a89984`
- `line`: dark `#32302f`, light `#ebdbb2`
- `key`: dark `#282828`, light `#f2e5bc`
- `key-border`: dark `#504945`, light `#d5c4a1`
- `selection`: dark `#3c3836`, light `#ebdbb2`
- accents: `app` (`#fabd2f` / `#b57614`), `config` (`#fe8019` / `#af3a03`), `tmux` (`#b8bb26` / `#79740e`),
  `wm` (`#83a598` / `#076678`), `hs` (`#d3869b` / `#8f3f71`), `mac` (`#8ec07c` / `#427b58`), `warn` (`#fb4934` /
  `#9d0006`)

It also holds font sizes (`field` 20, `title` 15, `detail` 13, `body` 13, `small` 12.5, `key` 11.5; the system font
and the system monospaced font) and radii (`panel` 12, `row` 8, `key` 4). `Design` decodes the file and exposes
each colour as a dynamic `NSColor` that follows the current appearance. A missing name or a malformed value is an
error that names the token.

### Panel

- A borderless, non-activating `NSPanel` that can become key. It sits above normal windows, joins every desktop and
  shows over full-screen apps. It is 720 pt wide, centred on the screen under the mouse pointer, with its top edge
  15 % down the visible frame. The front app stays active.
- cmd + space shows it with an empty field at the top level, or hides it when it is showing. It hides when it
  loses key status, after any action except a toggle, and on Esc at the top level.
- The panel is built once at launch. The hotkey only fills and shows it; no scan, file read or process runs before
  it is visible.
- The layout follows the canvas (`comfortable`, `solid`):
  - The field row is 56 pt. It has a magnifier symbol, a chip with the current menu's path coloured by its tone,
    and the text field with the placeholder "Search apps and actions" or "Search <menu label>".
  - The rows are 44 pt with an 8 pt radius, at most 364 pt of list, then scrolling. Each row has an icon (28 pt:
    an app icon, or an SF Symbol on a `key` square with a `key-border` edge), the label with the matched part in
    `app` colour and semibold, and a detail in the entry's tone colour (`muted` for `app`). At the right edge it
    shows keycaps, a check mark for a toggle that is on, or a chevron for a menu. While Alt is held, the selected
    row shows its second action's label as a pill in their place.
  - The list's scrollbar is `key-border`, `faint` under the pointer, without a track, like the one in the hotkeys
    overlay. It is always 6 pt wide and 6 pt from the edge, and the rows of a list that scrolls end 10 pt earlier,
    which leaves 4 pt between them and the scrollbar. macOS shows it while scrolling and fades it out.
  - The footer is 37 pt. On the left it shows the selected entry's path, command or provider path (monospaced), or
    the copy's source. On the right it shows the primary label with an Enter keycap and the second label with Alt
    and Enter keycaps.
  - An error bar (`warn`) replaces the footer after a failure, with "Retry" on Enter and "Dismiss" on Esc.
  - In the Clipboard menu, the list is 330 pt wide and a preview pane on the right shows the text (monospaced) or
    the image, the source app, the time and the size.
- Keys: Up and Down, or control with N, P, J or K, move the selection. Enter runs the primary action, Alt + Enter
  the second one. Esc leaves a menu (going to its parent), or hides the panel at the top level. Backspace in an
  empty field leaves a menu.
- Colours follow the system appearance while the panel is open.

### Menu file

`menu.json` is read with JSON5 allowed (comments, trailing commas). It is reloaded when the file it links to
changes. If it fails to load, the previous menu stays and the panel shows the error with the file, line and reason
in its error bar until the file loads again. The first load must succeed or the app exits with that error.

```jsonc
{
  "hidden_apps": ["Claude Code URL Handler"],
  "app_aliases": { "Visual Studio Code": "code vscode" },
  "clipboard_ignored_apps": ["Passwords", "Keychain Access"],
  "entries": [
    { "id": "apps", "label": "Apps", "icon": "square.grid.3x3", "builtin": "apps" },
    { "id": "clipboard", "label": "Clipboard", "icon": "doc.on.clipboard", "builtin": "clipboard" },
    { "id": "yabai", "label": "yabai", "icon": "square.grid.2x2", "tone": "wm", "aliases": "tiling desktops" },
    { "id": "yabai.balance", "label": "Balance windows", "icon": "rectangle.split.3x1", "keys": "shift alt 0",
      "run": "yabai -m space --balance" },
    { "id": "toggles", "label": "Toggles", "icon": "switch.2", "tone": "mac" },
    { "id": "toggles.awake", "label": "Keep awake", "icon": "cup.and.saucer",
      "run": "pkill -x caffeinate || (caffeinate -dimsu >/dev/null 2>&1 &)", "checked": "pgrep -x caffeinate" },
    { "id": "windows", "label": "Windows", "icon": "macwindow.on.rectangle", "tone": "wm", "provider": "windows" }
  ]
}
```

- `entries` is ordered. The ids are dotted, and the parent of `a.b` is `a`, which must come earlier in the file. A
  menu is an entry with children, a `provider` or a `builtin`. An action has `run`. Anything else, or a duplicate
  id, is a load error.
- Fields:
  - `label` (required)
  - `icon`: an SF Symbol name, or `app:<app name or bundle id>`
  - `tone`: an accent token; inherited from the parent, `app` at the top
  - `aliases`, `description`
  - `keys`: shown as keycaps only, words separated by spaces
  - `important`: true or false
  - `run`, `checked`, `alt` (see actions)
  - `provider`, `builtin`
- `hidden_apps` removes apps by name or bundle id. `app_aliases` adds search words to apps.
  `clipboard_ignored_apps` names apps, by name or bundle id, whose copies the clipboard history never keeps.

### Search

- With an empty field, the top level shows the top-level menus in file order, and a menu shows its children.
- At the top level, a query searches all apps and all entries of the menu file at any depth. Inside a menu it
  searches that menu's children, including provider items and clipboard copies. Provider items and copies are not
  searched from the top level.
- An entry matches when every word of the query is in its name text (label, the last part of its id with `-` and `_`
  read as spaces, aliases, and for provider items the subtitle) or is a whole word of its description.
- The score follows Omarchy 4, lower first:
  - label equals the query: 0 (2 for a top-level entry)
  - an app whose label has the query as a whole word: 0
  - label starts with the query: 10
  - an app with a label word starting with the query: 12
  - label contains the query: 30
  - name text contains the query: 40
  - every word is a whole word of the description: 60
  - anything else that matched: 80
  - apps get 5 less and important entries 1 less
- The rank is `score * 10^7 + depth * 10^5 + (menu ? 0 : 5 * 10^4) + order`, where `order` is the position in the
  file, apps after the file's entries in alphabetical order. The first 60 results are shown. Each word of the query
  is highlighted where it first appears in the label.

### Apps

- The index lists `.app` bundles in the folders under "What exists today", one subfolder level deep in
  `/Applications`, minus `hidden_apps`. The label is the name Finder shows (`FileManager.displayName`) without
  `.app`. The detail is the folder (Applications, macOS, Utilities, Home).
- FSEvents on those folders triggers a rescan, 0.5 s after the last event.
- Icons come from `NSWorkspace.icon(forFile:)`, loaded when a row is first shown and cached.
- Enter opens the app (`NSWorkspace.openApplication`). Alt + Enter shows it in Finder.

### Actions

- `run` runs with `/bin/sh -c`, in the home folder, without waiting on the hotkey path. Its output goes to the log.
- An entry with `checked` is a toggle. `checked` is a command whose exit status 0 means on. The checks run when
  their menu or a result list containing them is shown, at most 2 s each, and the marks update when they finish.
  While the panel is visible, the checks of the toggles in the list run again every second, so a change made
  elsewhere (an skhd key, another app) shows within a second. Nothing runs while the panel is hidden.
  Enter runs `run`, keeps the panel open, then checks again.
- A command that exits with a non-zero status shows the panel again with the error bar: "<label> failed." followed
  by the last line of its stderr. Retry runs it again.
- `alt` is an object with a `label` and one action field (see provider items). Without it, an action's second
  action is "Copy command", which copies `run`.

### Providers

- A provider is an executable at `~/.config/launcher/providers/<name>`. It runs with no arguments, in the home
  folder, with the LaunchAgent's environment, when its menu opens. After 10 s it is killed and counts as failed.
- Output on stdout:

```json
{
  "items": [
    {
      "title": "Add launcher",
      "subtitle": "dotfiles #16",
      "icon": "app:Google Chrome",
      "tone": "app",
      "open": "https://github.com/example/dotfiles/pull/16",
      "label": "Open in Chrome",
      "alt": { "label": "Copy link", "copy": "https://github.com/example/dotfiles/pull/16" }
    }
  ],
  "cache": 60
}
```

- An item needs `title` and exactly one action field: `run` (a shell command), `open` (a URL or path, opened with
  `NSWorkspace`), `copy` (text put on the clipboard) or `paste` (text pasted into the front app). `label` names the
  primary action; it defaults to Run, Open, Copy or Paste. `subtitle`, `icon`, `tone` and `alt` are optional.
- `cache` is in seconds, 0 by default. Within that time, opening the menu shows the kept items without running the
  provider.
- While it runs, the menu shows one loading row. A non-zero exit, a timeout or output that doesn't parse turns the
  menu into the failed state: "<label> couldn't load", then "<name> exited with status <n>: <last stderr line>" (or
  the parse error), with the provider's path in the footer and Retry on Enter.
- Items are searched and ranked like entries one level below their menu.
- After a provider item's action, the panel hides.
- The first providers are written in POSIX sh with jq, or JavaScript for Automation where an app is scripted:
  - `windows`: all windows from yabai, except minimized ones. Title, then subtitle "<app>, desktop <n>", app icon.
    Enter focuses the window (`yabai -m window --focus <id>`), Alt copies the window id.
  - `herdr-agents`: one item per agent. The title is the terminal title, or the cwd when the title is empty. The
    subtitle is the agent and its status. Enter focuses the agent in herdr and brings herdr's window to the front;
    Alt copies the pane id.
  - `chrome-tabs`: the tabs of every Chrome window. Enter switches to the tab and brings its window to the front,
    Alt copies the URL.
  - `chrome-history`: the 500 most recently visited pages, read from a copy of the History database. Enter opens
    the URL in Chrome, Alt copies it. `cache` 60.
  - `chrome-bookmarks`: all bookmarks from the `Bookmarks` file, with no items when the file doesn't exist. Enter
    opens the URL, Alt copies it.
  - `vscode-projects`: the recent folders and workspaces from VS Code's `state.vscdb`, with no items when it
    doesn't exist. Enter runs `code <path>`, Alt shows the folder in Finder.
  - `github-reviews`, `github-prs`, `github-notifications`: open pull requests waiting for the user's review, the
    user's own open pull requests, and unread notifications, through `gh`. Enter opens the link, Alt copies it.
    `cache` 60.
- The menu file groups them: Windows, herdr agents and VS Code projects at the top level; Chrome with Tabs, History
  and Bookmarks; GitHub with Review requests, My pull requests and Notifications.

### Clipboard

- A timer checks `NSPasteboard.general.changeCount` every 0.25 s with a tolerance of 0.05 s. It stops while the
  screen is locked (`com.apple.screenIsLocked` and `com.apple.screenIsUnlocked`) and while the Mac sleeps, and it
  checks once more when the panel opens.
- On a change, a copy is kept unless its types include `org.nspasteboard.ConcealedType`,
  `org.nspasteboard.TransientType` or `org.nspasteboard.AutoGeneratedType`, or the front app is in
  `clipboard_ignored_apps`. Text, including links, keeps its string. An image keeps a PNG. The source is the front
  app at that moment. A copy equal to one already kept moves that one to the top.
- The launcher's own writes to the pasteboard are not recorded again.
- History lives in `~/Library/Application Support/Launcher/clipboard/` (folder mode 0700): an index file and one
  PNG per image. It keeps the newest 200 copies, with no time limit. It survives restarts.
- The Clipboard menu lists copies newest first, with the label as the first line, a symbol for text, link or image,
  and the detail "<app>, <time ago>". "Clear clipboard history" comes last.
- Enter pastes: the copy goes on the pasteboard, the panel hides, and cmd + V is posted to the front app. Without
  Accessibility permission, the copy stays on the pasteboard and the error bar shows "Copied. Pasting needs
  Accessibility permission." with "Open settings" on Enter, which opens System Settings at Privacy and Security,
  Accessibility. The first paste attempt asks for the permission. Alt + Enter only copies.

## Left to the implementer

- Code structure inside `LauncherCore` and `Launcher`, and how rows are drawn (`NSTableView` or own views).
- The format of the clipboard index file and the log lines.
- The SF Symbols chosen for menu entries in the example menu file.
- How each provider script gets its data, within the sources named above.
- The time-ago wording in the clipboard detail.

## Acceptance criteria

1. `menu.json` with comments loads, and every load error above (missing label, unknown parent, parent after
   child, duplicate id, entry that is neither menu nor action, malformed JSON) is reported with the file and reason.
   Test: new `MenuFileTests` in `swift test`.
2. The ranking matches the cases checked on the canvas: `batt` gives Battle.net first; `desk` gives Desk View,
   then the yabai desktop actions in file order; `fin` gives the apps Find My and Finder before the toggle "Hidden files in Finder";
   a description word finds "Replace desktop with a fresh one" (`notch`). Test: new `SearchTests`.
3. A new `.app` in a watched folder is found without restarting. Test: new `AppIndexTests` for the scan of a
   temporary folder (hidden apps, subfolder depth, labels), and the manual check in item 9 for the watch.
4. Provider output with each action kind parses, and every failure (non-zero exit with stderr, timeout after 10 s,
   bad JSON, an item with no or two action fields) gives the message above. Test: new `ProviderTests`, running
   small scripts written to a temporary folder.
5. Every provider in `configs/launcher/providers/`, run by hand on this Mac, prints output that the parser
   accepts. Test: `ProviderTests` parses a recorded output of each provider, and the manual run in item 9.
6. The clipboard store keeps the newest 200 copies, moves a repeated copy to the top, skips the three ignored
   types and copies from ignored apps, and reads back what it wrote. Test: new `ClipboardStoreTests` on a temporary folder.
7. `tokens.json` loads, and a missing or malformed token is an error naming it. Test: new `TokensTests` in the
   `Design` package.
8. With the panel hidden, the app stays under 40 MB of physical footprint (`footprint` or `vmmap -summary`) after
   opening the Apps menu once, and wakes the processor from idle at most 2 times a second averaged over 15 s
   (`top -c d`). Test: measured by hand and written in the README.
9. By hand on this Mac:
   - cmd + space shows and hides the panel.
   - The example in this spec works.
   - A toggle keeps the panel open, and Esc closes it.
   - Alt shows the second action on the selected row.
   - A failing action shows the error bar.
   - Each provider menu loads.
   - A newly installed app shows up.
   - Dark and light follow the system.
   Test: the checklist in `configs/launcher/README.md`.

## Out of scope

- Emoji search ("emoji later"), file search, calculator.
- Search providers that get the query and run on each pause in typing, live refresh of provider items, and timers.
- Slack, OrbStack, Docker, Homebrew services and the other ideas from 2026-12-10.
- Moving the Hyper + Space overlay onto `tokens.json`. It follows as its own change.
- The cmd + backtick binding ("let's shelf it for now").
- Settings UI. Everything is in files.
