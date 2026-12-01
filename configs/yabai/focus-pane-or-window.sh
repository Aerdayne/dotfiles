#!/usr/bin/env bash

# Focuses the next tmux pane in a direction, or the next window once the pane is at that edge.
# A tmux command without a target acts on whichever terminal last had input, not the focused one,
# so the session comes from the focused window's title, which tmux sets to "SESSION:WINDOW:…".
#
# Usage: focus-pane-or-window.sh west|south|north|east

case "$1" in
    west) flag=-L edge=left direction=left ;;
    south) flag=-D edge=bottom direction=down ;;
    north) flag=-U edge=top direction=up ;;
    east) flag=-R edge=right direction=right ;;
    *)
        echo "usage: $0 west|south|north|east" >&2
        exit 1
        ;;
esac

title="$(yabai -m query --windows --window | jq -r '.title')"
if [ "$title" = herdr ]; then
    if [ "$(herdr pane edges --current 2>/dev/null | jq -r ".result.edges.$direction")" = false ]; then
        herdr pane focus --current --direction "$direction" >/dev/null
    else
        yabai -m window --focus "$1"
    fi
    exit
fi

session="${title%%:*}"
if tmux has-session -t "=$session" 2>/dev/null &&
    [ "$(tmux display-message -p -t "=$session:" "#{pane_at_$edge}")" = 0 ]; then
    tmux select-pane -t "=$session:" "$flag"
else
    yabai -m window --focus "$1"
fi
