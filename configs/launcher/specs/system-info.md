# Live system info and item details

## Problem

System info runs `fastfetch` once when its menu opens, so its CPU and memory figures are already out of date while
they are read, and its memory and disk figures differ from what macOS shows. Items can only be rows: there is no
place for a breakdown such as memory by kind.

## Solution

- Items can carry a detail: a pane right of the list that shows the selected item's headings, labels, meters and
  separators, like Raycast's list detail. Provider items set it in their JSON; built-in menus set it in Swift.
- System info becomes a built-in menu that reads macOS's counters itself. While it is shown, CPU, memory, battery
  and uptime are read again every second and storage every 10 s. Nothing is read while the panel is hidden.
- Its rows stay CPU, memory, disk (now Storage), battery and uptime, each with a detail.

Considered and rejected:

- Running the script again every second: each run starts 4 processes, uses 30 ms of CPU and takes 0.25 s to measure
  CPU, where reading the counters takes 6 microseconds.
- A bar inside each row: the detail pane has room for the breakdown, and a provider can use it too.
- CPU split by core type: macOS names the two groups Super (6 cores) and Performance (12), but the device tree's
  cluster types are M (12 cores) and P (6), so which core belongs to which group would be a guess.
- History graphs: charts come later in the agreed order.
- Raycast's Markdown in the detail: none of these items needs it; the text view planned for the translator covers
  long text.

## What exists today

Measured on this Mac (Apple M5 Pro, 48 GB, macOS 27.2.1) on 2026-12-21:

- `providers/system-info` runs `fastfetch --format json -s CPUUsage:Memory:Disk:Battery:Uptime` and `pmset -g batt`:
  0.24 s and 30 ms of CPU per run (`/usr/bin/time`, three runs).
- `host_processor_info` and `host_statistics64` together take 6 microseconds; the startup volume's capacity values
  take 14 ms (a Swift test program, 1000 and 100 runs).
- Memory: `fastfetch` reports 26.2 GB used. App memory (internal pages minus purgeable), wired and compressed add up
  to 24.4 GB, the sum Activity Monitor labels Memory Used (inferred; not compared on screen).
- Storage: `df` and `fastfetch` give 548.6 GB free. `volumeAvailableCapacityForImportantUsage` gives 566.7 GB, which
  includes space macOS can clear on its own.
- `hw.perflevel0` is Super with 6 cores, `hw.perflevel1` Performance with 12. The device tree gives logical CPUs
  0 to 11 cluster type M and 12 to 17 cluster type P.
- The battery is `AppleSmartBattery` in the I/O Registry with `CycleCount`; `IOPSCopyPowerSourcesInfo` gives the
  charge, the power source and the time estimates.
- Raycast's System Monitor (`raycast/extensions`, `extensions/system-monitor/src`, read 2026-12-22) is a `List` with
  `isShowingDetail`. Each item's `List.Item.Detail.Metadata` holds `Label`, `TagList` and `Separator` entries, and
  the selected item reads again every 1000 ms (`useInterval`).
- The panel shows the clipboard's preview right of a 330 pt list. The list is 44 pt per row plus 12, up to 364 pt.

## Decisions

1. Placement: "replace", to replacing the System info menu rather than adding an entry.
2. Layout: "maybe now is this time to start supporting custom layout for items? like what we looked at in
   raycast?", then "proceed".
3. Storage: "X/Y - Z available".
4. Order: "now", before the translator.
5. From the request: "primary use case is viewing available/occupied storage and current cpu/memory usage (ideally
   with near real time updates, like once a second if it's cheap)".

## Technical design

- `DetailBlock` in LauncherCore: `heading(text)`, `label(title, text)`, `meter(title, text, value)` with value from
  0 to 1, and `separator`. `ProviderItem` gets an optional `detail: [DetailBlock]`.
- Provider JSON: an item's `detail` is a list of objects with exactly one of `heading` (text), `label` (title, with
  `text`), `meter` (title, with `text` and `value`) or `separator` (`true`). Anything else fails like other provider
  errors, naming the place: `items[0].detail[2]: value must be a number from 0 to 1`.
- Panel: when a shown item has a detail, the list is 330 pt wide and the pane shows the selected item's blocks, or
  nothing for an item without one. The body is as tall as the list or the pane, whichever is taller, up to 364 pt.
  - The list is 400 pt wide beside a detail, so a title such as the storage one fits; the clipboard preview keeps
    330 pt.
  - Heading: small semibold muted text. Label: the title muted on the left, the text on the right. Meter: the title
    and the text on one line, a 6 pt bar under them, filled in the item's tone over the `selection` colour.
    Separator: a `line` rule.
- `"builtin": "system-info"` is a menu. `SystemReadings` in LauncherCore reads the counters and `SystemInfo.items`
  turns a reading into items; both are separate so the text can be tested with fixed numbers.
  - CPU share: the change in busy ticks (user, system, nice) over the change in all ticks since the previous
    reading, per core.
  - The launcher takes a CPU reading when the panel opens, and on each tick of the panel's existing one-second timer.
    Opening System info shows the share since that reading; if it is under 0.2 s old, CPU shows "Measuring" and
    the menu reads again 0.25 s later.
  - Storage is read when the menu opens and then every 10 s on a background queue.
  - Each reading replaces the items and keeps the selection. Enter copies the row's title, as before.
- Rows, with this Mac's figures:
  - `CPU 12%`, "Average of 18 cores, busiest at 38%". Detail: meters "All 18 cores" and "Busiest core"; labels
    Chip, Cores ("6 Super, 12 Performance"), Load average.
  - `Memory 24.4 GB of 48 GB`, "51% used". Detail: meters Used, Apps, Wired, Compressed; labels Cached files, Swap
    used, Pressure (Normal, Warning or Critical).
  - `Storage 428/995 GB - 567 GB available`, with no subtitle: the title fills the row. Used is total minus
    available. Detail: meter Used; labels Available, Free, macOS can clear (available minus free), Volume.
  - `Battery 63%`, "On battery, 9:33 remaining", only on a Mac with a battery. Status is Charging,
    Charged, On battery, or Plugged in, not charging; the time is left out while macOS is still estimating. Detail:
    meter Charge; labels Status, Time remaining (or Time to full), Cycles.
  - `Up 11 d 3 h`, "Since 2026-12-10 16:49". Detail: labels Booted, macOS, Chip, Memory.
  - Memory in GB of 2^30 bytes with one decimal; storage in GB of 10^9 bytes, whole, as Finder counts.
- `providers/system-info` and its recorded output are removed.

## Left to the implementer

Drawing details within the panel's tokens, type and function names, and the error text for a counter that can't be
read.

## Acceptance criteria

1. A provider item's `detail` loads with every block kind, and a malformed block fails naming its place. Test:
   `ProviderTests`.
2. `"builtin": "system-info"` loads as a menu. Test: `MenuFileTests`.
3. A fixed reading gives the rows and details above, with no battery row on a Mac without one. Test:
   `SystemInfoTests`.
4. The CPU share comes from two tick readings, per core and averaged. Test: `SystemInfoTests`.
5. Reading this Mac gives one tick entry per core, its physical memory as the total, and storage with available
   above 0 and below the total. Test: `SystemInfoTests`.
6. With System info open, the rows change every second and the launcher uses under 2% of one core averaged over
   10 s (1.5% measured: 0.5% reading, 1% drawing); with the panel hidden it uses no more than before. Checked with
   the off-screen harness, by hand.
7. By hand on this Mac, in the README checklist: System info shows the five rows updating every second without
   flicker, and the detail of the selected row on the right.

## Open questions

- `fastfetch` stays in the Brewfile; nothing else in the repository uses it. Recommended: remove it once the new menu
  has been used for a while.

## Out of scope

- Network, temperatures, fans and top processes, which Raycast's monitor also shows.
- Other volumes than the startup disk.
