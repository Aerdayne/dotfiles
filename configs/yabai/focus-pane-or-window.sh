#!/usr/bin/env bash

# Focuses the next tmux or herdr pane in a direction, or the next window once the pane is at that edge.
# At herdr's top or bottom edge it first goes to the previous or next workspace in herdr's sidebar.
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
        exit
    fi
    case "$direction" in
        up) step=-1 ;;
        down) step=1 ;;
        *) step=0 ;;
    esac
    workspace=""
    if [ "$step" != 0 ]; then
        workspace="$(herdr workspace list 2>/dev/null | jq -r --argjson step "$step" '
            .result.workspaces
            | sort_by(.number)
            | (to_entries | map(select(.value.focused)) | first | .key) as $i
            | if $i == null or $i + $step < 0 or $i + $step >= length then empty else .[$i + $step].workspace_id end')"
    fi
    if [ -n "$workspace" ]; then
        herdr workspace focus "$workspace" >/dev/null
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
