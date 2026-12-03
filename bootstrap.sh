#!/usr/bin/env bash
set -e

# Install Xcode Command Line Tools if not present
if ! xcode-select -p &>/dev/null; then
  echo "Installing Xcode Command Line Tools..."
  sudo -v

  CLT_PLACEHOLDER="/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress"
  rm -f "$CLT_PLACEHOLDER"
  touch "$CLT_PLACEHOLDER"
  trap 'rm -f "$CLT_PLACEHOLDER"' EXIT

  CLT_LABEL=$(softwareupdate -l 2>/dev/null \
    | awk -F'Label: ' '/Label:.*Command Line Tools for Xcode/ {print $2}' \
    | tail -n 1)

  if [ -n "$CLT_LABEL" ]; then
    echo "Installing: $CLT_LABEL"
    sudo softwareupdate -i "$CLT_LABEL" --verbose || true
  fi

  rm -f "$CLT_PLACEHOLDER"
  trap - EXIT

  # Fallback to GUI installer and wait until active developer directory is set
  if ! xcode-select -p &>/dev/null; then
    echo "Falling back to GUI installer — complete the prompt to continue..."
    xcode-select --install 2>/dev/null || true
    open "/System/Library/CoreServices/Install Command Line Developer Tools.app" 2>/dev/null || true
    until xcode-select -p &>/dev/null; do
      sleep 5
    done
  fi
fi

DOTFILES_DIR="$HOME/dotfiles"

if [ -d "$DOTFILES_DIR/.git" ]; then
  echo "Dotfiles already cloned, pulling latest..."
  git -C "$DOTFILES_DIR" pull
  git -C "$DOTFILES_DIR" submodule update --init --recursive
else
  echo "Cloning dotfiles..."
  git clone --recursive https://github.com/Aerdayne/dotfiles.git "$DOTFILES_DIR"
fi

cd "$DOTFILES_DIR"
./install
