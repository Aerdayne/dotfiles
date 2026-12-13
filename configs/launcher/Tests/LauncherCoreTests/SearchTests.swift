import Foundation
import Testing
@testable import LauncherCore

private let menuText = """
{
  "entries": [
    { "id": "apps", "label": "Apps", "builtin": "apps" },
    { "id": "yabai", "label": "yabai", "tone": "wm", "aliases": "tiling desktops" },
    { "id": "yabai.balance", "label": "Balance windows", "run": "true" },
    { "id": "yabai.new-desktop", "label": "Move window to a new desktop", "run": "true" },
    { "id": "yabai.close-desktop", "label": "Close desktop", "run": "true" },
    { "id": "yabai.fresh-desktop", "label": "Replace desktop with a fresh one", "aliases": "notch bar",
      "description": "removes the black bar stuck under the menu bar", "run": "true" },
    { "id": "toggles", "label": "Toggles" },
    { "id": "toggles.hidden-files", "label": "Hidden files in Finder", "run": "true", "checked": "true" },
    { "id": "toggles.battery", "label": "Show battery percentage", "run": "true", "checked": "true" },
    { "id": "system", "label": "System" },
    { "id": "system.sleep", "label": "Sleep", "important": true, "run": "true" },
    { "id": "system.sleep-now", "label": "Sleep now", "run": "true" },
  ]
}
"""

private let menu = try! MenuFile.parse(data: Data(menuText.utf8), fileName: "menu.json")

private let apps = ["Battle.net", "Desk View", "Find My", "Finder", "Notes", "Visual Studio Code"].enumerated().map { index, label in
    AppEntry(label: label, bundleIdentifier: nil, url: URL(fileURLWithPath: "/Applications/\(label).app"), detail: "Applications", aliases: label == "Visual Studio Code" ? "code vscode" : "")
}

private func labels(_ query: String) -> [String] {
    let candidates = menu.topLevelSearchCandidates(apps: apps, settings: [])
    return Search.rank(candidates, query: query).map { candidates[$0.index].label }
}

@Test func battGivesBattleNetFirst() {
    #expect(labels("batt") == ["Battle.net", "Show battery percentage"])
}

@Test func deskGivesDeskViewThenDesktopActionsInFileOrder() {
    #expect(labels("desk") == [
        "Desk View",
        "Move window to a new desktop",
        "Close desktop",
        "Replace desktop with a fresh one",
        "yabai",
    ])
}

@Test func finGivesAppsBeforeTheToggle() {
    #expect(labels("fin") == ["Find My", "Finder", "Hidden files in Finder"])
}

@Test func aliasAndDescriptionWordFindTheEntry() {
    #expect(labels("notch") == ["Replace desktop with a fresh one"])
    #expect(labels("black") == ["Replace desktop with a fresh one"])
    #expect(labels("blac") == [])
    #expect(labels("black bar") == ["Replace desktop with a fresh one"])
}

@Test func leafOfIdAndAppAliasesAreSearched() {
    #expect(labels("fresh desktop") == ["Replace desktop with a fresh one"])
    #expect(labels("vscode") == ["Visual Studio Code"])
}

@Test func equalLabelAndImportanceOrderTheResults() {
    #expect(labels("sleep") == ["Sleep", "Sleep now"])
    #expect(labels("yabai") == ["yabai"])
    #expect(labels("system") == ["System"])
}

@Test func topLevelEntryWithEqualLabelScoresTwoSoDeeperEqualLabelComesFirst() {
    let candidates = [
        SearchCandidate(kind: .other, label: "Windows", depth: 1, order: 0),
        SearchCandidate(kind: .menu, label: "Windows", depth: 0, order: 1, isTopLevel: true),
    ]
    #expect(Search.rank(candidates, query: "windows").map(\.index) == [0, 1])
}

@Test func appWithWholeWordLabelScoresZero() {
    let candidates = [
        SearchCandidate(kind: .other, label: "Studio", depth: 1, order: 0),
        SearchCandidate(kind: .app, label: "Visual Studio Code", depth: 1, order: 1),
        SearchCandidate(kind: .app, label: "Studios", depth: 1, order: 2),
    ]
    #expect(Search.rank(candidates, query: "studio").map(\.index) == [1, 0, 2])
}

@Test func appWithLabelWordPrefixBeatsContainedMatch() {
    let candidates = [
        SearchCandidate(kind: .other, label: "Dark mode", depth: 1, order: 0),
        SearchCandidate(kind: .app, label: "Mac Dark Room", depth: 1, order: 1),
        SearchCandidate(kind: .other, label: "Darker", depth: 1, order: 2),
    ]
    #expect(Search.rank(candidates, query: "dar").map(\.index) == [1, 0, 2])
}

@Test func menusRankBeforeActionsOfTheSameScore() {
    let candidates = [
        SearchCandidate(kind: .other, label: "Chrome tabs", depth: 1, order: 0),
        SearchCandidate(kind: .menu, label: "Chrome", depth: 1, order: 1),
        SearchCandidate(kind: .other, label: "Chrome history", depth: 1, order: 2),
    ]
    #expect(Search.rank(candidates, query: "chrome").map(\.index) == [1, 0, 2])
}

@Test func subtitleIsPartOfTheNameText() {
    let candidates = [SearchCandidate(kind: .other, label: "Add launcher", subtitle: "dotfiles #16", depth: 2, order: 0)]
    #expect(Search.rank(candidates, query: "dotfiles").map(\.index) == [0])
    #expect(Search.rank(candidates, query: "dotfiles 16").map(\.index) == [0])
}

@Test func everyWordMustMatch() {
    #expect(labels("desk zzz") == [])
}

@Test func resultsAreLimitedToSixty() {
    let candidates = (0..<100).map { SearchCandidate(kind: .other, label: "Item \($0)", depth: 1, order: $0) }
    let hits = Search.rank(candidates, query: "item")
    #expect(hits.count == 60)
    #expect(hits.map(\.index) == Array(0..<60))
}

@Test func highlightCoversEachWordOfTheQueryInTheLabel() throws {
    let candidates = menu.topLevelSearchCandidates(apps: apps, settings: [])
    let hits = Search.rank(candidates, query: "DESK view")
    let hit = try #require(hits.first)
    #expect(candidates[hit.index].label == "Desk View")
    #expect(hit.labelRanges.map { String("Desk View"[$0]) } == ["Desk", "View"])

    let aliasHit = try #require(Search.rank(candidates, query: "notch").first)
    #expect(aliasHit.labelRanges.isEmpty)

    let freshHit = try #require(Search.rank(candidates, query: "notch fresh").first)
    #expect(freshHit.labelRanges.map { String("Replace desktop with a fresh one"[$0]) } == ["fresh"])

    let deskHits = Search.rank(candidates, query: "desk")
    let movement = try #require(deskHits.first { candidates[$0.index].label.hasPrefix("Move") })
    #expect(movement.labelRanges.map { String("Move window to a new desktop"[$0]) } == ["desk"])
}

@Test func candidatesCoverEntriesThenAppsInOrder() {
    let candidates = menu.topLevelSearchCandidates(apps: apps, settings: [])
    #expect(candidates.count == menu.entries.count + apps.count)
    #expect(candidates.prefix(menu.entries.count).map(\.label) == menu.entries.map(\.label))
    #expect(candidates.suffix(apps.count).map(\.label) == apps.map(\.label))
    #expect(candidates[0].isTopLevel)
    #expect(!candidates[2].isTopLevel)
    let childCandidates = menu.childSearchCandidates(of: "toggles")
    #expect(childCandidates.map(\.label) == ["Hidden files in Finder", "Show battery percentage"])
}

@Test func emptyQueryHasNoHits() {
    #expect(labels("   ").isEmpty)
}

@Test func settingsRankAfterAppsAndTopLevelEntriesWithTheSameName() throws {
    let soundMenu = try MenuFile.parse(data: Data("""
    { "entries": [ { "id": "sound", "label": "Sound", "run": "true" } ] }
    """.utf8), fileName: "menu.json")
    let soundApps = [AppEntry(label: "Sound", bundleIdentifier: nil, url: URL(fileURLWithPath: "/Applications/Sound.app"), detail: "Applications", aliases: "")]
    let icon = SettingIcon.file(URL(fileURLWithPath: "/Sound.appex"))
    let settings = [
        SettingEntry(label: "Sound", pane: "Sound", paneIdentifier: "com.apple.Sound-Settings.extension", words: "", isPane: true, anchor: nil, icon: icon),
        SettingEntry(label: "Sound output", pane: "Sound", paneIdentifier: "com.apple.Sound-Settings.extension", words: "speakers Sound", isPane: false, anchor: "output", icon: icon),
        SettingEntry(label: "Sound volume", pane: "Sound", paneIdentifier: "com.apple.Sound-Settings.extension", words: "audio  louder Sound", isPane: false, anchor: "volume", icon: icon),
    ]
    let candidates = soundMenu.topLevelSearchCandidates(apps: soundApps, settings: settings)
    #expect(candidates.count == 5)
    let sound = Search.rank(candidates, query: "sound").map { candidates[$0.index] }
    #expect(sound.map(\.label) == ["Sound", "Sound", "Sound", "Sound output", "Sound volume"])
    #expect(sound.map(\.kind) == [.app, .other, .other, .option, .option])
    #expect(sound.map(\.depth) == [1, 0, 1, 1, 1])
    #expect(sound.map(\.isTopLevel) == [false, true, true, true, true])
    let louder = Search.rank(candidates, query: "louder").map { candidates[$0.index].label }
    #expect(louder == ["Sound volume"])
}

@Test func settingsPanesComeBeforeOptions() throws {
    let displayMenu = try MenuFile.parse(data: Data("""
    { "entries": [ { "id": "dim", "label": "Dim the screen", "description": "lowers the display brightness", "run": "true" } ] }
    """.utf8), fileName: "menu.json")
    let icon = SettingIcon.file(URL(fileURLWithPath: "/Pane.appex"))
    let settings = [
        SettingEntry(label: "Accessibility", pane: "Accessibility", paneIdentifier: "accessibility", words: "", isPane: true, anchor: nil, icon: icon),
        SettingEntry(label: "Display", pane: "Accessibility", paneIdentifier: "accessibility", words: "Accessibility", isPane: false, anchor: "display", icon: icon),
        SettingEntry(label: "Displays", pane: "Displays", paneIdentifier: "displays", words: "", isPane: true, anchor: nil, icon: icon),
        SettingEntry(label: "Display Brightness", pane: "Displays", paneIdentifier: "displays", words: "Displays", isPane: false, anchor: "brightness", icon: icon),
    ]
    let candidates = displayMenu.topLevelSearchCandidates(apps: [], settings: settings)
    let display = Search.rank(candidates, query: "display").map { candidates[$0.index].label }
    #expect(display == ["Displays", "Dim the screen", "Display", "Display Brightness"])
}

private func setting(_ label: String, in pane: String, words: String = "") -> SettingEntry {
    SettingEntry(
        label: label, pane: pane, paneIdentifier: pane, words: words, isPane: label == pane, anchor: label == pane ? nil : label,
        icon: .file(URL(fileURLWithPath: "/\(pane).appex"))
    )
}

@Test func settingsMatchWithAndWithoutHyphens() throws {
    let settings = [
        setting("Network", in: "Network"), setting("MAC address", in: "Network", words: "Wi-Fi hardware Network"),
        setting("Wi-Fi", in: "Wi-Fi"), setting("Auto-Hide", in: "Desktop"),
    ]
    let candidates = try MenuFile.parse(data: Data("{ \"entries\": [] }".utf8), fileName: "menu.json").topLevelSearchCandidates(apps: [], settings: settings)
    func labels(_ query: String) -> [String] { Search.rank(candidates, query: query).map { candidates[$0.index].label } }
    #expect(labels("wifi") == ["Wi-Fi", "MAC address"])
    #expect(labels("wif") == ["Wi-Fi"])
    #expect(labels("wi-fi") == ["Wi-Fi", "MAC address"])
    #expect(labels("autohide") == ["Auto-Hide"])
}

@Test func matchingOptionsAreGroupedByPane() throws {
    let displayMenu = try MenuFile.parse(data: Data("""
    { "entries": [ { "id": "dim", "label": "Dim the display", "run": "true" } ] }
    """.utf8), fileName: "menu.json")
    let settings = [
        setting("Accessibility", in: "Accessibility"), setting("Display", in: "Accessibility"), setting("Display contrast", in: "Accessibility"),
        setting("Displays", in: "Displays"), setting("Display Brightness", in: "Displays", words: "Displays"), setting("Display Presets", in: "Displays"),
        setting("Night Shift", in: "Displays"),
        setting("Lock Screen", in: "Lock Screen"), setting("Turn display off", in: "Lock Screen"),
    ]
    let candidates = displayMenu.topLevelSearchCandidates(apps: [], settings: settings)
    func grouped(_ query: String) -> [String] {
        SettingsIndex.grouped(Search.rank(candidates, query: query), settings: settings, offset: 1).map { row in
            ([candidates[row.hit.index].label] + row.options.map(\.label)).joined(separator: " | ")
        }
    }
    #expect(grouped("display") == [
        "Displays | Display Brightness | Display Presets",
        "Dim the display",
        "Accessibility | Display | Display contrast",
        "Turn display off",
    ])
    #expect(grouped("night") == ["Night Shift"])
    #expect(grouped("displays") == ["Displays", "Display Brightness"])
}

@Test func aPaneWithTwoNamesIsOneGroup() throws {
    var rows = [setting("Energy", in: "Energy"), setting("Battery", in: "Battery"), setting("Battery Health", in: "Battery"), setting("Low battery alert", in: "Battery")]
    for index in rows.indices { rows[index].paneIdentifier = "power" }
    let candidates = try MenuFile.parse(data: Data("{ \"entries\": [] }".utf8), fileName: "menu.json").topLevelSearchCandidates(apps: [], settings: rows)
    for (query, label, count) in [("battery", "Battery", 2), ("e", "Energy", 2), ("alert", "Low battery alert", 0)] {
        let row = try #require(SettingsIndex.grouped(Search.rank(candidates, query: query), settings: rows, offset: 0).first)
        #expect(candidates[row.hit.index].label == label)
        #expect(row.options.count == count)
    }
    #expect(SettingsIndex.grouped(Search.rank(candidates, query: "e"), settings: rows, offset: 0).count == 1)
}
