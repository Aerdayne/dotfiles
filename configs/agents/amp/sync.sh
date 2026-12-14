#!/bin/sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
agents=$(dirname "$here")
dotfiles=$(cd "$agents/../.." && pwd)
clone=${AMP_USER_SKILLS_CLONE:-$HOME/.cache/amp/repositories/ampcode.com-user-skills}
amp_git() { git -c credential.helper= -c 'credential.helper=!amp git-credential-helper' -C "$clone" "$@"; }

dry_run=false
case ${1:-} in
  --dry-run) dry_run=true ;;
  "") ;;
  *) echo "Usage: $0 [--dry-run]" >&2; exit 2 ;;
esac

size=$(wc -m < "$agents/AGENTS.md" | tr -d ' ')
if [ "$size" -gt 8000 ]; then
  echo "AGENTS.md has $size characters; Amp's Global AGENTS.md takes at most 8000. Shorten it first." >&2
  exit 1
fi
echo "AGENTS.md: $size of 8000 characters"

if [ ! -d "$clone/.git" ]; then
  echo "No clone of your Amp user skills at $clone. Run: amp clone user-skills $clone" >&2
  exit 1
fi
if [ -n "$(git -C "$clone" status --porcelain)" ]; then
  echo "$clone has uncommitted changes. Commit or discard them first." >&2
  exit 1
fi
amp_git fetch -q origin
git -C "$clone" merge -q --ff-only origin/main

if [ -n "$(git -C "$dotfiles" status --porcelain -- configs/agents/skills)" ]; then
  echo "Note: configs/agents/skills has uncommitted changes, and they are synced as they are."
fi

for skill in "$agents"/skills/*/; do
  name=$(basename "$skill")
  if $dry_run; then
    diff -rq -x .DS_Store "$skill" "$clone/$name" || true
  else
    rsync -rlpc --delete --exclude .DS_Store "$skill" "$clone/$name/"
  fi
done
for dir in "$clone"/*/; do
  name=$(basename "$dir")
  [ -d "$agents/skills/$name" ] || echo "Kept $name: only in the Amp user skills repository"
done

if $dry_run; then
  echo "Dry run: nothing copied, committed or pushed."
elif [ -z "$(git -C "$clone" status --porcelain)" ]; then
  echo "Skills: already in sync"
else
  git -C "$clone" status --short
  git -C "$clone" add -A
  git -C "$clone" \
    -c user.name="$(git -C "$dotfiles" config user.name)" \
    -c user.email="$(git -C "$dotfiles" config user.email)" \
    commit -q -m "Sync skills from dotfiles $(git -C "$dotfiles" rev-parse --short HEAD)"
  amp_git push -q origin HEAD:main
  echo "Skills: pushed $(git -C "$clone" rev-parse --short HEAD) to your Amp user skills. New threads load them; running threads after Reload Configuration."
fi

cat <<EOF

No CLI sets these, so paste each file into its setting, or ask an Amp thread to apply them:
  $agents/AGENTS.md
    Global AGENTS.md: https://ampcode.com/settings/instructions#global-agents-md
  $here/puck-instructions.md
    Puck instructions: https://ampcode.com/settings/puck#puck-instructions
  $here/prompts/review.md
    Settings, Prompts, the built-in "review" prompt
EOF
