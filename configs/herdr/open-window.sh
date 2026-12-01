#!/bin/sh
PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

herdr=$(command -v herdr) || {
  echo "herdr isn't installed: brew install herdr" >&2
  exit 1
}

window=$(yabai -m query --windows 2>/dev/null \
  | jq -r '[.[] | select(.app == "Alacritty" and .title == "herdr")][0].id // empty')
if [ -n "$window" ]; then
  exec yabai -m window --focus "$window"
fi

set -- -T herdr -o window.dynamic_title=false -e env -u TMUX -u TMUX_PANE "PATH=$PATH" "$herdr"
alacritty msg create-window "$@" 2>/dev/null || open -na Alacritty --args "$@"
