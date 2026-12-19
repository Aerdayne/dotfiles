# yabai

skhd's bindings in `configs/skhd/.skhdrc` drive yabai. Most of them, such as creating, focusing and destroying spaces or sending a window to another one, go through yabai's scripting addition, which is why the installer needs SIP partly disabled.

## macOS 27

yabai 7.1.25, the newest release, doesn't support macOS 27: its scripting addition refuses that version, so the space bindings do nothing. On macOS 27 the Brewfile skips the release, and `install.sh` builds yabai from upstream's source at a fixed commit plus `macos-27-scripting-addition.patch`. The patch is kept here so that nothing is fetched from the fork it starts from.

The patch holds the scripting addition changes of [AhsanFazal/yabai](https://github.com/AhsanFazal/yabai) at `ad8d5ad`, plus these changes:

- After a switch to a space without windows, the scripting addition makes Finder the front application. macOS 27 otherwise activates an application whose windows are on another space and follows them back there.
- yabai notices Mission Control again. On macOS 27.2 WindowManager draws it instead of the Dock, and upstream waits for a space named `SpacesBarWindowController` that 27.2 never creates, so `mission_control_enter` and `mission_control_exit` never fired and yabai kept handling the mouse inside Mission Control. With the patch yabai looks for WindowManager's windows whenever one is added to a space (level 14 is the desktops bar of Mission Control, 19 is App Exposé, 18 is Show Desktop) and then checks every 0.1 s until they are gone, the way it handles the Dock's window on old macOS versions.
- While Mission Control is open, yabai no longer puts a window that macOS moves or resizes straight back into its tile. macOS 27 resizes a window the moment it's dropped on another display, and the old tile sent it back to the desktop it came from. A window dropped on the desktop a display is showing is laid out there at once, one dropped on another desktop when that desktop is next shown, and anything else when Mission Control closes.
- A window that leaves native full screen stays tiled. Right after the full-screen space closes, macOS can leave the window out of its space's window list while it already reports the window on that space, and upstream then removes the window from the layout and puts it back on the normal layer, in front of the tiled windows, until Mission Control is opened. With the patch yabai keeps a window that macOS reports on the space.

A build stops yabai and counts as an update. By hand, follow it with:

```bash
./configs/yabai/setup-yabai-sudoers.sh
yabai --start-service
```

The build is signed with a self-signed certificate, `yabai-cert`, which `install.sh` creates in the login keychain on its first run; macOS then asks once whether codesign may use its key, and the answer is Always Allow. macOS ties yabai's Accessibility entry to that certificate, so the entry stays valid for later builds. After the first build, in System Settings > Privacy & Security > Accessibility remove yabai and add `/opt/homebrew/bin/yabai` again, because switching the entry off and on keeps the old signature.

Once a release supports macOS 27, delete `install.sh`, the patch, its step in `workflows/startup.conf.yml` and the condition in the Brewfile, then run:

```bash
rm /opt/homebrew/bin/yabai ~/.local/state/yabai/source-build
security delete-identity -c yabai-cert
./install
```

## After yabai updates

`.yabairc` loads the scripting addition with `sudo`, which can't ask for a password when yabai starts at login. A sudoers entry allows that one command without a password, but only for the binary whose SHA-256 hash it names, so every update leaves it outdated, and `.yabairc` shows a notification instead of loading the addition. Renew the entry and restart yabai:

```bash
./configs/yabai/setup-yabai-sudoers.sh
yabai --restart-service
```

If yabai doesn't come back (`could not access accessibility features` in `/tmp/yabai_$USER.err.log`), macOS doesn't trust the new binary yet: turn on its new entry in System Settings > Privacy & Security > Accessibility, then run `yabai --start-service`.

The same notification appears whenever the addition doesn't load, and an outdated entry is only one cause. The others:

- The boot argument from the installation steps takes effect only once the Mac restarts after `nvram boot-args`. Until then `sysctl -n kern.bootargs` prints nothing.
- The addition doesn't support the macOS version, and the Dock's log says so: `/usr/bin/log show --last 10m --predicate 'sender == "payload"'` shows `spaces functionality is only supported on …`. On macOS 27 that means the source build above hasn't run.

Without the addition, switching to an app on another desktop also plays macOS's desktop-switch animation, because the addition is what sets its time to zero.

## Helper scripts

yabai runs most of these on its signals (see `.yabairc`), and each script starts with a fuller explanation.

- `refresh-moved-spaces.sh`: yabai doesn't recompute the layout of a space that's dragged to another display in Mission Control, so the next time the space is shown its windows snap back to the old display's coordinates. While Mission Control is open, this refreshes the layout of any space whose display changed.
- `sync-true-tone.js`: True Tone tints every connected display and macOS has no per-display switch, so this keeps it on only while the MacBook is used without an external one.
- `fix-notch-shield.sh` and `recreate-space.sh`: macOS sometimes leaves a black bar stuck behind the menu bar on the MacBook screen, and only destroying that desktop removes it. When that happens, the desktop is replaced with a fresh one holding the same windows. `top-windows.swift` lists the windows along the top of each display, which is how the bar was identified.
- `focus-adjacent-space.sh`: yabai's previous and next space follow macOS's list of displays rather than where the displays are, so skhd's ⌃← and ⌃→ use this instead, which goes left to right across them.
