#!/bin/sh
input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0

ask() {
  jq -n --arg reason "$1" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask", permissionDecisionReason: $reason}}'
  exit 0
}

env_file='(^|[[:space:]/=<>"'"'"'])\.env(\.[A-Za-z0-9_.-]+)?($|[[:space:]"'"'"';|&)<>])'
example_file='\.env\.(example|sample|template|dist)'
end='([[:space:]"'"'"')]|$)'
git_word='(^|[[:space:]("'"'"'])([^[:space:]"'"'"']*/)?git[[:space:]]'
force="[[:space:]](-[a-zA-Z]*f[a-zA-Z]*|--force|--force-with-lease(=[^[:space:]]*)?|--force-if-includes|--mirror)$end|[[:space:]]\\+[^[:space:]]+"

case $(printf '%s' "$input" | jq -r '.tool_name // empty') in
  Read)
    path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')
    name=$(basename "$path")
    if printf '%s' "$name" | grep -Eq '^\.env(\..+)?$' && ! printf '%s' "$name" | grep -Eq "^$example_file\$"; then
      ask "reads $name, which puts its secrets into the conversation"
    fi
    ;;
  Bash)
    command=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
    printf '%s\n' "$command" | tr ';|&' '\n\n\n' | while IFS= read -r part; do
      printf '%s' "$part" | grep -Eq "$git_word" || continue
      if printf '%s' "$part" | grep -Eq "[[:space:]]push$end" && printf '%s' "$part" | grep -Eq "$force"; then
        echo "force push: rewrites history on the remote"
      fi
      if printf '%s' "$part" | grep -Eq "[[:space:]]--no-verify$end" \
        || { printf '%s' "$part" | grep -Eq "[[:space:]]commit$end" \
          && printf '%s' "$part" | grep -Eq "[[:space:]]-[a-zA-Z]*n[a-zA-Z]*$end"; }; then
        echo "--no-verify: skips the repository's git hooks (formatting, lint, secret scans)"
      fi
    done > "${TMPDIR:-/tmp}/ask-first.$$"
    reason=$(sort -u "${TMPDIR:-/tmp}/ask-first.$$" | paste -sd ';' - | sed 's/;/; /g')
    rm -f "${TMPDIR:-/tmp}/ask-first.$$"
    if [ -z "$reason" ] && printf '%s' "$command" | sed -E "s/$example_file//g" | grep -Eq "$env_file"; then
      reason="the command uses a .env file, which can put its secrets into the conversation"
    fi
    [ -n "$reason" ] && ask "$reason"
    ;;
esac
exit 0
