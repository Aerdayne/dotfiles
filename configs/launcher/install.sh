#!/bin/sh
# Builds the launcher, assembles ~/Applications/Launcher.app, signs it with yabai-cert and (re)starts it through a
# LaunchAgent. macOS ties an Accessibility grant (needed to paste from the clipboard history) to the signature, so
# the certificate that configs/yabai/install.sh creates keeps the grant across builds.
set -eu

identity=yabai-cert
label=local.dotfiles.launcher
here=$(cd "$(dirname "$0")" && pwd)
app=$HOME/Applications/Launcher.app
agent=$HOME/Library/LaunchAgents/$label.plist
log=$HOME/Library/Logs/launcher.log
domain=gui/$(id -u)

echo "Checking the code signing certificate $identity"
if ! security find-identity -p codesigning | grep -q "\"$identity\""; then
  echo "The code signing certificate $identity is missing. Run configs/yabai/install.sh first: it creates it." >&2
  exit 1
fi

echo "Building the release"
(cd "$here" && swift build -c release)
binary=$(cd "$here" && swift build -c release --show-bin-path)/Launcher

echo "Assembling $app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$binary" "$app/Contents/MacOS/Launcher"
cat >"$app/Contents/Info.plist" <<END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>$label</string>
  <key>CFBundleName</key>
  <string>Launcher</string>
  <key>CFBundleExecutable</key>
  <string>Launcher</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>Launcher runs the actions and providers in your menu, and some of them script other apps.</string>
</dict>
</plist>
END

echo "Signing $app with $identity"
codesign --force --sign "$identity" "$app"

echo "Writing $agent"
mkdir -p "$(dirname "$agent")" "$(dirname "$log")"
cat >"$agent" <<END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$app/Contents/MacOS/Launcher</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>ProcessType</key>
  <string>Interactive</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>$HOME/.local/bin:/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>StandardOutPath</key>
  <string>$log</string>
  <key>StandardErrorPath</key>
  <string>$log</string>
</dict>
</plist>
END

echo "Restarting the launcher"
if output=$(launchctl bootout "$domain/$label" 2>&1); then
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    launchctl print "$domain/$label" >/dev/null 2>&1 || break
    sleep 0.5
  done
else
  case $output in
    *"No such process"* | *"Could not find service"*) echo "It wasn't running" ;;
    *)
      echo "$output" >&2
      exit 1
      ;;
  esac
fi
launchctl bootstrap "$domain" "$agent"
echo "Started $label; its output goes to $log"
