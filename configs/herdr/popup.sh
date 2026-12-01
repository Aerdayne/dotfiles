#!/bin/bash
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH

close_on_key() {
  printf '\n  \033[2many key closes\033[0m'
  tput civis
  read -rsn1
  tput cnorm
}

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

show_usage() {
  cache=${XDG_CACHE_HOME:-$HOME/.cache}
  local files=() file account
  for file in "$cache"/claude-statusline/usage.json "$cache"/claude-statusline-*/usage.json; do
    if [ -f "$file" ]; then files+=("$file"); fi
  done
  if [ ${#files[@]} -eq 0 ]; then
    printf '\n  No Claude usage yet: it appears once a Claude Code status line has run.\n'
    return
  fi
  for file in "${files[@]}"; do
    account=""
    if [ ${#files[@]} -gt 1 ]; then account=$(account_of "${file%/usage.json}"); fi
    jq -r --arg account "$account" --argjson modified "$(stat -f %m "$file")" '
      def mix($a; $b; $t): [range(0; 3) as $i | ($a[$i] + ($b[$i] - $a[$i]) * $t) | round];
      def colour($p): (if $p >= 60 then mix([215, 195, 125]; [225, 150, 150]; ([($p - 60) / 30, 1] | min))
          else mix([150, 210, 150]; [215, 195, 125]; ([$p, 0] | max) / 60) end) as $c
        | "\u001b[38;2;\($c[0]);\($c[1]);\($c[2])m";
      def plain: "\u001b[0m";
      def dim(s): "\u001b[2m" + s + plain;
      def bar($p; $fg; $cells): ([[$p, 0] | max, 100] | min) as $q
        | (($q / 100 * $cells * 8) | round) as $e | (($e / 8) | floor) as $full | ($e % 8) as $rem
        | "\u001b[48;5;238m" + $fg
          + ([range(0; $full)] | map("█") | join(""))
          + (if $full < $cells then
               (if $rem > 0 then ["▏", "▎", "▍", "▌", "▋", "▊", "▉"][$rem - 1] else " " end)
               + ([range(0; $cells - $full - 1)] | map(" ") | join(""))
             else "" end)
          + plain;
      def span: floor as $s
        | if $s <= 0 then "now"
          elif $s < 3600 then "\(($s / 60) | floor)m"
          elif $s < 86400 then "\(($s / 3600) | floor)h\((($s % 3600) / 60) | floor)m"
          else "\(($s / 86400) | floor)d\((($s % 86400) / 3600) | floor)h" end;
      def pad($n): . + ([range(length; $n)] | map(" ") | join(""));
      def padleft($n): ([range(length; $n)] | map(" ") | join("")) + .;
      def line($name): if . == null or .utilization == null then empty
        else (.utilization | round) as $p | colour($p) as $fg
          | "  " + ($name | pad(12)) + bar($p; $fg; 24) + " " + $fg + ("\($p)%" | padleft(4)) + plain
            + (if .resets_at then dim("   resets in "
                + (.resets_at | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601 - now | span))
              else "" end)
        end;
      "",
      "  Claude usage" + (if $account != "" then ", " + $account else "" end)
        + dim("   as of \($modified | strflocaltime("%H:%M"))"),
      "",
      (.five_hour | line("5 hours")),
      (.seven_day | line("week")),
      (.seven_day_opus | line("week Opus")),
      (.seven_day_sonnet | line("week Sonnet"))
    ' "$file"
  done
}

case ${1:-} in
  git)
    if git rev-parse --git-dir >/dev/null 2>&1; then exec gitui; fi
    printf '\n  %s is not a git repository\n' "${PWD/#$HOME/~}"
    close_on_key
    ;;
  shell)
    exec fish
    ;;
  usage)
    show_usage
    close_on_key
    ;;
  *)
    echo "usage: popup.sh git|shell|usage" >&2
    exit 2
    ;;
esac
