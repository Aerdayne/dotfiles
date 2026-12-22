import Foundation

public enum Builtin: String {
    case apps, clipboard
    case systemInfo = "system-info"
}

public enum BuiltinAction: String {
    case colorPicker = "color-picker"
}

public enum MenuSource: Equatable {
    case children
    case provider(String)
    case builtin(Builtin)
}

public enum MenuEntryKind: Equatable {
    case menu(MenuSource)
    case action(run: String, checked: String?, alt: Action?)
    case builtinAction(BuiltinAction)
}

public struct MenuEntry: Equatable {
    public var id: String
    public var label: String
    public var icon: String?
    public var tone: String
    public var aliases: String
    public var description: String
    public var keys: [String]
    public var isImportant: Bool
    public var isQuery: Bool
    public var kind: MenuEntryKind
    public var order: Int
    public var depth: Int
    public var parentId: String?
}

public struct MenuFileError: Error, CustomStringConvertible {
    public var file: String
    public var line: Int?
    public var reason: String

    public init(file: String, line: Int?, reason: String) {
        self.file = file
        self.line = line
        self.reason = reason
    }

    public var description: String {
        guard let line else { return "\(file): \(reason)" }
        return "\(file):\(line): \(reason)"
    }
}

public struct MenuFile {
    public static let accentTones = ["app", "config", "tmux", "wm", "hs", "mac", "warn"]

    public var hiddenApps: [String]
    public var appAliases: [String: String]
    public var clipboardIgnoredApps: [String]
    public var entries: [MenuEntry]

    public var topLevel: [MenuEntry] { entries.filter { $0.parentId == nil } }

    public func children(of id: String) -> [MenuEntry] {
        entries.filter { $0.parentId == id }
    }

    public static func load(from url: URL) throws -> MenuFile {
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            throw MenuFileError(file: url.path, line: nil, reason: error.localizedDescription)
        }
        return try parse(data: data, fileName: url.path)
    }

    public static func parse(data: Data, fileName: String) throws -> MenuFile {
        func fail(_ reason: String) -> MenuFileError {
            MenuFileError(file: fileName, line: nil, reason: reason)
        }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.json5Allowed])
        } catch {
            let nsError = error as NSError
            var line: Int?
            if let offset = nsError.userInfo["NSJSONSerializationErrorIndex"] as? Int {
                line = data.prefix(offset).filter { $0 == UInt8(ascii: "\n") }.count + 1
            }
            let reason = (nsError.userInfo[NSDebugDescriptionErrorKey] as? String) ?? nsError.localizedDescription
            throw MenuFileError(file: fileName, line: line, reason: reason)
        }
        guard let root = object as? [String: Any] else { throw fail("the top level must be an object") }

        var hiddenApps: [String] = []
        if let raw = root["hidden_apps"] {
            guard let names = raw as? [String] else { throw fail("hidden_apps must be a list of strings") }
            hiddenApps = names
        }
        var appAliases: [String: String] = [:]
        if let raw = root["app_aliases"] {
            guard let aliases = raw as? [String: String] else { throw fail("app_aliases must map app names to strings") }
            appAliases = aliases
        }
        var clipboardIgnoredApps: [String] = []
        if let raw = root["clipboard_ignored_apps"] {
            guard let names = raw as? [String] else { throw fail("clipboard_ignored_apps must be a list of strings") }
            clipboardIgnoredApps = names
        }
        guard let rawEntries = root["entries"] else { throw fail("entries is required") }
        guard let objects = rawEntries as? [[String: Any]] else { throw fail("entries must be a list of objects") }

        let ids = objects.compactMap { $0["id"] as? String }
        var entries: [MenuEntry] = []
        var indexById: [String: Int] = [:]
        for (order, fields) in objects.enumerated() {
            let position = "entry \(order + 1)"
            guard let id = fields["id"] as? String, !id.isEmpty, !id.split(separator: ".", omittingEmptySubsequences: false).contains("") else {
                throw fail("\(position): id is required and must be dotted words, got \(fields["id"].map { "\($0)" } ?? "nothing")")
            }
            let name = "entry \"\(id)\""
            if indexById[id] != nil { throw fail("\(name): duplicate id") }

            func string(_ field: String) throws -> String? {
                guard let raw = fields[field] else { return nil }
                guard let text = raw as? String else { throw fail("\(name): \(field) must be a string") }
                return text
            }

            guard let label = try string("label"), !label.isEmpty else {
                throw fail("\(name): label is required and must be a non-empty string")
            }

            var parentId: String?
            var parent: MenuEntry?
            if let dot = id.lastIndex(of: ".") {
                let parentName = String(id[..<dot])
                parentId = parentName
                if let parentIndex = indexById[parentName] {
                    parent = entries[parentIndex]
                } else if ids.contains(parentName) {
                    throw fail("\(name): parent \"\(parentName)\" must come before it in the file")
                } else {
                    throw fail("\(name): parent \"\(parentName)\" doesn't exist")
                }
            }

            var tone = parent?.tone ?? "app"
            if let rawTone = try string("tone") {
                guard accentTones.contains(rawTone) else {
                    throw fail("\(name): tone must be one of \(accentTones.joined(separator: ", ")), got \"\(rawTone)\"")
                }
                tone = rawTone
            }

            var isImportant = false
            if let raw = fields["important"] {
                guard let flag = raw as? Bool else { throw fail("\(name): important must be true or false") }
                isImportant = flag
            }

            var isQuery = false
            if let raw = fields["query"] {
                guard let flag = raw as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() else {
                    throw fail("\(name): query must be true or false")
                }
                guard fields["provider"] != nil else { throw fail("\(name): query needs provider") }
                isQuery = flag.boolValue
            }

            var keys: [String] = []
            if let text = try string("keys") { keys = text.split(whereSeparator: \.isWhitespace).map(String.init) }

            let hasChildren = ids.contains { $0.hasPrefix(id + ".") && !$0.dropFirst(id.count + 1).contains(".") }
            let run = try string("run")
            let providerName = try string("provider")
            var builtin: Builtin?
            var builtinAction: BuiltinAction?
            if let text = try string("builtin") {
                builtin = Builtin(rawValue: text)
                builtinAction = BuiltinAction(rawValue: text)
                guard builtin != nil || builtinAction != nil else {
                    throw fail("\(name): builtin must be apps, clipboard, system-info or color-picker, got \"\(text)\"")
                }
            }

            let menuSources = [hasChildren, providerName != nil, builtin != nil].filter { $0 }.count
            let actions = [run != nil, builtinAction != nil].filter { $0 }.count
            if menuSources > 1 || (menuSources == 1 && actions > 0) || actions > 1 {
                throw fail("\(name): is both a menu and an action, or has more than one of children, provider and builtin")
            }

            let kind: MenuEntryKind
            if let run {
                let checked = try string("checked")
                var alt: Action?
                if let rawAlt = fields["alt"] {
                    guard let altFields = rawAlt as? [String: Any] else { throw fail("\(name): alt must be an object") }
                    do { alt = try Action.parse(altFields) } catch let error as FieldError {
                        throw fail("\(name): alt \(error.reason)")
                    }
                }
                kind = .action(run: run, checked: checked, alt: alt)
            } else if let builtinAction {
                if fields["checked"] != nil || fields["alt"] != nil {
                    throw fail("\(name): checked and alt need run")
                }
                kind = .builtinAction(builtinAction)
            } else {
                if fields["checked"] != nil || fields["alt"] != nil {
                    throw fail("\(name): checked and alt need run")
                }
                if let providerName {
                    kind = .menu(.provider(providerName))
                } else if let builtin {
                    kind = .menu(.builtin(builtin))
                } else if hasChildren {
                    kind = .menu(.children)
                } else {
                    throw fail("\(name): is neither a menu nor an action (needs children, provider, builtin or run)")
                }
            }

            indexById[id] = entries.count
            entries.append(MenuEntry(
                id: id,
                label: label,
                icon: try string("icon"),
                tone: tone,
                aliases: try string("aliases") ?? "",
                description: try string("description") ?? "",
                keys: keys,
                isImportant: isImportant,
                isQuery: isQuery,
                kind: kind,
                order: order,
                depth: id.filter { $0 == "." }.count,
                parentId: parentId
            ))
        }
        return MenuFile(hiddenApps: hiddenApps, appAliases: appAliases, clipboardIgnoredApps: clipboardIgnoredApps, entries: entries)
    }
}
