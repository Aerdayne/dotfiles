#!/bin/sh
suffix=""
account=""
if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
  suffix=-$(printf '%s' "$CLAUDE_CONFIG_DIR" | { shasum -a 256 2>/dev/null || sha256sum; } | cut -c1-8)
  account=$(basename "$CLAUDE_CONFIG_DIR")
  account=${account#.claude-}
fi
cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/claude-statusline$suffix
usage_file=$cache_dir/usage.json
refresh_seconds=180

age() {
  if [ -e "$1" ]; then
    echo $(( $(date +%s) - $(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1") ))
  else
    echo 999999
  fi
}

refresh_usage() {
  mkdir -p "$cache_dir" && chmod 700 "$cache_dir" || return
  if [ -d "$cache_dir/lock" ] && [ "$(age "$cache_dir/lock")" -ge 60 ]; then
    rmdir "$cache_dir/lock" 2>/dev/null
  fi
  mkdir "$cache_dir/lock" 2>/dev/null || return
  trap 'rmdir "$cache_dir/lock" 2>/dev/null' EXIT
  [ "$(age "$cache_dir/attempt")" -ge "$refresh_seconds" ] || return
  [ "$(age "$cache_dir/failed")" -ge 1800 ] || return
  now=$(date +%s)
  [ "$now" -ge "$(cat "$cache_dir/wait-until" 2>/dev/null || echo 0)" ] || return
  touch "$cache_dir/attempt"
  if command -v security >/dev/null 2>&1; then
    credentials=$(security find-generic-password -s "Claude Code-credentials$suffix" -w 2>/dev/null)
  else
    credentials=$(cat "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json" 2>/dev/null)
  fi
  token=$(printf '%s' "$credentials" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
  expires_at=$(printf '%s' "$credentials" | jq -r '(.claudeAiOauth.expiresAt // 0) / 1000 | floor' 2>/dev/null)
  http=""
  if [ -z "$token" ]; then
    result=signed-out
  elif [ "${expires_at:-0}" -le $(( now + 60 )) ]; then
    result=expired
  elif version=$("$HOME/.local/bin/claude" --version 2>/dev/null | cut -d' ' -f1); [ -z "$version" ]; then
    result=no-claude
  else
    http=$(printf 'Authorization: Bearer %s\n' "$token" \
      | curl -s -m 5 -o "$cache_dir/usage.tmp" -D "$cache_dir/headers.tmp" -w '%{http_code}' \
        -H @- -H 'anthropic-beta: oauth-2025-04-20' -H "User-Agent: claude-cli/$version (external, cli)" -H 'x-app: cli' \
        'https://api.anthropic.com/api/oauth/usage?cedar_ember=1' 2>/dev/null)
    case $http in
      200)
        if jq -e 'type == "object"' "$cache_dir/usage.tmp" >/dev/null 2>&1; then
          mv "$cache_dir/usage.tmp" "$usage_file"
          result=ok
        else
          result=error
        fi
        ;;
      401|403) result=rejected ;;
      429)
        result=rate-limited
        retry=$(sed -n 's/^[Rr]etry-[Aa]fter: *\([0-9][0-9]*\).*/\1/p' "$cache_dir/headers.tmp")
        [ "${retry:-1800}" -le 3600 ] || retry=3600
        echo $(( now + ${retry:-1800} )) >"$cache_dir/wait-until"
        ;;
      000|"") result=offline ;;
      *) result=error ;;
    esac
  fi
  rm -f "$cache_dir/usage.tmp" "$cache_dir/headers.tmp"
  printf '{"result":"%s","http":"%s","expires_at":%s,"checked_at":%s}\n' \
    "$result" "$http" "${expires_at:-0}" "$now" >"$cache_dir/state.json"
  case $result in
    ok|signed-out|expired) rm -f "$cache_dir/failed" ;;
    offline) ;;
    *) touch "$cache_dir/failed" ;;
  esac
}

if [ "${1:-}" = "--refresh-usage" ]; then
  refresh_usage
  exit 0
fi

herdr_state=$cache_dir/herdr-$(printf '%s' "${HERDR_PANE_ID:-}" | tr -c 'A-Za-z0-9' _)

if [ "${1:-}" = "--herdr-clear" ]; then
  if [ -n "${HERDR_PANE_ID:-}" ]; then
    rm -f "$herdr_state"
    set -- pane report-metadata "$HERDR_PANE_ID" --source custom:claude-statusline --clear-token model
    for step in 0 1 2 3 4 5 6 7 8; do set -- "$@" --clear-token "context_$step"; done
    "${HERDR_BIN_PATH:-herdr}" "$@" >/dev/null 2>&1
  fi
  exit 0
fi

input=$(cat)
if ! command -v jq >/dev/null 2>&1; then
  echo "status line: jq is missing"
  exit 0
fi

if [ -n "${HERDR_PANE_ID:-}" ] && [ -n "${HERDR_SOCKET_PATH:-}" ]; then
  herdr_report=$(printf '%s' "$input" | jq -r '
    (.context_window.current_usage | if . == null then null
      else (.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0) end) as $used
    | (if $used == null then 0
        else ([[(.context_window.used_percentage // 0) / 10 | round, 0] | max, 10] | min) end) as $filled
    | [
        ((.model.display_name // "" | ascii_downcase | split(" ") | .[0] // "")
          + (if .effort.level then " " + .effort.level else "" end)),
        (if $used == null then ""
          else "context_\([[(.context_window.used_percentage // 0) / 12.5 | floor, 0] | max, 8] | min)" end),
        (if $used == null then ""
          else ([range(0; $filled)] | map("━") | join("")) + ([range($filled; 10)] | map("─") | join(""))
            + " \(($used / 1000) | round)k" end)
      ] | join("\t")')
  if [ -n "$herdr_report" ] && [ "$herdr_report" != "$(cat "$herdr_state" 2>/dev/null)" ]; then
    mkdir -p "$cache_dir" && printf '%s' "$herdr_report" >"$herdr_state"
    model=$(printf '%s' "$herdr_report" | cut -f1)
    level=$(printf '%s' "$herdr_report" | cut -f2)
    size=$(printf '%s' "$herdr_report" | cut -f3)
    set -- pane report-metadata "$HERDR_PANE_ID" --source custom:claude-statusline --token "model=$model"
    for step in 0 1 2 3 4 5 6 7 8; do
      if [ "context_$step" = "$level" ]; then set -- "$@" --token "context_$step=$size"; else set -- "$@" --clear-token "context_$step"; fi
    done
    "${HERDR_BIN_PATH:-herdr}" "$@" >/dev/null 2>&1 &
  fi
fi

dir=$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd // empty')
branch=""
if [ -n "$dir" ]; then
  branch=$(git -C "$dir" symbolic-ref --short -q HEAD 2>/dev/null || git -C "$dir" rev-parse --short HEAD 2>/dev/null)
fi

rate_limits=$(printf '%s' "$input" | jq -c '.rate_limits // empty' 2>/dev/null)
if [ -n "$rate_limits" ]; then
  mkdir -p "$cache_dir" && chmod 700 "$cache_dir"
  replied_at=$(tail -c 2000000 "$(printf '%s' "$input" | jq -r '.transcript_path // empty')" 2>/dev/null \
    | grep '"type":"assistant"' | tail -n 1 | jq -r '.timestamp // empty' 2>/dev/null)
  live=$cache_dir/live.tmp.$$
  if [ -n "$replied_at" ] && printf '%s\n' "$rate_limits" >"$live" && touch -d "$replied_at" "$live"; then
    if [ "$cache_dir/live.json" -nt "$live" ]; then rm -f "$live"; else mv "$live" "$cache_dir/live.json"; fi
  fi
  if [ "$(age "$cache_dir/attempt")" -ge "$refresh_seconds" ] && [ "$(age "$cache_dir/failed")" -ge 1800 ]; then
    nohup "$0" --refresh-usage >/dev/null 2>&1 &
  fi
fi

usage=null
if [ -f "$usage_file" ] && [ "$(age "$usage_file")" -lt 3600 ]; then
  usage=$(cat "$usage_file")
fi

printf '%s' "$input" | jq -r --arg branch "$branch" --arg account "$account" --argjson usage "$usage" '
  def mix($a; $b; $t): [range(0; 3) as $i | ($a[$i] + ($b[$i] - $a[$i]) * $t) | round];
  def grad($x; $mid; $top): (if $x >= $mid then mix([215, 195, 125]; [225, 150, 150]; ([($x - $mid) / ($top - $mid), 1] | min))
      else mix([150, 210, 150]; [215, 195, 125]; ([$x, 0] | max) / $mid) end) as $c
    | "\u001b[38;2;\($c[0]);\($c[1]);\($c[2])m";
  def color(p): grad(p; 60; 90);
  def plain: "\u001b[0m";
  def dim(s): "\u001b[2m" + s + plain;
  def bar($p; $fg): ([$p, 0] | max) as $a | ([$a, 100] | min) as $q
    | (($q / 100 * 80) | round) as $e | (($e / 8) | floor) as $full | ($e % 8) as $rem
    | "\u001b[48;5;238m" + $fg
      + ([range(0; $full)] | map("\u2588") | join(""))
      + (if $full < 10 then
           (if $rem > 0 then ["\u258f", "\u258e", "\u258d", "\u258c", "\u258b", "\u258a", "\u2589"][$rem - 1] else " " end)
           + ([range(0; 9 - $full)] | map(" ") | join(""))
         else "" end)
      + plain;
  def thousands: if . == null then null
    elif . >= 1000000 then (((. / 100000) | round) / 10 | tostring) + "M"
    else ((. / 1000) | round | tostring) + "k" end;
  def span: floor as $s
    | if $s <= 0 then "now"
      elif $s < 3600 then "\(($s / 60) | floor)m"
      elif $s < 86400 then "\(($s / 3600) | floor)h\((($s % 3600) / 60) | floor)m"
      else "\(($s / 86400) | floor)d\((($s % 86400) / 3600) | floor)h" end;
  def until_time: if . == null then null else (. - now) | span end;
  def elapsed: floor as $s | if $s < 60 then "\($s)s" else span end;
  def dollars: (. * 100 | round) as $c | "$\(($c / 100) | floor).\(($c % 100) | tostring | if length < 2 then "0" + . else . end)";
  def parts: map(select(. != null and . != "")) | join(dim(" | "));
  def money($minor; $exponent): ($minor / pow(10; $exponent)) | round | tostring;
  def credits($u): if $u == null then null
    else ($u.spend.used.amount_minor // $u.extra_usage.used_credits) as $used
      | ($u.spend.limit.amount_minor // $u.extra_usage.monthly_limit) as $limit
      | ($u.spend.used.exponent // $u.extra_usage.decimal_places // 2) as $exponent
      | ($u.spend.used.currency // $u.extra_usage.currency // "") as $currency
      | ($u.spend.percent // $u.extra_usage.utilization // 0) as $p
      | if ($u.spend.enabled // $u.extra_usage.is_enabled // false) and ($used // 0) > 0 then
          color($p) + "credits " + (if $currency == "USD" then "$" else $currency + " " end) + money($used; $exponent)
            + (if $limit then "/" + money($limit; $exponent) else "" end) + plain
        else null end
    end;
  def limit($name): if . == null or .used_percentage == null then null
    else (.used_percentage | round) as $p
      | color($p) + "\($name) \($p)%" + plain + (if .resets_at then " " + dim("resets " + (.resets_at | until_time)) else "" end)
    end;

  (.workspace.current_dir // .cwd // "") as $dir
  | (if .workspace.git_worktree or .worktree then " (worktree)" else "" end) as $worktree
  | ([.rate_limits.five_hour.used_percentage, .rate_limits.seven_day.used_percentage] | map(. // 0) | max) as $top

  | ([
      ([.model.display_name, .effort.level] | map(select(. != null)) | join(" ")),
      (if $account != "" then $account else null end),
      (($dir | split("/") | last) + $worktree + (if $branch != "" then " @ " + $branch else "" end)),
      (if .pr then "PR \(.pr.number)" + (if .pr.review_state then " " + .pr.review_state else "" end) else null end)
    ] | parts),

    ([
      (.context_window | if . == null or .used_percentage == null then null
        else (.current_usage | if . == null then null
              else ((.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0)) end) as $used
          | (.used_percentage | round) as $p
          | grad($p; 62.5; 100) as $fg
          | bar($p; $fg) + " " + $fg + "\($p)%" + plain
            + (if $used then " " + dim("\($used | thousands)"
                + (if $p > 0 then " of \(($used * 100 / $p / 100000 | round) * 100000 | thousands)" else "" end))
              else "" end)
        end),
      (.rate_limits.five_hour | limit("5h")),
      (.rate_limits.seven_day | limit("week")),
      (credits($usage) // (if $top >= 100 then color(100) + "over limit: usage credits" + plain else null end)),
      (.rate_limits.spend_limit | if . == null then null
        else limit("spend") + (if .used_usd then " " + dim("\(.used_usd | dollars) of \(.limit_usd | dollars) \(.period // "")") else "" end)
        end),
      (.prompt_cache | if . == null then null
        elif .warm then "cache warm" + (if .expires_at then " " + dim(.expires_at | until_time) else "" end)
        else "cache cold" end),
      (.cost | if . == null then null
        else ((.total_cost_usd // 0) | dollars) + " API"
          + dim(" +\(.total_lines_added // 0)/-\(.total_lines_removed // 0) " + ((.total_duration_ms // 0) / 1000 | elapsed))
        end)
    ] | parts)
'
