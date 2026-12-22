import Foundation
import Testing
@testable import LauncherCore

private func parse(_ text: String) throws -> ProviderOutput {
    try Provider.parse(Data(text.utf8))
}

private func parseFailure(_ text: String) throws -> ProviderParseError {
    try #require(throws: ProviderParseError.self) { try parse(text) }
}

private let baseEnvironment = ["PATH": "/usr/bin:/bin"]

private func makeScript(_ body: String, name: String = "sample") throws -> (url: URL, cleanup: () -> Void) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(name)
    try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return (url, { try? FileManager.default.removeItem(at: folder) })
}

private func runFailure(_ body: String, timeout: TimeInterval = 5, environment: [String: String] = baseEnvironment) throws -> ProviderFailure {
    let script = try makeScript(body)
    defer { script.cleanup() }
    return try #require(throws: ProviderFailure.self) {
        try Provider.run(executable: script.url, environment: environment, timeout: timeout)
    }
}

@Test func parsesEveryActionKindWithDefaultLabels() throws {
    let output = try parse("""
    { "items": [
      { "title": "A", "run": "echo a" },
      { "title": "B", "open": "https://example.com" },
      { "title": "C", "copy": "text" },
      { "title": "D", "paste": "text" }
    ] }
    """)
    #expect(output.items.map(\.action) == [
        .action(Action(kind: .run, value: "echo a", label: "Run")),
        .action(Action(kind: .open, value: "https://example.com", label: "Open")),
        .action(Action(kind: .copy, value: "text", label: "Copy")),
        .action(Action(kind: .paste, value: "text", label: "Paste")),
    ])
    #expect(output.cacheSeconds == 0)
    #expect(output.items.allSatisfy { $0.alt == nil && $0.subtitle == nil && $0.icon == nil && $0.tone == nil })
}

@Test func parsesTheSpecExample() throws {
    let output = try parse("""
    { "items": [ {
      "title": "Add launcher", "subtitle": "dotfiles #16", "icon": "app:Google Chrome", "tone": "app",
      "open": "https://github.com/example/dotfiles/pull/16", "label": "Open in Chrome",
      "alt": { "label": "Copy link", "copy": "https://github.com/example/dotfiles/pull/16" }
    } ], "cache": 60 }
    """)
    #expect(output.cacheSeconds == 60)
    let item = try #require(output.items.first)
    #expect(item.title == "Add launcher")
    #expect(item.subtitle == "dotfiles #16")
    #expect(item.icon == "app:Google Chrome")
    #expect(item.tone == "app")
    #expect(item.action == .action(Action(kind: .open, value: "https://github.com/example/dotfiles/pull/16", label: "Open in Chrome")))
    #expect(item.alt == Action(kind: .copy, value: "https://github.com/example/dotfiles/pull/16", label: "Copy link"))
}

@Test func parsesItemsThatOpenAMenu() throws {
    let output = try parse("""
    { "items": [
      { "title": "Documents", "provider": "folder", "arguments": ["/Users/example/Documents"], "label": "Browse" },
      { "title": "Everything", "provider": "files" }
    ] }
    """)
    #expect(output.items.map(\.action) == [
        .menu(ProviderMenu(provider: "folder", arguments: ["/Users/example/Documents"], label: "Browse")),
        .menu(ProviderMenu(provider: "files", arguments: [], label: "Open")),
    ])
    let withAlt = try parse(#"{ "items": [ { "title": "A", "provider": "p", "alt": { "open": "/tmp" } } ] }"#)
    #expect(withAlt.items[0].alt == Action(kind: .open, value: "/tmp", label: "Open"))
}

@Test(arguments: [
    (#"{ "items": [ { "title": "A", "provider": "p", "run": "x" } ] }"#, "items[0]: provider can't be combined with run, open, copy or paste"),
    (#"{ "items": [ { "title": "A", "provider": "p", "paste": "x" } ] }"#, "provider can't be combined"),
    (#"{ "items": [ { "title": "A", "run": "x", "arguments": ["a"] } ] }"#, "items[0]: arguments need provider"),
    (#"{ "items": [ { "title": "A", "provider": "p", "arguments": "a" } ] }"#, "items[0]: arguments must be a list of strings"),
    (#"{ "items": [ { "title": "A", "provider": "p", "arguments": ["a", 1] } ] }"#, "arguments must be a list of strings"),
    (#"{ "items": [ { "title": "A", "provider": 5 } ] }"#, "items[0]: provider must be a string"),
    (#"{ "items": [ { "title": "A", "provider": "../p" } ] }"#, "items[0]: provider must be a name"),
    (#"{ "items": [ { "title": "A", "provider": "p", "label": "" } ] }"#, "label must be"),
])
func menuItemErrorsSayWhatIsWrong(text: String, expected: String) throws {
    #expect(try parseFailure(text).reason.contains(expected))
}

@Test func providerReceivesItsArguments() throws {
    let script = try makeScript(#"printf '{ "items": [ { "title": "%s", "subtitle": "%s", "copy": "x" } ] }' "$1" "$#""#)
    defer { script.cleanup() }
    let output = try Provider.run(executable: script.url, arguments: ["two words", "second"], environment: baseEnvironment, timeout: 5)
    #expect(output.items.map(\.title) == ["two words"])
    #expect(output.items.map(\.subtitle) == ["2"])
}

@Test func altWithoutLabelGetsTheDefaultLabel() throws {
    let output = try parse(#"{ "items": [ { "title": "A", "run": "x", "alt": { "paste": "y" } } ] }"#)
    #expect(output.items[0].alt == Action(kind: .paste, value: "y", label: "Paste"))
}

@Test(arguments: [
    (#"{ "items": [ { "title": "A" } ] }"#, "items[0]: needs exactly one of run, open, copy, paste, found 0"),
    (#"{ "items": [ { "title": "A", "run": "x", "open": "y" } ] }"#, "found 2"),
    (#"{ "items": [ { "title": "A", "run": "x", "alt": {} } ] }"#, "items[0]: alt needs exactly one"),
    (#"{ "items": [ { "title": "A", "run": "x", "alt": { "copy": "a", "open": "b" } } ] }"#, "items[0]: alt needs exactly one"),
    (#"{ "items": [ { "run": "x" } ] }"#, "items[0]: title is required"),
    (#"{ "items": [ { "title": "A", "run": 5 } ] }"#, "run must be a string"),
    (#"{ "items": [ { "title": "A", "run": "x", "label": 5 } ] }"#, "label must be"),
    (#"{ "items": [ { "title": "A", "run": "x", "subtitle": 5 } ] }"#, "subtitle must be a string"),
    (#"{ "items": [ { "title": "A", "run": "x", "alt": "no" } ] }"#, "alt must be an object"),
    (#"{ "items": [ { "title": "A", "run": "x" }, { "title": "B" } ] }"#, "items[1]"),
    (#"{ "items": [], "cache": -1 }"#, "cache"),
    (#"{ "items": [], "cache": "60" }"#, "cache"),
    (#"{ "cache": 1 }"#, "items is required"),
    (#"{ "items": {} }"#, "items must be a list"),
    (#"[]"#, "top level"),
    (#"{ not json"#, "not valid JSON"),
    ("", "not valid JSON"),
])
func parseErrorsSayWhatIsWrong(text: String, expected: String) throws {
    #expect(try parseFailure(text).reason.contains(expected))
}

@Test func runsAScriptWithTheGivenEnvironmentAndFolder() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let script = try makeScript("""
    printf '{ "items": [ { "title": "%s", "subtitle": "%s", "copy": "x" } ], "cache": 30 }' "$LAUNCHER_TEST" "$(pwd -P)"
    """)
    defer { script.cleanup() }
    let output = try Provider.run(
        executable: script.url,
        environment: baseEnvironment.merging(["LAUNCHER_TEST": "from environment"]) { $1 },
        workingDirectory: folder,
        timeout: 5
    )
    #expect(output.items.map(\.title) == ["from environment"])
    #expect(output.items.first?.subtitle?.hasSuffix("/\(folder.lastPathComponent)") == true)
    #expect(output.cacheSeconds == 30)
}

@Test func scriptSeesOnlyTheGivenEnvironment() throws {
    let script = try makeScript(#"printf '{ "items": [ { "title": "%s", "copy": "x" } ] }' "${HOME:-unset}""#)
    defer { script.cleanup() }
    let output = try Provider.run(executable: script.url, environment: baseEnvironment, timeout: 5)
    #expect(output.items.map(\.title) == ["unset"])
}

@Test func nonZeroExitReportsStatusAndLastStderrLine() throws {
    let failure = try runFailure("echo first >&2\necho 'last line' >&2\nexit 3")
    #expect(failure == .exited(name: "sample", status: 3, lastErrorLine: "last line"))
    #expect(failure.description == "sample exited with status 3: last line")
}

@Test func nonZeroExitWithoutStderrStillReportsTheStatus() throws {
    let failure = try runFailure("exit 4")
    #expect(failure.description == "sample exited with status 4")
}

@Test func slowScriptIsStoppedAfterTheTimeout() throws {
    let started = Date()
    let failure = try runFailure("exec sleep 30", timeout: 0.5)
    #expect(failure == .timedOut(name: "sample", seconds: 0.5))
    #expect(failure.description.hasPrefix("sample didn't finish within 0.5 s"))
    #expect(Date().timeIntervalSince(started) < 5)
}

@Test func unreadableOutputReportsTheParseError() throws {
    let failure = try runFailure("echo 'not json'")
    guard case .unreadableOutput(let name, let reason) = failure else {
        Issue.record("expected unreadableOutput, got \(failure)")
        return
    }
    #expect(name == "sample")
    #expect(reason.contains("not valid JSON"))
    #expect(failure.description.hasPrefix("sample printed output that can't be read: "))
}

@Test func itemWithTwoActionsFromAScriptIsReported() throws {
    let failure = try runFailure(#"echo '{ "items": [ { "title": "A", "run": "x", "copy": "y" } ] }'"#)
    #expect(failure.description.contains("items[0]: needs exactly one of run, open, copy, paste, found 2"))
}

@Test func missingExecutableIsReported() throws {
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/absent")
    let failure = try #require(throws: ProviderFailure.self) {
        try Provider.run(executable: missing, environment: baseEnvironment, timeout: 5)
    }
    #expect(failure.description.hasPrefix("absent couldn't start: "))
}

private let fixturesURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Fixtures/providers")

@Test func everyRecordedProviderOutputParses() throws {
    let files = try #require(
        try? FileManager.default.contentsOfDirectory(at: fixturesURL, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
    )
    try #require(!files.isEmpty, "no recorded provider outputs in \(fixturesURL.path)")
    for file in files {
        let output = try Provider.parse(Data(contentsOf: file))
        #expect(!output.items.isEmpty, "\(file.lastPathComponent) has no items")
    }
}

@Test func itemDetailLoadsEveryBlockKind() throws {
    let output = try parse("""
    { "items": [ { "title": "Disk", "copy": "Disk", "detail": [
      { "heading": "Startup disk" },
      { "label": "Used", "text": "428 GB" },
      { "meter": "Used", "text": "43%", "value": 0.43 },
      { "separator": true }
    ] }, { "title": "Plain", "copy": "Plain" } ] }
    """)
    #expect(output.items[0].detail == [.heading("Startup disk"), .label(title: "Used", text: "428 GB"), .meter(title: "Used", text: "43%", value: 0.43), .separator])
    #expect(output.items[1].detail == nil)
}

@Test func malformedDetailNamesItsPlace() throws {
    func reason(_ detail: String) throws -> String {
        try parseFailure(#"{ "items": [ { "title": "A", "copy": "a", "detail": \#(detail) } ] }"#).reason
    }
    #expect(try reason(#"{ "label": "Used" }"#) == "items[0]: detail must be a list of objects")
    #expect(try reason(#"[ { "meter": "Used", "text": "x", "value": 1.5 } ]"#) == "items[0].detail[0]: value must be a number from 0 to 1")
    #expect(try reason(#"[ { "separator": true }, { "label": "Used" } ]"#) == "items[0].detail[1]: label needs text")
    #expect(try reason(#"[ { "heading": "A", "separator": true } ]"#) == "items[0].detail[0]: needs exactly one of heading, label, meter or separator")
    #expect(try reason(#"[ { "separator": false } ]"#) == "items[0].detail[0]: separator must be true")
    #expect(try reason(#"[ { "heading": 3 } ]"#) == "items[0].detail[0]: heading must be a string")
}
