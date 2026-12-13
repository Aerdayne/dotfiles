import Foundation

public struct AppEntry: Equatable {
    public var label: String
    public var bundleIdentifier: String?
    public var url: URL
    public var detail: String
    public var aliases: String

    public init(label: String, bundleIdentifier: String?, url: URL, detail: String, aliases: String) {
        self.label = label
        self.bundleIdentifier = bundleIdentifier
        self.url = url
        self.detail = detail
        self.aliases = aliases
    }
}

public enum AppSource: Equatable {
    case folder(URL, detail: String, includeSubfolders: Bool)
    case bundle(URL, detail: String)
}

public enum AppIndex {
    public static func standardSources(home: URL) -> [AppSource] {
        [
            .folder(URL(fileURLWithPath: "/Applications"), detail: "Applications", includeSubfolders: true),
            .folder(URL(fileURLWithPath: "/System/Applications"), detail: "macOS", includeSubfolders: false),
            .folder(URL(fileURLWithPath: "/System/Applications/Utilities"), detail: "Utilities", includeSubfolders: false),
            .folder(home.appendingPathComponent("Applications"), detail: "Home", includeSubfolders: false),
            .folder(URL(fileURLWithPath: "/System/Library/CoreServices/Applications"), detail: "macOS", includeSubfolders: false),
            .bundle(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"), detail: "macOS"),
        ]
    }

    public static func scan(sources: [AppSource], hiddenApps: [String] = [], aliases: [String: String] = [:]) throws -> [AppEntry] {
        let fileManager = FileManager.default
        var apps: [AppEntry] = []

        func bundleIdentifier(of app: URL) -> String?? {
            let plistURL = app.appendingPathComponent("Contents/Info.plist")
            guard let data = try? Data(contentsOf: plistURL),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { return nil }
            return .some(plist["CFBundleIdentifier"] as? String)
        }

        func add(_ app: URL, detail: String) {
            guard let identifier = bundleIdentifier(of: app) else { return }
            var label = fileManager.displayName(atPath: app.path)
            if label.hasSuffix(".app") { label.removeLast(4) }
            if hiddenApps.contains(label) || identifier.map(hiddenApps.contains) == true { return }
            apps.append(AppEntry(label: label, bundleIdentifier: identifier, url: app, detail: detail, aliases: aliases[label] ?? ""))
        }

        func contents(of folder: URL) throws -> [URL]? {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
            return try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        }

        for source in sources {
            switch source {
            case .bundle(let app, let detail):
                add(app, detail: detail)
            case .folder(let folder, let detail, let includeSubfolders):
                for item in try contents(of: folder) ?? [] {
                    if item.pathExtension == "app" {
                        add(item, detail: detail)
                    } else if includeSubfolders {
                        for nested in try contents(of: item) ?? [] where nested.pathExtension == "app" {
                            add(nested, detail: detail)
                        }
                    }
                }
            }
        }
        return apps.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }
}
