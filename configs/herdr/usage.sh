#!/bin/bash
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH
cache=${XDG_CACHE_HOME:-$HOME/.cache}

account_of() {
  local suffix=${1#"$cache"/claude-statusline}
  if [ -z "$suffix" ]; then
    echo personal
    return
  fi
  for home in "$HOME"/.claude-*/; do
    home=${home%/}
    if [ "-$(printf '%s' "$home" | shasum -a 256 | cut -c1-8)" = "$suffix" ]; then
      echo "${home##*/.claude-}"
      return
    fi
  done
  echo "${suffix#-}"
}

shown=0
for file in "$cache"/claude-statusline/usage.json "$cache"/claude-statusline-*/usage.json; do
  [ -f "$file" ] || continue
  [ "$shown" -eq 0 ] || echo
  shown=1
  jq -r --arg account "$(account_of "${file%/usage.json}")" --argjson modified "$(stat -f %m "$file")" '
    def plain: "\u001b[0m";
    def dim(s): "\u001b[2m" + s + plain;
    def colour($p): if $p >= 90 then "\u001b[38;2;225;150;150m" elif $p >= 60 then "\u001b[38;2;215;195;125m"
      else "\u001b[38;2;150;210;150m" end;
    def bar($p): (([$p, 0] | max | [., 100] | min) / 5 | round) as $n
      | ([range(0; $n)] | map("█") | join("")) + dim([range($n; 20)] | map("░") | join(""));
    def span: floor as $s
      | if $s <= 0 then "now"
        elif $s < 3600 then "\(($s / 60) | floor)m"
        elif $s < 86400 then "\(($s / 3600) | floor)h\((($s % 3600) / 60) | floor)m"
        else "\(($s / 86400) | floor)d\((($s % 86400) / 3600) | floor)h" end;
    def pad($n): . + ([range(length; $n)] | map(" ") | join(""));
    def line($name): if . == null or .utilization == null then empty
      else (.utilization | round) as $p
        | "  " + ($name | pad(12)) + colour($p) + bar($p) + colour($p) + " \($p)%" + plain
          + (if .resets_at then dim("  resets in "
              + (.resets_at | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601 - now | span))
            else "" end)
      end;
    "Claude usage, \($account) " + dim("(as of \($modified | strflocaltime("%H:%M")))"),
    (.five_hour | line("5 hours")),
    (.seven_day | line("week")),
    (.seven_day_opus | line("week Opus")),
    (.seven_day_sonnet | line("week Sonnet"))
  ' "$file"
done

if [ "$shown" -eq 0 ]; then
  echo "No Claude usage yet: it appears once a Claude Code status line has run."
fi
printf '\n\033[2many key closes\033[0m'
read -rsn1
