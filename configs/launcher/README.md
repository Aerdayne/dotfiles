# Launcher

A launcher on cmd + space: an AppKit app that finds apps, runs the actions of a menu file, keeps a clipboard history and
fills menus from small provider scripts. `specs/first-version.md` is the spec and has every decision, and
`specs/first-integrations.md` adds processes, system info, Obsidian notes, CleanShot, JSON formatting, Remove
paywall, the OrbStack toggle and the colour picker, `specs/file-search.md` adds file search with query menus
and menus opened from items, `specs/settings-search.md` adds System Settings panes and their options to the
search, and `specs/system-info.md` makes System info live and adds item details; this file says where things are
and how to use them.

## Files

- `Sources/LauncherCore/` holds the logic that needs no AppKit (menu file, search, app index, providers, shell
  commands, clipboard store), with tests in `Tests/LauncherCoreTests/`. `Sources/Launcher/` is the app: panel,
  hotkey, watchers.
- `menu.json` is linked to `~/.config/launcher/menu.json`, and `providers/` to `~/.config/launcher/providers/`.
  Colours, sizes and fonts come from `configs/design/tokens.json`, linked to `~/.config/design/tokens.json`.
- `~/Applications/Launcher.app` is built by `install.sh`; the LaunchAgent is
  `~/Library/LaunchAgents/local.dotfiles.launcher.plist`, and the output goes to `~/Library/Logs/launcher.log`.
- The clipboard history is in `~/Library/Application Support/Launcher/clipboard/`. Delete the folder, or use
  "Clear clipboard history" in the Clipboard menu, to empty it.

## Install

```bash
./configs/launcher/install.sh
```

It builds a release, assembles and signs `~/Applications/Launcher.app` with `yabai-cert`, writes the LaunchAgent and
restarts it. It stops when the certificate is missing: `configs/yabai/install.sh` creates it. `./install` runs it
from `workflows/startup.conf.yml`.

cmd + space belongs to Spotlight until `configs/macos/set-defaults.sh` has switched its hotkey off. If the launcher
can't take the key, it exits with the OSStatus in the log. The first paste from the clipboard history asks for
Accessibility permission; until it is given, the copy is only put on the pasteboard.

## Test

```bash
./configs/launcher/test.sh
```

It runs the tests of `configs/design` and `configs/launcher`. `swift test` finds Swift Testing's macros through
the plugin path the script passes, because only the Command Line Tools are installed.

## Edit the menu

"Edit launcher menu" in the Dotfiles menu opens `menu.json`. The file allows comments and trailing commas, and is
reloaded when it is saved. On an error, the previous menu stays and the panel shows the file, line and reason in its
error bar until the file loads again. An entry needs a dotted `id` whose parent comes earlier, a `label`, and either
`run` or `"builtin": "color-picker"` (an action), or children, a `provider` or the `apps`, `clipboard` or
`system-info` `builtin` (a menu). An unknown SF Symbol in `icon` is an error.
The fields are in the spec's "Menu file" section.

## Providers

A provider is an executable in `providers/` that prints `{"items": [...], "cache": 60}` on stdout when its menu
opens. It gets no arguments, the typed text in a menu with `"query": true`, or the `arguments` of the item that
opened its menu. Each item has a `title` and exactly one of `run`, `open`, `copy`, `paste` or `provider`, and may
have `subtitle`, `icon`, `tone`, `label`, `alt`, `detail` and, with `provider`, `arguments`. `detail` is a list
of blocks shown right of the list while the item is selected: `{"heading": "Disk"}`, `{"label": "Used", "text":
"428 GB"}`, `{"meter": "Used", "text": "43%", "value": 0.43}` or `{"separator": true}`. It is stopped after 10 s. The
format and the failure messages are in the spec's "Providers" section and in `specs/file-search.md`. To try one by
hand: `./configs/launcher/providers/windows | jq .`

## Manual checklist

Run after an install, on this Mac:

- [ ] cmd + space shows the panel, and cmd + space again hides it.
- [ ] The spec's example works: in Slack, type `bal`, press Enter and the windows are balanced; open Clipboard, pick
      a copy from Alacritty and press Enter to paste it into Slack; open "herdr agents" and press Enter on one.
- [ ] A toggle ("Keep awake") keeps the panel open and updates its mark, and Esc closes the panel.
- [ ] Holding Alt shows the second action as a pill on the selected row, and Alt + Enter runs it.
- [ ] A failing action ("Move window to a new desktop" on a space that can't be created, or any command that exits
      with an error) shows the error bar, and Retry runs it again.
- [ ] Each provider menu loads: Windows, herdr agents, Chrome Tabs, History and Bookmarks, VS Code projects,
      GitHub Review requests, My pull requests and Notifications, Processes By CPU and By memory, and Obsidian
      notes. A broken one shows "couldn't load" and Retry.
- [ ] System info shows CPU, Memory, Storage, Battery and Uptime, updating every second without flicker, and the
      selected row's detail on the right; Storage reads "<used>/<total> GB - <available> GB available".
- [ ] In Processes, Kill ends a process of your own (start `sleep 600` in a terminal and kill it).
- [ ] CleanShot, Capture area starts a capture.
- [ ] With `{"a":1}` copied, Format JSON copies it formatted and shows it in VS Code; with text that isn't JSON
      it shows jq's error and the clipboard keeps the text.
- [ ] Chrome, Remove paywall from the current tab opens the tab on archive.is, and Alt + Enter asks archive.today to
      save it now.
- [ ] Toggles, OrbStack running shows whether OrbStack runs, and Enter starts or stops it.
- [ ] Pick a color shows the magnifier; clicking copies the colour as `#rrggbb`, and Esc copies nothing.
- [ ] In Files, typing shows matching files and folders, and the results follow the last text when typing fast.
      Typing `~/dotfiles` shows the dotfiles folder first.
      Enter on a file opens it, Enter on a folder lists its contents, Esc goes back one level with the earlier text,
      and Alt shows the file in Finder.
- [ ] Typing `sound` shows the Sound settings pane with seven options and the System Settings sidebar's icon. Enter
      lists them, Enter on Sound volume opens System Settings at Sound, and Esc in the list goes back to `sound`.
      Typing `night shift` and Enter opens the Night Shift dialog, and `wifi` finds the Wi-Fi pane.
      The log shows "Loaded System Settings: <n> panes, <m> options" at start.
- [ ] An app copied into `/Applications` shows up in a search within a second, without restarting.
- [ ] Dark and light follow the system appearance while the panel is open.
- [ ] The list's scrollbar has the colours of the one in the hotkeys overlay (Hyper + Space), also under the pointer,
      and space to the panel's border and to the selected row.
- [ ] Saving `menu.json` with an error shows the error bar; fixing it clears the bar.

## Measurements

Acceptance criterion 8 of the spec, with the panel hidden.

- Physical footprint after opening the Apps menu once (`footprint`, limit 40 MB): not measured yet. Before the
  panel was ever opened: 29 MB (2026-12-11).
- Wake-ups from idle averaged over 15 s (`top -c d`, limit 2 a second): 0 in 15 s, 0.2 % CPU (2026-12-11).
