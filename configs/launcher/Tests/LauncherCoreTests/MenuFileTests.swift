import Foundation
import Testing
@testable import LauncherCore

private func parse(_ text: String) throws -> MenuFile {
    try MenuFile.parse(data: Data(text.utf8), fileName: "menu.json")
}

private func failure(_ text: String) throws -> MenuFileError {
    try #require(throws: MenuFileError.self) { try parse(text) }
}

private func document(_ entries: String) -> String {
    "{ \"entries\": [\(entries)] }"
}

@Test func loadsJSON5WithCommentsAndKeepsOrder() throws {
    let menu = try parse("""
    {
      // hidden
      "hidden_apps": ["Claude Code URL Handler"],
      "app_aliases": { "Visual Studio Code": "code vscode", },
      "clipboard_ignored_apps": ["Passwords", "com.apple.keychainaccess"],
      "entries": [
        { "id": "apps", "label": "Apps", "icon": "square.grid.3x3", "builtin": "apps" },
        { "id": "clipboard", "label": "Clipboard", "builtin": "clipboard" },
        { "id": "yabai", "label": "yabai", "tone": "wm", "aliases": "tiling desktops" },
        /* an action */
        { "id": "yabai.balance", "label": "Balance windows", "keys": "shift alt 0",
          "run": "yabai -m space --balance", },
        { "id": "toggles", "label": "Toggles" },
        { "id": "toggles.awake", "label": "Keep awake", "run": "caffeinate", "checked": "pgrep -x caffeinate",
          "alt": { "label": "Show", "open": "/tmp" } },
        { "id": "windows", "label": "Windows", "provider": "windows", "important": true },
        { "id": "toggles.x", "label": "X", "run": "true" },
      ],
    }
    """)
    #expect(menu.hiddenApps == ["Claude Code URL Handler"])
    #expect(menu.appAliases == ["Visual Studio Code": "code vscode"])
    #expect(menu.clipboardIgnoredApps == ["Passwords", "com.apple.keychainaccess"])
    #expect(menu.entries.map(\.id) == ["apps", "clipboard", "yabai", "yabai.balance", "toggles", "toggles.awake", "windows", "toggles.x"])
    #expect(menu.entries.map(\.order) == Array(0..<8))

    let apps = menu.entries[0]
    #expect(apps.icon == "square.grid.3x3")
    #expect(apps.kind == .menu(.builtin(.apps)))
    #expect(apps.tone == "app")
    #expect(apps.depth == 0)

    let balance = menu.entries[3]
    #expect(balance.keys == ["shift", "alt", "0"])
    #expect(balance.tone == "wm")
    #expect(balance.depth == 1)
    #expect(balance.parentId == "yabai")
    #expect(balance.kind == .action(run: "yabai -m space --balance", checked: nil, alt: nil))

    let awake = menu.entries[5]
    #expect(awake.kind == .action(run: "caffeinate", checked: "pgrep -x caffeinate", alt: Action(kind: .open, value: "/tmp", label: "Show")))
    #expect(menu.entries[6].kind == .menu(.provider("windows")))
    #expect(menu.entries[6].isImportant)
    #expect(menu.entries[1].kind == .menu(.builtin(.clipboard)))

    #expect(menu.topLevel.map(\.id) == ["apps", "clipboard", "yabai", "toggles", "windows"])
    #expect(menu.children(of: "toggles").map(\.id) == ["toggles.awake", "toggles.x"])
}

@Test func missingLabelIsAnError() throws {
    let error = try failure(document(#"{ "id": "a", "run": "true" }"#))
    #expect(error.description.contains("menu.json"))
    #expect(error.description.contains("\"a\""))
    #expect(error.description.contains("label is required"))
}

@Test func unknownParentIsAnError() throws {
    let error = try failure(document(#"{ "id": "a.b", "label": "B", "run": "true" }"#))
    #expect(error.description.contains("menu.json"))
    #expect(error.description.contains("parent \"a\" doesn't exist"))
}

@Test func parentAfterChildIsAnError() throws {
    let error = try failure(document("""
    { "id": "a.b", "label": "B", "run": "true" },
    { "id": "a", "label": "A", "builtin": "apps" }
    """))
    #expect(error.description.contains("menu.json"))
    #expect(error.description.contains("parent \"a\" must come before"))
}

@Test func duplicateIdIsAnError() throws {
    let error = try failure(document("""
    { "id": "a", "label": "A", "run": "true" },
    { "id": "a", "label": "A again", "run": "true" }
    """))
    #expect(error.description.contains("menu.json"))
    #expect(error.description.contains("duplicate id"))
}

@Test func entryThatIsNeitherMenuNorActionIsAnError() throws {
    let error = try failure(document(#"{ "id": "a", "label": "A" }"#))
    #expect(error.description.contains("menu.json"))
    #expect(error.description.contains("neither a menu nor an action"))
}

@Test func entryThatIsBothMenuAndActionIsAnError() throws {
    let error = try failure(document("""
    { "id": "a", "label": "A", "run": "true" },
    { "id": "a.b", "label": "B", "run": "true" }
    """))
    #expect(error.description.contains("both a menu and an action"))
    let provider = try failure(document(#"{ "id": "a", "label": "A", "run": "true", "provider": "p" }"#))
    #expect(provider.description.contains("both a menu and an action"))
}

@Test func queryFlagLoadsOnProviderEntriesOnly() throws {
    let menu = try parse(document("""
    { "id": "files", "label": "Files", "provider": "files", "query": true },
    { "id": "plain", "label": "Plain", "provider": "plain", "query": false },
    { "id": "other", "label": "Other", "provider": "other" }
    """))
    #expect(menu.entries.map(\.isQuery) == [true, false, false])
    for entry in [
        #"{ "id": "a", "label": "A", "run": "true", "query": true }"#,
        #"{ "id": "a", "label": "A", "builtin": "apps", "query": true }"#,
        #"{ "id": "a", "label": "A", "provider": "p", "query": "yes" }"#,
        #"{ "id": "a", "label": "A", "provider": "p", "query": 1 }"#,
    ] {
        #expect(try failure(document(entry)).description.contains("query"))
    }
    let parent = try failure(document("""
    { "id": "a", "label": "A", "query": true },
    { "id": "a.b", "label": "B", "run": "true" }
    """))
    #expect(parent.description.contains("query"))
}

@Test func colorPickerBuiltinIsAnAction() throws {
    let menu = try parse(document(#"{ "id": "color", "label": "Pick a colour", "icon": "eyedropper", "builtin": "color-picker" }"#))
    #expect(menu.entries[0].kind == .builtinAction(.colorPicker))
    let withRun = try failure(document(#"{ "id": "a", "label": "A", "builtin": "color-picker", "run": "true" }"#))
    #expect(withRun.description.contains("both a menu and an action"))
    let unknown = try failure(document(#"{ "id": "a", "label": "A", "builtin": "nothing" }"#))
    #expect(unknown.description.contains("apps, clipboard, system-info or color-picker"))
}

@Test func systemInfoIsABuiltinMenu() throws {
    let menu = try parse(document(#"{ "id": "info", "label": "System info", "builtin": "system-info" }"#))
    #expect(menu.entries[0].kind == .menu(.builtin(.systemInfo)))
}

@Test func malformedJSONReportsFileLineAndReason() throws {
    let error = try failure("{\n  // comment\n  \"entries\": [\n    { \"id\" \"a\" }\n  ]\n}")
    #expect(error.file == "menu.json")
    #expect(error.line == 4)
    #expect(error.description.hasPrefix("menu.json:4: "))
}

@Test(arguments: [
    (#"{ "id": "a", "label": "A", "run": "true", "tone": "purple" }"#, "tone"),
    (#"{ "id": "a", "label": "A", "run": "true", "important": "yes" }"#, "important"),
    (#"{ "id": "a", "label": "A", "run": 5 }"#, "run"),
    (#"{ "id": "a", "label": "A", "builtin": "nothing" }"#, "builtin"),
    (#"{ "id": "a", "label": "A", "run": "true", "checked": 1 }"#, "checked"),
    (#"{ "id": "a", "label": "A", "provider": "p", "checked": "true" }"#, "checked"),
    (#"{ "id": "a", "label": "A", "run": "true", "alt": { "label": "X" } }"#, "alt"),
    (#"{ "id": "a", "label": "A", "run": "true", "alt": { "copy": "x", "open": "y" } }"#, "alt"),
    (#"{ "id": "", "label": "A", "run": "true" }"#, "id"),
    (#"{ "id": "a..b", "label": "A", "run": "true" }"#, "id"),
    (#"{ "label": "A", "run": "true" }"#, "id"),
    (#"{ "id": "a", "label": "", "run": "true" }"#, "label"),
    (#"{ "id": "a", "label": "A", "run": "true", "keys": ["x"] }"#, "keys"),
])
func invalidFieldNamesTheField(entry: String, field: String) throws {
    let error = try failure(document(entry))
    #expect(error.description.contains(field))
}

@Test func topLevelShapeIsValidated() throws {
    #expect(try failure("[]").description.contains("object"))
    #expect(try failure("{}").description.contains("entries"))
    #expect(try failure(#"{ "entries": [], "hidden_apps": "x" }"#).description.contains("hidden_apps"))
    #expect(try failure(#"{ "entries": [], "app_aliases": { "a": 1 } }"#).description.contains("app_aliases"))
    #expect(try failure(#"{ "entries": [], "clipboard_ignored_apps": "x" }"#).description.contains("clipboard_ignored_apps"))
}

@Test func loadsFromAFileAndNamesItInErrors() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("menu.json")
    try Data(document(#"{ "id": "a", "label": "A", "run": "true" }"#).utf8).write(to: file)
    #expect(try MenuFile.load(from: file).entries.count == 1)

    try Data(document(#"{ "id": "a" }"#).utf8).write(to: file)
    let error = try #require(throws: MenuFileError.self) { try MenuFile.load(from: file) }
    #expect(error.description.contains(file.path))

    let missing = try #require(throws: MenuFileError.self) { try MenuFile.load(from: directory.appendingPathComponent("nope.json")) }
    #expect(missing.description.contains("nope.json"))
}

@Test func theMenuFileOfThisRepositoryLoads() throws {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("menu.json")
    let menu = try MenuFile.load(from: url)
    #expect(!menu.entries.isEmpty)
}
