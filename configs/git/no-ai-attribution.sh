#!/bin/sh
tools='claude|codex|copilot|cursor|gemini|chatgpt|openai|anthropic|devin|aider'
found=$(grep -n -i -E \
  -e "^co-authored-by:.*($tools)" \
  -e "generated (with|by|using) .*($tools)" \
  "$1" | grep -v -E '^[0-9]+:#')
[ -z "$found" ] && exit 0
printf 'Commit refused: these lines credit an AI tool, which this machine does not allow:\n%s\nRemove them and commit again.\n' "$found" >&2
exit 1
