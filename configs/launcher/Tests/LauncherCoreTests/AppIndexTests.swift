import Foundation
import Testing
@testable import LauncherCore

private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

@discardableResult
private func makeApp(_ name: String, in folder: URL, bundleIdentifier: String? = nil, withInfo: Bool = true) throws -> URL {
    let app = folder.appendingPathComponent("\(name).app")
    let contents = app.appendingPathComponent("Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    if withInfo {
        let plist: [String: Any] = ["CFBundleIdentifier": bundleIdentifier ?? "test.\(name.replacingOccurrences(of: " ", with: "-"))"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
    }
    return app
}

@Test func scansAppsWithLabelsDetailsAndBundleIdentifiers() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makeApp("Notes", in: folder, bundleIdentifier: "com.example.notes")
    try makeApp("Battle.net", in: folder)
    try FileManager.default.createDirectory(at: folder.appendingPathComponent("not an app"), withIntermediateDirectories: true)
    try Data().write(to: folder.appendingPathComponent("readme.txt"))

    let apps = try AppIndex.scan(sources: [.folder(folder, detail: "Applications", includeSubfolders: false)])
    #expect(apps.map(\.label) == ["Battle.net", "Notes"])
    #expect(apps.map(\.detail) == ["Applications", "Applications"])
    #expect(apps[1].bundleIdentifier == "com.example.notes")
    #expect(apps[1].url.lastPathComponent == "Notes.app")
}

@Test func subfolderDepthIsOneLevelOnlyWhenAsked() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makeApp("Top", in: folder)
    let vendor = folder.appendingPathComponent("Vendor")
    try FileManager.default.createDirectory(at: vendor, withIntermediateDirectories: true)
    try makeApp("Nested", in: vendor)
    let deeper = vendor.appendingPathComponent("More")
    try FileManager.default.createDirectory(at: deeper, withIntermediateDirectories: true)
    try makeApp("TooDeep", in: deeper)
    let bundle = try makeApp("Suite", in: folder)
    try makeApp("Inside", in: bundle.appendingPathComponent("Contents"))

    let flat = try AppIndex.scan(sources: [.folder(folder, detail: "Applications", includeSubfolders: false)])
    #expect(flat.map(\.label) == ["Suite", "Top"])
    let nested = try AppIndex.scan(sources: [.folder(folder, detail: "Applications", includeSubfolders: true)])
    #expect(nested.map(\.label) == ["Nested", "Suite", "Top"])
}

@Test func hiddenAppsAreRemovedByNameOrBundleIdentifier() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makeApp("Claude Code URL Handler", in: folder)
    try makeApp("Helper", in: folder, bundleIdentifier: "com.example.helper")
    try makeApp("Kept", in: folder)

    let apps = try AppIndex.scan(
        sources: [.folder(folder, detail: "Applications", includeSubfolders: false)],
        hiddenApps: ["Claude Code URL Handler", "com.example.helper"]
    )
    #expect(apps.map(\.label) == ["Kept"])
}

@Test func aliasesAreAttachedByLabel() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makeApp("Visual Studio Code", in: folder)
    try makeApp("Notes", in: folder)

    let apps = try AppIndex.scan(
        sources: [.folder(folder, detail: "Applications", includeSubfolders: false)],
        aliases: ["Visual Studio Code": "code vscode"]
    )
    #expect(apps.map(\.aliases) == ["", "code vscode"])
}

@Test func bundleSourceAddsOneAppAndMissingFoldersAreSkipped() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let finder = try makeApp("Finder", in: folder)

    let apps = try AppIndex.scan(sources: [
        .bundle(finder, detail: "macOS"),
        .folder(folder.appendingPathComponent("missing"), detail: "Home", includeSubfolders: false),
    ])
    #expect(apps.map(\.label) == ["Finder"])
    #expect(apps.map(\.detail) == ["macOS"])
}

@Test func newAppIsFoundByTheNextScan() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let sources = [AppSource.folder(folder, detail: "Applications", includeSubfolders: false)]
    #expect(try AppIndex.scan(sources: sources).isEmpty)
    try makeApp("Fresh", in: folder)
    #expect(try AppIndex.scan(sources: sources).map(\.label) == ["Fresh"])
}

@Test func bundleWithoutInfoPlistIsNotAnApp() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    try makeApp("Broken", in: folder, withInfo: false)
    #expect(try AppIndex.scan(sources: [.folder(folder, detail: "Applications", includeSubfolders: false)]).isEmpty)
}

@Test func standardSourcesNameTheSpecFolders() {
    let home = URL(fileURLWithPath: "/Users/someone")
    let sources = AppIndex.standardSources(home: home)
    #expect(sources == [
        .folder(URL(fileURLWithPath: "/Applications"), detail: "Applications", includeSubfolders: true),
        .folder(URL(fileURLWithPath: "/System/Applications"), detail: "macOS", includeSubfolders: false),
        .folder(URL(fileURLWithPath: "/System/Applications/Utilities"), detail: "Utilities", includeSubfolders: false),
        .folder(home.appendingPathComponent("Applications"), detail: "Home", includeSubfolders: false),
        .folder(URL(fileURLWithPath: "/System/Library/CoreServices/Applications"), detail: "macOS", includeSubfolders: false),
        .bundle(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"), detail: "macOS"),
    ])
}
