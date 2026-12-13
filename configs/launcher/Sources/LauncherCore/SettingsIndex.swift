import Foundation
import UniformTypeIdentifiers

public enum SettingIcon: Equatable {
    case file(URL)
    case type(UTType)
}

public struct SettingEntry: Equatable {
    public var label: String
    public var pane: String
    public var paneIdentifier: String
    public var words: String
    public var isPane: Bool
    public var anchor: String?
    public var icon: SettingIcon

    public init(label: String, pane: String, paneIdentifier: String, words: String, isPane: Bool, anchor: String?, icon: SettingIcon) {
        self.label = label
        self.pane = pane
        self.paneIdentifier = paneIdentifier
        self.words = words
        self.isPane = isPane
        self.anchor = anchor
        self.icon = icon
    }

    public var url: String {
        let pane = "x-apple.systempreferences:\(paneIdentifier)"
        guard let anchor else { return pane }
        return "\(pane)?\(anchor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!)"
    }
}

public enum SettingsIndex {
    public static func scan(folder: URL) throws -> [SettingEntry] {
        let extensionPoint = "com.apple.Settings.extension.ui"
        var panes: [(names: [String], entries: [SettingEntry])] = []

        for item in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where item.pathExtension == "appex" {
            guard let bundle = Bundle(url: item),
                  let attributes = bundle.infoDictionary?["EXAppExtensionAttributes"] as? [String: Any],
                  attributes["EXExtensionPointIdentifier"] as? String == extensionPoint,
                  let settings = attributes["SettingsExtensionAttributes"] as? [String: Any],
                  settings["allowsXAppleSystemPreferencesURLScheme"] as? Bool == true
            else { continue }
            guard let identifier = bundle.bundleIdentifier else {
                throw MenuFileError(file: item.path, line: nil, reason: "the bundle has no identifier")
            }

            func typeIcon(_ type: String) throws -> SettingIcon {
                guard let type = UTType(type) else {
                    throw MenuFileError(file: item.path, line: nil, reason: "the icon type \(type) doesn't exist")
                }
                return .type(type)
            }

            var icon = SettingIcon.file(item)
            switch identifier {
            case "com.apple.HeadphoneSettings": icon = .file(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
            case "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension": icon = try typeIcon("com.apple.graphic-icon.vpn")
            case "com.apple.Siri-Settings.extension": icon = .file(URL(fileURLWithPath: "/System/Applications/Siri.app"))
            case "com.apple.Spotlight-Settings.extension": icon = try typeIcon("com.apple.graphic-icon.search")
            default: break
            }

            var names: [String] = []
            var icons: [SettingIcon] = []
            for representation in settings["representations"] as? [[String: Any]] ?? [] {
                guard let key = representation["sidebar-name"] as? String else { continue }
                let name = bundle.localizedString(forKey: key, value: nil, table: nil)
                if names.contains(name) { continue }
                names.append(name)
                icons.append(try (representation["sidebar-iconUTTypeIdentifier"] as? String).map(typeIcon) ?? icon)
            }
            if names.isEmpty {
                guard let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String else {
                    throw MenuFileError(file: item.path, line: nil, reason: "the pane has no sidebar name and no CFBundleDisplayName")
                }
                names = [name]
                icons = [icon]
            }
            names = names.map { $0.replacingOccurrences(of: "\u{2011}", with: "-") }
            let paneNames = names.joined(separator: " or ")
            var entries = zip(names, icons).map {
                SettingEntry(label: $0, pane: paneNames, paneIdentifier: identifier, words: "", isPane: true, anchor: nil, icon: $1)
            }

            if let fileName = settings["searchTermsFileName"] as? String,
               let path = bundle.path(forResource: fileName, ofType: "searchTerms") {
                let data: Data
                do { data = try Data(contentsOf: URL(fileURLWithPath: path)) } catch {
                    throw MenuFileError(file: path, line: nil, reason: error.localizedDescription)
                }
                guard let keys = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: [String: Any]] else {
                    throw MenuFileError(file: path, line: nil, reason: "the top level must be a dictionary of dictionaries")
                }
                var options: [String: SettingEntry] = [:]
                for (key, value) in keys.sorted(by: { $0.key < $1.key }) {
                    guard let rawStrings = value["localizableStrings"] else { continue }
                    guard let strings = rawStrings as? [[String: Any]] else {
                        throw MenuFileError(file: path, line: nil, reason: "key \"\(key)\": localizableStrings must be a list")
                    }
                    for string in strings {
                        guard let title = string["title"] as? String else {
                            throw MenuFileError(file: path, line: nil, reason: "key \"\(key)\": a string has no title")
                        }
                        if options[title] != nil { continue }
                        let index = (string["index"] as? String ?? "").replacingOccurrences(of: ",", with: " ")
                        options[title] = SettingEntry(
                            label: title, pane: paneNames, paneIdentifier: identifier, words: "\(index) \(paneNames)",
                            isPane: false, anchor: key, icon: icons.last!
                        )
                    }
                }
                entries += options.values.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
            }
            panes.append((names, entries))
        }
        return panes
            .sorted { $0.names[0].localizedStandardCompare($1.names[0]) == .orderedAscending }
            .flatMap(\.entries)
    }
}

extension SettingsIndex {
    public static func grouped(_ hits: [SearchHit], settings: [SettingEntry], offset: Int) -> [(hit: SearchHit, options: [SettingEntry])] {
        let matching = hits.filter { $0.index >= offset }.map { settings[$0.index - offset] }
        let options = Dictionary(grouping: matching.filter { !$0.isPane }, by: \.paneIdentifier)
        var groupedPanes: Set<String> = []
        return hits.compactMap { hit in
            guard hit.index >= offset else { return (hit, []) }
            let setting = settings[hit.index - offset]
            guard let paneOptions = options[setting.paneIdentifier], paneOptions.count > 1 else { return (hit, []) }
            guard groupedPanes.insert(setting.paneIdentifier).inserted else { return nil }
            if setting.isPane { return (hit, paneOptions) }
            let pane = settings.lastIndex { $0.isPane && $0.paneIdentifier == setting.paneIdentifier }!
            return (SearchHit(index: pane + offset, labelRanges: []), paneOptions)
        }
    }
}
