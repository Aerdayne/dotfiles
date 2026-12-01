#!/bin/bash
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH
cache=${XDG_CACHE_HOME:-$HOME/.cache}

account_of() {
  local suffix=${1#"$cache"/claude-statusline} home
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

newest=""
count=0
for file in "$cache"/claude-statusline/usage.json "$cache"/claude-statusline-*/usage.json; do
  [ -f "$file" ] || continue
  count=$((count + 1))
  if [ -z "$newest" ] || [ "$file" -nt "$newest" ]; then newest=$file; fi
done
[ -n "$newest" ] || exit 0

account=""
if [ "$count" -gt 1 ]; then account=$(account_of "${newest%/usage.json}"); fi

jq -r --arg account "$account" --argjson modified "$(stat -f %m "$newest")" '
  def span: floor as $s
    | if $s < 3600 then "\(($s / 60) | floor)m"
      elif $s < 86400 then "\(($s / 3600) | floor)h\((($s % 3600) / 60) | floor)m"
      else "\(($s / 86400) | floor)d\((($s % 86400) / 3600) | floor)h" end;
  def item($name): if . == null or .utilization == null then empty
    else (if .resets_at then .resets_at | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601 - now
          else null end) as $left
      | if $left != null and $left <= 0 then "\($name) reset"
        else "\($name) \(.utilization | round)%" + (if $left then " " + ($left | span) else "" end) end
    end;
  [
    (if $account != "" then $account else empty end),
    (.five_hour | item("5h")),
    (.seven_day | item("week")),
    (if now - $modified > 3600 then "as of " + ($modified | strflocaltime("%H:%M")) else empty end)
  ] | join(" · ")
' "$newest"
