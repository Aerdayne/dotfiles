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

link "$here/AGENTS.md" "$HOME/.claude/CLAUDE.md"
link "$here/AGENTS.md" "$HOME/.codex/AGENTS.md"
link "$here/claude/settings.json" "$HOME/.claude/settings.json"
link "$here/claude/statusline.sh" "$HOME/.claude/statusline.sh"
link "$here/claude/hooks/ask-first.sh" "$HOME/.claude/hooks/ask-first.sh"
link "$here/codex/ask-first.rules" "$HOME/.codex/rules/ask-first.rules"
link "$here/codex/hooks.json" "$HOME/.codex/hooks.json"
link "$here/bin/stack-cleanup" "$HOME/.local/bin/stack-cleanup"

for skill in "$here"/skills/*/; do
  [ -d "$skill" ] || continue
  name=$(basename "$skill")
  link "$here/skills/$name" "$HOME/.claude/skills/$name"
  link "$here/skills/$name" "$HOME/.agents/skills/$name"
done

for agent in "$here"/claude/agents/*.md; do
  [ -f "$agent" ] || continue
  link "$agent" "$HOME/.claude/agents/$(basename "$agent")"
done

for dir in "$HOME/.claude/skills" "$HOME/.agents/skills" "$HOME/.claude/agents"; do
  for entry in "$dir"/*; do
    if [ -L "$entry" ] && [ ! -e "$entry" ]; then
      case $(readlink "$entry") in
        "$here"/*) rm "$entry" && echo "Removed broken link $entry" ;;
      esac
    fi
  done
done

if command -v python3 >/dev/null 2>&1; then
  python3 "$here/codex/apply-config.py"
else
  echo "python3 is missing, so the Codex base settings weren't applied (see codex/apply-config.py)"
fi

command -v jq >/dev/null 2>&1 || echo "jq is missing: the Claude Code status line shows nothing useful and the ask-first hook asks nothing until it's installed"

if git -C "$here" rev-parse --git-dir >/dev/null 2>&1; then
  if [ "$(git -C "$here" config core.hooksPath || true)" != .githooks ]; then
    git -C "$here" config core.hooksPath .githooks
    echo "Commits to this repository now run .githooks/pre-commit (secret scan)"
  fi
else
  echo "$here isn't in a git checkout, so no commit hooks were set up"
fi
