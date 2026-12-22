# herdr

herdr runs coding agents in panes like tmux does, and lists every agent with its state (working, waiting for
you, done) in its sidebar.

It gets its own Alacritty window titled "herdr", with no tmux underneath. Hyper + H opens that window or
switches to it, and so does `herdr` typed in a tmux pane; `herdr` with arguments runs herdr itself.
`open-window.sh` does both. Closing the window, or detaching with ⌃Z Q, leaves herdr and its agents running
in the background; `herdr server stop` ends them.

The keys follow tmux's here, with ⌃Z as the prefix:

- ⌥U ⌥H ⌥J ⌥K move between panes, and on to the next window at the edge, as in tmux. At the top or bottom
  edge ⌥U and ⌥J first go to the previous or next workspace in the sidebar, to the pane last used there
- ⌃Z V splits to the right, ⌃Z H splits downwards, ⌃Z X closes the pane
- ⌃Z R enters resize mode: H and L change the width, J and K the height (herdr fixes these keys), Esc ends
  it; ⌃Z ⇧U ⇧H ⇧J ⇧K resize one step, as in tmux
- ⌃Z C opens a tab; ⌃N and ⌃P switch tabs
- ⌃Z F (or W) opens navigate mode: there, plain U H J K move focus, ↑ ↓ pick a workspace, Enter opens it
  and Esc leaves (the "navigation" section of ⌃Z ?). ⌃Z G jumps to any agent or terminal
- ⌃Z T (or B) shows or hides the sidebar, ⌃Z Z zooms the pane, ⌃Z [ starts copy mode (V selects, Y copies)
- ⌃Z ? lists every key, and so does Hyper + Space while the herdr window is in front
- ⌃Z D opens gitui over the panes in the focused pane's folder; quitting it brings the layout back

Popups get the `PATH` the herdr server started with, and a window opened by Hyper + H starts with the system's
bare one. So `open-window.sh` starts herdr with Homebrew's folders added to that. It doesn't pass the shell's full
`PATH`: the shells in the panes would then put the system's folders before mise's and `~/.local/bin`. A change
here applies once the herdr server starts again.

Each Claude agent in the sidebar shows its task (the terminal title Claude Code sets), then a bar of its context
against the point where it compacts, the size, and the model and effort. The size goes from green to yellow at
62.5% of that point and to red at it, in the status line's colours (which reports these values), with one colour
per eighth. The `~` folder is left out.

An agent can open a pane next to its own for a handover to a fresh session, a big separate piece of work, or
another harness such as Codex from Claude Code. You can watch it and type into it: the `running-agents-in-panes`
skill in `configs/agents/skills`.

The settings screen (⌃Z S) writes to `config.toml`, which is linked from here. Claude Code and Codex report each
agent's state to herdr through a session-start hook. The hook entries are in `configs/agents` with `~` paths;
`./install` puts herdr's two scripts in place once (`herdr integration install`) and then restores those files,
because herdr adds its own entries with full paths.
