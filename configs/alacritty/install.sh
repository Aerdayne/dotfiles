#!/bin/sh
# Homebrew disabled its alacritty cask on 2026-09-01 because the app isn't notarized, so this installs the
# official release from GitHub, checked against the checksum below, and links its command where the cask did.
# To update: change the version and the checksum (shasum -a 256 of the new .dmg), then run this again.
set -eu

version=0.17.0
checksum=ad8d7de35fb38e43184776cac6dfee05ca325caa0b6639a06a55e54e4b026620
app=/Applications/Alacritty.app
command=/opt/homebrew/bin/alacritty

if [ "$(defaults read "$app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null)" != "$version" ]; then
  download=$(mktemp -d)
  trap 'hdiutil detach -quiet "$download/volume" 2>/dev/null; rm -rf "$download"' EXIT
  curl -fsSL -o "$download/Alacritty.dmg" \
    "https://github.com/alacritty/alacritty/releases/download/v$version/Alacritty-v$version.dmg"
  echo "$checksum  $download/Alacritty.dmg" | shasum -a 256 -c - >/dev/null
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$download/volume" "$download/Alacritty.dmg"
  rm -rf "$app"
  cp -R "$download/volume/Alacritty.app" "$app"
  echo "Installed Alacritty $version"
fi

if [ "$(readlink "$command" 2>/dev/null)" != "$app/Contents/MacOS/alacritty" ]; then
  ln -sfn "$app/Contents/MacOS/alacritty" "$command"
  echo "Linked $command"
fi
