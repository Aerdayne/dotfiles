#!/bin/bash
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH

if git rev-parse --git-dir >/dev/null 2>&1; then
  exec gitui
fi
printf '\n  %s is not a git repository\n\n  \033[2many key closes\033[0m' "${PWD/#$HOME/~}"
tput civis
read -rsn1
tput cnorm
