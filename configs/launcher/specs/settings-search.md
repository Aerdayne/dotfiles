# System Settings search

## Problem

Typing `sound` finds nothing: the launcher searches apps and menu entries only, so System Settings panes and the
settings inside them can't be found, and Spotlight no longer opens on cmd + space.

## Solution

- At start the launcher reads the System Settings panes macOS ships, with the options each pane lists for search,
  and mixes them into the top-level search like apps.
- Enter on a pane opens System Settings at that pane, and Enter on an option opens it at the option.
- Panes have the icons of the System Settings sidebar, and options the icon of their pane.
- A pane with several matching options is one row, which opens a menu of them: `display` gives 4 rows instead of 24.

Considered and rejected:

- Evaluating the conditions macOS attaches to panes and options (a mouse connected, a battery, Touch ID, a CD
  drive, a school-managed Mac): each needs its own hardware or account check. Without them a few rows show that
  this Mac's System Settings hides.
- Settings panes installed by other apps: they ship no option lists.
- System Settings' AppleScript list of panes and anchors: it launches System Settings.
- The panes' `IconName`: 6 of the 19 name no image, and others are outdated or generic.

## What exists today

Read on this Mac (macOS 27.2.1, language `en-US`) on 2026-12-11:

- `/System/Library/ExtensionKit/Extensions` holds 289 extensions; 52 have
  `EXAppExtensionAttributes.EXExtensionPointIdentifier` `com.apple.Settings.extension.ui`, and 51 of those have
  `SettingsExtensionAttributes.allowsXAppleSystemPreferencesURLScheme` true (Home is the exception).
- The localized `CFBundleDisplayName` (`Bundle.object(forInfoDictionaryKey:)`) is a readable name for 49 of the
  51. Battery's is `PowerPreferences`; it and Touch ID name themselves in `representations`, each with a `predicate`
  and an optional `sidebar-name`: Battery "Energy" or "Battery" (keys in the pane's Localizable strings), Touch ID
  "Login Password" or "Touch ID & Password". Headphones has only `HeadphoneSettingsExtension`; System Settings shows
  the connected headphones' name there.
- 29 panes name a `searchTermsFileName`; 24 of them have `<name>.searchTerms` in `en.lproj`. Each file is a
  dictionary from a key to `{"localizableStrings": [{"title", "index", "comments", "desktopOnly"?,
  "portableOnly"?}]}`. There are 497 keys and 599 strings; every string has a title, 133 have no `index`, one key
  has no strings and one an empty list. `index` is comma-separated words, for Sound volume "audio, hear, level,
  volume, louder, softer, ...".
- Sound has six keys and seven options, since its output key has two strings: Sound output, AirPlay audio
  streaming, Sound input, Sound volume, Output balance, Mute the sound, Alerts and sound effects. Accessibility has
  342 keys.
- Reading all 51 panes with their option files took 0.06 s in a compiled test program.
- `x-apple.systempreferences:<bundle id>` opens a pane; the launcher already opens
  `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` from the paste banner.
- Top-level search ranks `SearchCandidate`s from menu entries and apps (`Search.rank`): every query word must be in
  the label, leaf, aliases or subtitle, or equal a description word. Apps are scanned at start and rescanned when
  the app folders change; a scan error at start stops the launcher with the message.

Tested on 2026-12-13 by opening links and asking System Settings over AppleScript:

- The keys of the option files are the anchors of `x-apple.systempreferences:<bundle id>?<anchor>`. System Settings
  lists 432 of the 497 as anchors; 27 are in panes it doesn't list to AppleScript, such as those under General, and
  38 are not listed. `?nightShiftSection` on Displays opens the Night Shift dialog.
- A link with a key that isn't an anchor still opens the pane. While one of its dialogs is open, System Settings
  ignores links.
- `NSWorkspace.icon(forFile:)` on the `.appex` gives the sidebar icon, except: Battery and Touch ID, whose named
  representations carry a `sidebar-iconUTTypeIdentifier`; VPN, Spotlight and Siri, whose sidebar icons are
  `com.apple.graphic-icon.vpn`, `com.apple.graphic-icon.search` and the icon of Siri.app; and Headphones, which has
  a generic one.

## Decisions

1. Build it: "yes", to the proposal of a settings index in the top-level search, panes and their options, Enter
   opening the pane, and panes from other apps left out.
2. Opening at the option: "later", then "later is now".
3. Icons: "can't we use the proper icons", with a screenshot of the System Settings sidebar.
4. Order: "let's try", to panes always coming before options, so `display` shows Displays before Accessibility's
   Display.
5. Grouping: "yes", to one row per pane with its matching options, Enter listing them with "Open <pane>" first, Alt
   opening the pane, and a single matching option shown directly. Asked after "anywat to actually group these in
   submenus instead of showing them flat? that's a lot".
6. Hyphens: "yes", to ignoring hyphens when matching settings, as `wifi` found nothing.

## Technical design

- `LauncherCore`: `SettingsIndex.scan(folder: URL) throws -> [SettingEntry]`.

  ```swift
  public struct SettingEntry: Equatable {
      public var label: String
      public var pane: String
      public var paneIdentifier: String
      public var words: String
      public var isPane: Bool
      public var anchor: String?
      public var icon: SettingIcon
  }

  public enum SettingIcon: Equatable {
      case file(URL)
      case type(UTType)
  }
  ```

  - `label`: the pane's name on a pane row, the option's title on an option row.
  - `pane`: the pane's names joined with " or " ("Energy or Battery"); a pane row has its own name.
  - `paneIdentifier`: the pane's bundle identifier.
  - `words`: on an option, its `index` with commas turned into spaces, then the pane's names; empty on a pane.
  - `anchor`: on an option, its key in the option file; none on a pane.
  - `url`: `x-apple.systempreferences:<paneIdentifier>`, with `?` and the percent-encoded anchor when there is one.
- Icons: a pane row named by a representation has that representation's `sidebar-iconUTTypeIdentifier`. VPN,
  Spotlight and Siri have the icons listed above, Headphones the System Settings app's, and every other pane its
  `.appex` file's. An option has the icon of its pane's last row (Battery, not Energy). An icon type that doesn't
  exist is an error naming the bundle.
- Which panes: every `.appex` in the folder whose extension point is `com.apple.Settings.extension.ui` and whose
  `allowsXAppleSystemPreferencesURLScheme` is true. Others are skipped without a message.
- Names: when `representations` has entries with a `sidebar-name`, each distinct name, looked up in the pane's
  Localizable strings, is a pane row; predicates are not evaluated. Otherwise the localized `CFBundleDisplayName` is
  the one name. A pane with neither is an error naming its bundle.
  A non-breaking hyphen in a name ("Wi-Fi") becomes a plain one.
- Options: from `<searchTermsFileName>.searchTerms` in the bundle's localization for the user's languages
  (`Bundle.path(forResource:ofType:)`). Each string is an option row; `desktopOnly` and `portableOnly` are ignored.
  A key with no strings adds nothing. A pane naming a file that doesn't exist adds no options. A file that isn't a
  dictionary of dictionaries, `localizableStrings` that isn't a list, or a string without a `title` is an error
  naming the file and key. Options with the same title in one pane are one row.
- Order: panes by name (`localizedStandardCompare`), each pane row followed by its options sorted by title.
- Search: `topLevelSearchCandidates(apps:settings:)` adds one candidate per entry after the apps: kind `other` for a
  pane and `option` for an option, the label, `words` as the description, depth 1, `isTopLevel` true, order after
  the apps. So an app with the same name comes first, a top-level menu entry with the same label comes before the
  pane, and `louder` finds Sound volume by its index word. Options come after every other match, in their own order.
  Words of the label and of `words` that have a hyphen also match without it.
- Grouping: `SettingsIndex.grouped` takes every top-level match, before the limit of 60 rows.
  - A pane with two or more matching options becomes one row holding them. It stands where the pane's first row
    stood: its own when its name matches, otherwise its best option's, with the pane's last name (Battery).
  - Other rows of that pane are left out. A pane with one matching option or none keeps its rows as they are.
  - The row: the pane's label and icon, detail "System Settings, <n> options", a chevron. Enter "Show options" opens
    a menu, and Alt "Open" opens the pane.
  - The menu: "Open <pane>", then the matching options in their order, without the pane in their detail. Typing
    searches in it. Esc, or Delete with no text, goes back to the earlier text and selection.
- Launcher: the scan runs once at start, from `/System/Library/ExtensionKit/Extensions`; an error stops the launcher
  with the message, like the app scan. It logs "Loaded System Settings: <n> panes, <m> options". The entries join
  the top-level rows only while there is text, like apps.
- Row: the label; detail "System Settings" on a pane and "System Settings, <pane>" on an option; its icon;
  footer `url` in monospace. Enter "Open" hides the panel and opens that URL; when macOS refuses it, the error bar
  says "<label> failed. Can't open <url>" with Retry. No Alt action.

## Left to the implementer

- How the row source, candidates and scan are wired into `Launcher`, and the test fixtures' shape.

## Acceptance criteria

1. The scan keeps only Settings extensions that allow the URL scheme; names a pane from its display name or from
   each named representation; lists each option title once with its index words and pane names; skips keys without
   strings; and fails, naming the file, on a string without a title. Test: new `SettingsIndexTests`, with bundles
   built in a temporary folder.
2. Typing `sound` ranks an app named Sound first, a top-level menu entry labelled Sound next, then the Sound pane,
   then its options; `louder` finds Sound volume; `display` ranks Displays before Accessibility's Display. Test:
   `SearchTests`.
3. By hand on this Mac, in the README checklist: the log shows the settings count at start; typing `sound` shows the
   Sound pane with seven options and the sidebar's icon; Enter lists them, and Enter on Sound volume opens System
   Settings at Sound; Enter on Night Shift options opens the Night Shift dialog.
4. An option's URL has its key as the percent-encoded anchor. Test: `SettingsIndexTests`.
5. Icons come from the bundle, the representation or the sidebar list, and an unknown icon type fails naming the
   bundle. Test: `SettingsIndexTests`.
6. Matches group by pane as described, also for a pane with two names. Test: `SearchTests`.
7. `wifi`, `wif` and `wi-fi` find the Wi-Fi pane. Test: `SearchTests`, and `SettingsIndexTests` for the pane's name.

## Open questions

- Headphones shows as "HeadphoneSettingsExtension". Recommended: leave it until the user sees it as a problem.

## Out of scope

- The conditions above, and panes from other apps.
