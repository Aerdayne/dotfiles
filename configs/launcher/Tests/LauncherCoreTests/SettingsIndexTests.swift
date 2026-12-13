import Foundation
import Testing
import UniformTypeIdentifiers
@testable import LauncherCore

private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

private struct Pane {
    var name: String
    var identifier: String
    var extensionPoint = "com.apple.Settings.extension.ui"
    var allowsScheme = true
    var displayName: String?
    var representations: [[String: Any]]?
    var searchTermsFileName: String?
    var searchTerms: [String: Any]?
    var strings: [String: String]?
}

private func makePane(_ pane: Pane, in folder: URL) throws {
    let contents = folder.appendingPathComponent("\(pane.name).appex/Contents")
    let resources = contents.appendingPathComponent("Resources/en.lproj")
    try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
    var attributes: [String: Any] = ["allowsXAppleSystemPreferencesURLScheme": pane.allowsScheme]
    if let representations = pane.representations { attributes["representations"] = representations }
    if let fileName = pane.searchTermsFileName { attributes["searchTermsFileName"] = fileName }
    var info: [String: Any] = [
        "CFBundleIdentifier": pane.identifier,
        "EXAppExtensionAttributes": [
            "EXExtensionPointIdentifier": pane.extensionPoint,
            "SettingsExtensionAttributes": attributes,
        ] as [String: Any],
    ]
    if let displayName = pane.displayName { info["CFBundleDisplayName"] = displayName }
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        .write(to: contents.appendingPathComponent("Info.plist"))
    if let fileName = pane.searchTermsFileName, let terms = pane.searchTerms {
        try PropertyListSerialization.data(fromPropertyList: terms, format: .xml, options: 0)
            .write(to: resources.appendingPathComponent("\(fileName).searchTerms"))
    }
    if let strings = pane.strings {
        try PropertyListSerialization.data(fromPropertyList: strings, format: .xml, options: 0)
            .write(to: resources.appendingPathComponent("Localizable.strings"))
    }
}

private func option(_ title: String, index: String? = nil) -> [String: Any] {
    var string: [String: Any] = ["title": title, "comments": "Localizable index words"]
    if let index { string["index"] = index }
    return string
}

private func terms(_ strings: [[String: Any]]) -> [String: Any] {
    ["localizableStrings": strings]
}

@Test func scanKeepsOnlySettingsExtensionsThatAllowTheUrlScheme() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(name: "Sound", identifier: "com.example.sound", displayName: "Sound"), in: folder)
    try makePane(Pane(name: "Home", identifier: "com.example.home", allowsScheme: false, displayName: "Home"), in: folder)
    try makePane(Pane(name: "Share", identifier: "com.example.share", extensionPoint: "com.apple.share-services", displayName: "Share"), in: folder)
    try FileManager.default.createDirectory(at: folder.appendingPathComponent("Plain.appex"), withIntermediateDirectories: true)
    try Data().write(to: folder.appendingPathComponent("readme.txt"))

    let entries = try SettingsIndex.scan(folder: folder)
    let sound = try #require(entries.first)
    #expect(entries.count == 1)
    #expect(sound == SettingEntry(label: "Sound", pane: "Sound", paneIdentifier: "com.example.sound", words: "", isPane: true, anchor: nil, icon: sound.icon))
    #expect(sound.url == "x-apple.systempreferences:com.example.sound")
}

@Test func paneIsNamedFromTheDisplayNameOrFromEachRepresentation() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(name: "Wallpaper", identifier: "com.example.wallpaper", displayName: "Wallpaper"), in: folder)
    try makePane(Pane(
        name: "PowerPreferences", identifier: "com.example.power", displayName: "PowerPreferences",
        representations: [
            ["predicate": "a", "sidebar-name": "ENERGY_TITLE"],
            ["predicate": "b", "sidebar-name": "BATTERY_TITLE"],
            ["predicate": "c", "sidebar-name": "BATTERY_TITLE"],
        ],
        strings: ["ENERGY_TITLE": "Energy", "BATTERY_TITLE": "Battery"]
    ), in: folder)

    let entries = try SettingsIndex.scan(folder: folder)
    #expect(entries.map(\.label) == ["Energy", "Battery", "Wallpaper"])
    #expect(entries.map(\.pane) == ["Energy or Battery", "Energy or Battery", "Wallpaper"])
    #expect(entries.map(\.paneIdentifier) == ["com.example.power", "com.example.power", "com.example.wallpaper"])
    #expect(entries.allSatisfy { $0.isPane })
}

@Test func optionsAreListedOnceWithIndexWordsAndPaneNames() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(
        name: "Sound", identifier: "com.example.sound", displayName: "Sound",
        searchTermsFileName: "Sound",
        searchTerms: [
            "volume": terms([option("Sound volume", index: "audio, hear, louder")]),
            "zagain": terms([option("Sound volume", index: "duplicate")]),
            "input": terms([option("Sound input")]),
            "empty": terms([]),
            "none": [:],
        ]
    ), in: folder)
    try makePane(Pane(name: "Alpha", identifier: "com.example.alpha", displayName: "Alpha", searchTermsFileName: "Missing"), in: folder)

    let entries = try SettingsIndex.scan(folder: folder)
    #expect(entries.map(\.label) == ["Alpha", "Sound", "Sound input", "Sound volume"])
    #expect(entries.map(\.isPane) == [true, true, false, false])
    let volume = try #require(entries.last)
    #expect(volume.pane == "Sound")
    #expect(volume.paneIdentifier == "com.example.sound")
    #expect(volume.words == "audio  hear  louder Sound")
    #expect(entries[2].words == " Sound")
}

@Test func optionWithoutTitleFailsNamingTheFileAndKey() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(
        name: "Sound", identifier: "com.example.sound", displayName: "Sound",
        searchTermsFileName: "Sound", searchTerms: ["volume": terms([["index": "audio"]])]
    ), in: folder)

    do {
        _ = try SettingsIndex.scan(folder: folder)
        Issue.record("expected an error")
    } catch let error as MenuFileError {
        #expect(error.file.hasSuffix("Sound.searchTerms"))
        #expect(error.reason.contains("volume"))
    }
}

@Test func paneWithoutAnyNameFailsNamingTheBundle() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(name: "Nameless", identifier: "com.example.nameless"), in: folder)

    do {
        _ = try SettingsIndex.scan(folder: folder)
        Issue.record("expected an error")
    } catch let error as MenuFileError {
        #expect(error.file.hasSuffix("Nameless.appex"))
    }
}

@Test func optionOpensItsPaneAtItsKey() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(
        name: "Network", identifier: "com.example.network", displayName: "Network",
        searchTermsFileName: "Network",
        searchTerms: [
            "VPN on Demand": terms([option("Connect on demand")]),
            "path=downtime": terms([option("Downtime")]),
            "output": terms([option("Output"), option("AirPlay")]),
        ]
    ), in: folder)

    let entries = try SettingsIndex.scan(folder: folder)
    #expect(entries.map(\.label) == ["Network", "AirPlay", "Connect on demand", "Downtime", "Output"])
    #expect(entries.map(\.anchor) == [nil, "output", "VPN on Demand", "path=downtime", "output"])
    #expect(entries.map(\.url) == [
        "x-apple.systempreferences:com.example.network",
        "x-apple.systempreferences:com.example.network?output",
        "x-apple.systempreferences:com.example.network?VPN%20on%20Demand",
        "x-apple.systempreferences:com.example.network?path=downtime",
        "x-apple.systempreferences:com.example.network?output",
    ])
}

@Test func iconsComeFromTheBundleTheRepresentationOrTheSidebar() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(
        name: "Sound", identifier: "com.example.sound", displayName: "Sound",
        searchTermsFileName: "Sound", searchTerms: ["volume": terms([option("Sound volume")])]
    ), in: folder)
    try makePane(Pane(
        name: "PowerPreferences", identifier: "com.example.power", displayName: "PowerPreferences",
        representations: [
            ["sidebar-name": "Energy", "sidebar-iconUTTypeIdentifier": "public.text"],
            ["sidebar-name": "Battery", "sidebar-iconUTTypeIdentifier": "public.image"],
        ],
        searchTermsFileName: "Power", searchTerms: ["health": terms([option("Battery Health")])]
    ), in: folder)
    try makePane(Pane(name: "Spotlight", identifier: "com.apple.Spotlight-Settings.extension", displayName: "Spotlight"), in: folder)

    let entries = try SettingsIndex.scan(folder: folder)
    let icons = Dictionary(uniqueKeysWithValues: entries.map { ($0.label, $0.icon) })
    for label in ["Sound", "Sound volume"] {
        guard case .file(let file)? = icons[label] else { Issue.record("\(label) has no file icon"); continue }
        #expect(file.lastPathComponent == "Sound.appex")
    }
    #expect(icons["Energy"] == .type(.text))
    #expect(icons["Battery"] == .type(.image))
    #expect(icons["Battery Health"] == .type(.image))
    #expect(icons["Spotlight"] == .type(try #require(UTType("com.apple.graphic-icon.search"))))
}

@Test func unknownIconTypeFailsNamingTheBundle() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(
        name: "Power", identifier: "com.example.power",
        representations: [["sidebar-name": "Battery", "sidebar-iconUTTypeIdentifier": "com.example.missing-icon"]]
    ), in: folder)

    do {
        _ = try SettingsIndex.scan(folder: folder)
        Issue.record("expected an error")
    } catch let error as MenuFileError {
        #expect(error.file.hasSuffix("Power.appex"))
        #expect(error.reason.contains("com.example.missing-icon"))
    }
}

@Test func paneNameHasAPlainHyphen() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makePane(Pane(name: "Wi-Fi", identifier: "com.example.wifi", displayName: "Wi\u{2011}Fi"), in: folder)

    #expect(try SettingsIndex.scan(folder: folder).map(\.label) == ["Wi-Fi"])
}
