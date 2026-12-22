# Hammerspoon

## App launchers

Hyper and a letter opens an app, or hides it when it's already in front. Hyper is ⌃⌥⇧⌘, which is a single key on the Moonlander. The letters are in `init.lua`.

## Keyboard shortcut overlay

Hyper + Space, or the ⌘ icon in the menu bar, shows the keyboard shortcuts of the app in front: its menu shortcuts, the skhd and yabai bindings, tmux and Alacritty in the terminal (herdr instead of tmux in the herdr window), VS Code's keybindings, the launchers above and the common macOS shortcuts. Typing filters them: words search the descriptions, and modifier names with a key (`cmd w`, `shift cmd p`, or `⌘w`) find that exact shortcut. Tab switches between the list and the keyboard, and Escape closes it. ↑ and ↓ scroll, Page Up and Page Down go a screen at a time, and ⌘↑ and ⌘↓ (or Home and End) go to the top and bottom. tmux's built-in bindings stay folded into one row until it's clicked or a search finds them.

The keyboard view shows what each key does with the modifiers held down, or with the combination picked above the keyboard, and lights the modifier keys to press. Pointing at a key lists everything on it, and typing lights the keys that match. In a terminal, ⌃Z (tmux's prefix) shows what each key does after it, and ⌃Z again goes back. It draws the Moonlander while it's plugged in, with its layers, from the layout `moonlander` saves to `~/.local/share/moonlander` after flashing; otherwise it draws the built-in keyboard, labelled with what the keyboard layout types. Free keys marks the keys a combination doesn't use yet. On the keys, ! is a shortcut skhd or Hammerspoon takes from the app, × is two global shortcuts on one key, and • is an Option accent key (⌥E for é, ⌥U for ü) that a shortcut has taken.

The shortcuts are read from wherever they're defined, so the overlay doesn't need updating when a binding changes:

- Menu shortcuts come from the app through the Accessibility API, which is why Hammerspoon needs Accessibility access. Hammerspoon's own menu reader takes seconds for a browser's history and bookmarks menus, so `menu-shortcuts.swift` reads only what a shortcut needs. Hammerspoon compiles it into `~/.hammerspoon/build` the first time it loads, and again whenever the source changes.
- skhd and tmux bindings are labelled by the comment above them in `.skhdrc` and `.tmux.conf`. In `.skhdrc`, the part before the colon is the group, so "Windows: Move left" shows "Move left" under Windows.
- System shortcuts changed in System Settings > Keyboard > Keyboard Shortcuts are read from its preferences.

Shortcuts that aren't in any menu, such as a web app's own or VS Code commands that are only in the command palette, can't be found this way.

## Agent usage in the menu bar

`usage.lua` puts one item in the menu bar with every account of Claude Code (`~/.claude` and every `~/.claude-*`), Codex (`~/.codex` and every `~/.codex-*`) and Amp: each tool's logo with a bar underneath that shows whichever of its limits is closest to full, model limits such as Claude's Fable week included. A tool turns amber when a limit reaches 75% and red at 90%. A clock means its numbers are old and a slash means its sign-in has to be renewed; the menu says why and since when. A € (or the account's currency) next to the Claude logo means the extra usage amount went up in the last 15 minutes, so a limit is used up and Claude is now paid from extra usage; the menu says since when and how much.

A tool that isn't signed in on this Mac stays out of the menu bar: the menu names it in its last line, and it is asked again every 30 minutes (or on Refresh now) until it is signed in. With nothing signed in, the item isn't shown at all.

Clicking shows every limit with its reset time, extra usage, credits and the banked resets of Claude and Codex; a row opens the tool's usage page. The tick on a bar marks how much of that window has passed: a bar past its tick runs out before the reset if use goes on at the same rate. Refresh now asks all three again.

Where the numbers come from:

- Claude: the status line (`configs/agents/claude/statusline.sh`) saves the limits Claude Code hands it, dated by the session's last reply, so they change live during a session. An idle session keeps redrawing the limits from its last reply, so whichever is newer counts, those or Anthropic's answer. Between sessions Hammerspoon runs `statusline.sh --refresh-usage` every 3 minutes, which asks Anthropic with Claude Code's own sign-in. That sign-in lasts a few hours and only Claude Code renews it, so after a break the item shows a slash until Claude Code runs again.
- Codex: `codex app-server` answers `account/rateLimits/read` every 2 minutes. Codex renews its own sign-in.
- Amp: `amp usage` every 5 minutes. It prints text, not JSON, so a change in its wording shows "Can't read amp usage output." instead of numbers.

Errors go to the Hammerspoon console, prefixed with `usage:`. The logos in `usage-icons/` are the tools' own marks, copied from [OpenUsage](https://github.com/robinebers/openusage). The logos are trademarks of Anthropic, OpenAI and Amp, used only to label each tool; the MIT licence doesn't cover them.
