#!/usr/bin/env bash

set -e

osascript -e 'tell application "System Settings" to quit' 2>/dev/null || true

# Set desktop wallpaper folder with rotation
# Note: requires Automation permission for Terminal in
# System Settings > Privacy & Security > Automation
if [ "$(sw_vers -productVersion | cut -d . -f 1)" = 27 ]; then
    # On macOS 27 System Events stores a POSIX file as a folder that doesn't exist, and it can't set the rotation.
    # A plain path is stored like a folder picked in System Settings, and macOS shuffles it on its own schedule
    osascript -e "tell application \"System Events\" to tell every desktop to set pictures folder to \"$HOME/wallpapers\"" ||
        echo "Warning: could not set desktop wallpaper. Set it manually in System Settings > Wallpaper."
    # The screen saver shows the same folder, for a Mac where a profile forces one (we switch it off below).
    # The Photos screen saver keeps its folder in its own container
    photo_chooser="$HOME/Library/Containers/com.apple.ScreenSaver.iLife-Slideshow-Extension/Data/Library/Preferences/ByHost/com.apple.ScreenSaverPhotoChooser"
    {
        osascript -e 'tell application "System Events" to set current screen saver to screen saver "Photos"' &&
            mkdir -p "$(dirname "$photo_chooser")" &&
            defaults write "$photo_chooser" SelectedSource -int 4 && # 4 = a folder
            defaults write "$photo_chooser" SelectedFolderPath -string "$HOME/wallpapers" &&
            defaults write "$photo_chooser" CustomFolderDict -dict identifier "$HOME/wallpapers" name wallpapers &&
            defaults write "$photo_chooser" ShufflesPhotos -bool true
    } || echo "Warning: could not set the screen saver. Set it manually in System Settings > Wallpaper."
else
    osascript <<EOF || echo "Warning: could not set desktop wallpaper. Set it manually in System Settings > Wallpaper."
tell application "System Events"
    tell every desktop
        set pictures folder to POSIX file "$HOME/wallpapers"
        set picture rotation to 1
        set random order to true
        set change interval to 3600.0
    end tell
end tell
EOF
fi

# Dark mode, through System Events like the wallpaper so it applies without logging out
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' ||
    echo "Warning: could not turn on dark mode. Turn it on in System Settings > Appearance."

sudo --validate

# Disable startup sound
sudo nvram SystemAudioVolume=%01
sudo nvram StartupMute=%01

# https://www.defaults-write.com/
# https://macos-defaults.com/
# Helpful commands:
#   defaults help
#   defaults domains
#   defaults find #{word}

defaults -currentHost write com.apple.controlcenter.plist BatteryShowPercentage -bool true # Enable battery percentage in menu bar
# Fewer menu bar icons: these two stay in Control Center, and cmd+space opens configs/launcher instead of Spotlight
defaults -currentHost write com.apple.controlcenter Bluetooth -int 8
defaults -currentHost write com.apple.controlcenter NowPlaying -int 8
defaults -currentHost write com.apple.Spotlight MenuItemHidden -int 1
defaults write com.apple.dock mru-spaces -bool false # Disable auto rearrangement of spaces based on recency of their usage
defaults write -g NSScrollViewRubberbanding -int 0 # Disable rubber scrolling
defaults write -g AppleFontSmoothing -int 0 # Alacritty changelog: "`font.use_thin_strokes` config field; to use thin strokes on macOS, set `AppleFontSmoothing` to 0"

# Trackpad tap to click (both built-in and Bluetooth trackpad)
defaults write -g com.apple.mouse.tapBehavior -int 1
defaults -currentHost write NSGlobalDomain com.apple.mouse.tapBehavior -int 1
defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true

defaults write -g com.apple.trackpad.forceClick -int 1 # Trackpad force click

# Trackpad gestures (built-in)
defaults write com.apple.AppleMultitouchTrackpad DragLock -bool false
defaults write com.apple.AppleMultitouchTrackpad Dragging -bool true
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -bool false
defaults write com.apple.AppleMultitouchTrackpad TrackpadCornerSecondaryClick -int 0
defaults write com.apple.AppleMultitouchTrackpad TrackpadFiveFingerPinchGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerHorizSwipeGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerPinchGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerVertSwipeGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadHandResting -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadHorizScroll -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadMomentumScroll -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadPinch -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadRightClick -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadRotate -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadScroll -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -int 0
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerHorizSwipeGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerTapGesture -int 0
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerVertSwipeGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadTwoFingerDoubleTapGesture -int 1
defaults write com.apple.AppleMultitouchTrackpad TrackpadTwoFingerFromRightEdgeSwipeGesture -int 3
defaults write com.apple.AppleMultitouchTrackpad USBMouseStopsTrackpad -int 0
defaults write com.apple.AppleMultitouchTrackpad UserPreferences -int 1

# Trackpad gestures (Bluetooth/Magic Trackpad)
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad DragLock -bool false
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Dragging -bool true
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -bool false
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadCornerSecondaryClick -int 0
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadFiveFingerPinchGesture -int 2
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadFourFingerHorizSwipeGesture -int 2
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadFourFingerPinchGesture -int 2
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadFourFingerVertSwipeGesture -int 2
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadHandResting -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadHorizScroll -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadMomentumScroll -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadPinch -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadRightClick -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadRotate -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadScroll -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -int 0
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerHorizSwipeGesture -int 2
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerTapGesture -int 0
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerVertSwipeGesture -int 2
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadTwoFingerDoubleTapGesture -int 1
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadTwoFingerFromRightEdgeSwipeGesture -int 3
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad USBMouseStopsTrackpad -int 0
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad UserPreferences -int 1

# Dock
defaults write com.apple.dock "autohide" -bool "true" # Autohide Dock
defaults write com.apple.dock "autohide-time-modifier" -float 0 # Make Dock appear and disappear instantly
defaults write com.apple.dock "expose-animation-duration" -float 0 # Open Mission Control without its animation (no effect from macOS 27.2, where WindowManager draws Mission Control)
defaults write com.apple.dock "mineffect" -string "scale" # Minimise windows with the quicker scale effect instead of the genie
# Reduce space transition motion (not always instant). macOS only lets terminals with Full Disk Access write these
defaults write com.apple.universalaccess reduceMotion -bool true &&
    defaults write com.apple.Accessibility ReduceMotionEnabled -bool true ||
    echo "Warning: could not turn on Reduce motion. Turn it on in System Settings > Accessibility > Display."
defaults write com.apple.dock "show-recents" -bool "false" # Hide recents from Dock

# Finder
defaults write com.apple.finder "QuitMenuItem" -bool "true" # Quit option in the Finder
defaults write NSGlobalDomain "AppleShowAllExtensions" -bool "true" # Show file extensions in the Finder
defaults write com.apple.finder "AppleShowAllFiles" -bool "true" # Show hidden files in the Finder
defaults write com.apple.finder "ShowPathbar" -bool "true" # Show path bar in the Finder
defaults write com.apple.finder "FXPreferredViewStyle" -string "Nlsv" # List view in the Finder, for folders without a view of their own
defaults write com.apple.finder "CreateDesktop" -bool "false" # Hide all icons on desktop
# Remove all widgets (a new Mac has three on its desktop). Hiding them with StandardHideWidgets isn't enough:
# they come back whenever the desktop is shown
defaults write com.apple.notificationcenterui widgets -dict instances "<array/>" vers "<integer>1</integer>"

# Disable macOS Mission Control shortcuts that conflict with skhd
# 79/80 = Move left/right a space (ctrl+left/right), 81/82 = same with ctrl+arrow
# The values are XML so that they are stored as booleans and numbers: macOS ignores a shortcut stored as strings
disabled="<dict><key>enabled</key><false/></dict>"
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 79 "$disabled" 80 "$disabled" 81 "$disabled" 82 "$disabled"

# Switch input source with ctrl+cmd+tilde (60), disable the alternate shortcut (61)
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 "<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>96</integer><integer>50</integer><integer>1310720</integer></array><key>type</key><string>standard</string></dict></dict>" 61 "$disabled"

# cmd+space (64) opens configs/launcher instead of Spotlight
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 "$disabled"

# Keyboard
defaults write -g InitialKeyRepeat -int 25 # Delay until key repeat (375ms)
defaults write -g KeyRepeat -int 2 # Key repeat rate (~30ms between repeats)
defaults write -g TSMLanguageIndicatorEnabled -bool false # No input language bubble when a text field gets focus (takes effect after logging in again)

# True Tone is switched on/off by configs/yabai/sync-true-tone.js depending on external displays

# MonitorControl: write the saved brightness back to monitors when they reconnect (dock, wake),
# instead of showing the saved value while the monitor comes back at its own brightness
defaults write app.monitorcontrol.MonitorControl startupAction -int 1
defaults write app.monitorcontrol.MonitorControl menuIcon -int 3 # Menu bar icon only with an external display

# Prevent sleep when connected to power
sudo pmset -c displaysleep 0  # Never turn off display on charger
sudo pmset -c sleep 0         # Never sleep on charger

# Disable screen saver (lock screen still works)
defaults -currentHost write com.apple.screensaver idleTime -int 0

killall Finder
killall Dock
killall NotificationCenter
killall cfprefsd 2>/dev/null || true
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

echo ""
echo "Note: the following settings may need to be set manually:"
echo "  - Wallpaper rotation: System Settings > Wallpaper"
echo "  - Input sources (ABC and Russian): System Settings > Keyboard > Text Input"
echo "  - Input source switching (Ctrl+Cmd+\`): System Settings > Keyboard > Keyboard Shortcuts > Input Sources"
