#!/bin/sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)

link() {
  source=$1 target=$2
  mkdir -p "$(dirname "$target")"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    backup=$target.before-dotfiles
    [ -e "$backup" ] && backup=$backup.$(date +%Y%m%d-%H%M%S)
    mv "$target" "$backup"
    echo "Moved $target to $backup"
  fi
  if [ "$(readlink "$target" 2>/dev/null)" != "$source" ]; then
    ln -sfn "$source" "$target"
    echo "Linked $target"
  fi
}

remove_broken_links() {
  for entry in "$1"/*; do
    if [ -L "$entry" ] && [ ! -e "$entry" ]; then
      case $(readlink "$entry") in
        "$here"/*) rm "$entry" && echo "Removed broken link $entry" ;;
      esac
    fi
  done
}

homes() {
  echo "$HOME/$1"
  for home in "$HOME/$1"-*/; do
    if [ -d "$home" ]; then echo "${home%/}"; fi
  done
}

link "$here/claude/statusline.sh" "$HOME/.claude/statusline.sh"
link "$here/claude/hooks/ask-first.sh" "$HOME/.claude/hooks/ask-first.sh"
link "$here/claude/hooks/compact-instructions.md" "$HOME/.claude/hooks/compact-instructions.md"
link "$here/bin/stack-cleanup" "$HOME/.local/bin/stack-cleanup"

for claude in $(homes .claude); do
  link "$here/AGENTS.md" "$claude/CLAUDE.md"
  link "$here/claude/settings.json" "$claude/settings.json"
  link "$here/claude/output-styles/plain-replies.md" "$claude/output-styles/plain-replies.md"
  for skill in "$here"/skills/*/; do
    if [ -d "$skill" ]; then link "${skill%/}" "$claude/skills/$(basename "$skill")"; fi
  done
  for agent in "$here"/claude/agents/*.md; do
    if [ -f "$agent" ]; then link "$agent" "$claude/agents/$(basename "$agent")"; fi
  done
  remove_broken_links "$claude/skills"
  remove_broken_links "$claude/agents"
done

for skill in "$here"/skills/*/; do
  if [ -d "$skill" ]; then link "${skill%/}" "$HOME/.agents/skills/$(basename "$skill")"; fi
done
remove_broken_links "$HOME/.agents/skills"

for codex in $(homes .codex); do
  link "$here/AGENTS.md" "$codex/AGENTS.md"
  link "$here/codex/ask-first.rules" "$codex/rules/ask-first.rules"
  link "$here/codex/hooks.json" "$codex/hooks.json"
  if command -v python3 >/dev/null 2>&1; then
    python3 "$here/codex/apply-config.py" --target "$codex/config.toml"
  else
    echo "python3 is missing, so the Codex base settings weren't applied to $codex (see codex/apply-config.py)"
  fi
done

command -v jq >/dev/null 2>&1 || echo "jq is missing: the Claude Code status line shows nothing useful and the ask-first hook asks nothing until it's installed"

if git -C "$here" rev-parse --git-dir >/dev/null 2>&1; then
  if [ "$(git -C "$here" config core.hooksPath || true)" != .githooks ]; then
    git -C "$here" config core.hooksPath .githooks
    echo "Commits to this repository now run .githooks/pre-commit (secret scan)"
  fi
else
  echo "$here isn't in a git checkout, so no commit hooks were set up"
fi
