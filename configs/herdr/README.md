# herdr

herdr runs coding agents in panes like tmux does, and lists every agent with its state (working, waiting for
you, done) in its sidebar.

It gets its own Alacritty window titled "herdr", with no tmux underneath. Hyper + H opens that window or
switches to it, and so does `herdr` typed in a tmux pane; `herdr` with arguments runs herdr itself.
`open-window.sh` does both. Closing the window, or detaching with ⌃Z Q, leaves herdr and its agents running
in the background; `herdr server stop` ends them.

The keys follow tmux's here, with ⌃Z as the prefix:

- ⌥U ⌥H ⌥J ⌥K move between panes, and on to the next window at the edge, as in tmux
- ⌃Z V splits to the right, ⌃Z H splits downwards, ⌃Z X closes the pane
- ⌃Z R enters resize mode: H and L change the width, J and K the height (herdr fixes these keys), Esc ends
  it; ⌃Z ⇧U ⇧H ⇧J ⇧K resize one step, as in tmux
- ⌃Z C opens a tab; ⌃N and ⌃P switch tabs
- ⌃Z F (or W) opens navigate mode: there, plain U H J K move focus, ↑ ↓ pick a workspace, Enter opens it
  and Esc leaves (the "navigation" section of ⌃Z ?). ⌃Z G jumps to any agent or terminal
- ⌃Z T (or B) shows or hides the sidebar, ⌃Z Z zooms the pane, ⌃Z [ starts copy mode (V selects, Y copies)
- ⌃Z ? lists every key, and so does Hyper + Space while the herdr window is in front
- ⌃Z D opens gitui in the focused pane's folder, ⌃Z Enter a scratch fish shell, ⌃Z U the Claude 5-hour and
  weekly usage (`usage.sh`, from the status line's cache); each closes when you leave it

Each Claude agent in the sidebar shows its task (the terminal title Claude Code sets), its model and effort in the
model's colour, and its context size: yellow from 250k tokens, red from 400k. The Claude status line reports these.

The settings screen (⌃Z S) writes to `config.toml`, which is linked from here. Claude Code and Codex report each
agent's state to herdr through a session-start hook. The hook entries are in `configs/agents` with `~` paths;
`./install` puts herdr's two scripts in place once (`herdr integration install`) and then restores those files,
because herdr adds its own entries with full paths.
