import Foundation

public struct ProviderMenu: Equatable {
    public var provider: String
    public var arguments: [String]
    public var label: String
}

public enum ItemAction: Equatable {
    case action(Action)
    case menu(ProviderMenu)
}

public enum DetailBlock: Equatable {
    case heading(String)
    case label(title: String, text: String)
    case meter(title: String, text: String, value: Double)
    case separator
}

public struct ProviderItem: Equatable {
    public var title: String
    public var subtitle: String?
    public var icon: String?
    public var tone: String?
    public var action: ItemAction
    public var alt: Action?
    public var detail: [DetailBlock]?
}

public struct ProviderOutput: Equatable {
    public var items: [ProviderItem]
    public var cacheSeconds: TimeInterval
}

public enum ProviderFailure: Error, CustomStringConvertible, Equatable {
    case couldNotStart(name: String, reason: String)
    case exited(name: String, status: Int32, lastErrorLine: String?)
    case timedOut(name: String, seconds: TimeInterval)
    case unreadableOutput(name: String, reason: String)

    public var description: String {
        switch self {
        case .couldNotStart(let name, let reason):
            return "\(name) couldn't start: \(reason)"
        case .exited(let name, let status, let lastErrorLine):
            guard let lastErrorLine else { return "\(name) exited with status \(status)" }
            return "\(name) exited with status \(status): \(lastErrorLine)"
        case .timedOut(let name, let seconds):
            return "\(name) didn't finish within \(String(format: "%g", seconds)) s and was stopped"
        case .unreadableOutput(let name, let reason):
            return "\(name) printed output that can't be read: \(reason)"
        }
    }
}

public struct ProviderParseError: Error, CustomStringConvertible, Equatable {
    public var reason: String
    public var description: String { reason }
}

public enum Provider {
    public static let timeout: TimeInterval = 10

    public static func parse(_ data: Data) throws -> ProviderOutput {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            let reason = ((error as NSError).userInfo[NSDebugDescriptionErrorKey] as? String) ?? error.localizedDescription
            throw ProviderParseError(reason: "not valid JSON: \(reason)")
        }
        guard let root = object as? [String: Any] else { throw ProviderParseError(reason: "the top level must be an object") }
        guard let rawItems = root["items"] else { throw ProviderParseError(reason: "items is required") }
        guard let objects = rawItems as? [[String: Any]] else { throw ProviderParseError(reason: "items must be a list of objects") }

        var cacheSeconds: TimeInterval = 0
        if let rawCache = root["cache"] {
            guard let number = rawCache as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue >= 0 else {
                throw ProviderParseError(reason: "cache must be a number of seconds, 0 or more")
            }
            cacheSeconds = number.doubleValue
        }

        var items: [ProviderItem] = []
        for (index, fields) in objects.enumerated() {
            let position = "items[\(index)]"
            func optionalString(_ field: String) throws -> String? {
                guard let raw = fields[field] else { return nil }
                guard let text = raw as? String else { throw ProviderParseError(reason: "\(position): \(field) must be a string") }
                return text
            }
            guard let title = try optionalString("title"), !title.isEmpty else {
                throw ProviderParseError(reason: "\(position): title is required")
            }
            let action: ItemAction
            if let rawProvider = fields["provider"] {
                guard let provider = rawProvider as? String else { throw ProviderParseError(reason: "\(position): provider must be a string") }
                guard !provider.isEmpty, !provider.contains("/") else {
                    throw ProviderParseError(reason: "\(position): provider must be a name in providers, got \"\(provider)\"")
                }
                let kinds = ActionKind.allCases.map(\.rawValue)
                guard kinds.allSatisfy({ fields[$0] == nil }) else {
                    throw ProviderParseError(reason: "\(position): provider can't be combined with \(kinds.dropLast().joined(separator: ", ")) or \(kinds.last!)")
                }
                var arguments: [String] = []
                if let rawArguments = fields["arguments"] {
                    guard let list = rawArguments as? [String] else {
                        throw ProviderParseError(reason: "\(position): arguments must be a list of strings")
                    }
                    arguments = list
                }
                var label = "Open"
                if let rawLabel = fields["label"] {
                    guard let text = rawLabel as? String, !text.isEmpty else {
                        throw ProviderParseError(reason: "\(position): label must be a non-empty string")
                    }
                    label = text
                }
                action = .menu(ProviderMenu(provider: provider, arguments: arguments, label: label))
            } else {
                if fields["arguments"] != nil { throw ProviderParseError(reason: "\(position): arguments need provider") }
                do { action = .action(try Action.parse(fields)) } catch let error as FieldError {
                    throw ProviderParseError(reason: "\(position): \(error.reason)")
                }
            }
            var alt: Action?
            if let rawAlt = fields["alt"] {
                guard let altFields = rawAlt as? [String: Any] else {
                    throw ProviderParseError(reason: "\(position): alt must be an object")
                }
                do { alt = try Action.parse(altFields) } catch let error as FieldError {
                    throw ProviderParseError(reason: "\(position): alt \(error.reason)")
                }
            }
            var detail: [DetailBlock]?
            if let rawDetail = fields["detail"] {
                guard let blocks = rawDetail as? [[String: Any]] else { throw ProviderParseError(reason: "\(position): detail must be a list of objects") }
                detail = try blocks.enumerated().map { try parseDetailBlock($1, position: "\(position).detail[\($0)]") }
            }
            items.append(ProviderItem(
                title: title,
                subtitle: try optionalString("subtitle"),
                icon: try optionalString("icon"),
                tone: try optionalString("tone"),
                action: action,
                alt: alt,
                detail: detail
            ))
        }
        return ProviderOutput(items: items, cacheSeconds: cacheSeconds)
    }

    private static func parseDetailBlock(_ fields: [String: Any], position: String) throws -> DetailBlock {
        let kinds = ["heading", "label", "meter", "separator"]
        let present = kinds.filter { fields[$0] != nil }
        guard present.count == 1, let kind = present.first else {
            throw ProviderParseError(reason: "\(position): needs exactly one of heading, label, meter or separator")
        }
        func string(_ field: String) throws -> String {
            guard let raw = fields[field] else { throw ProviderParseError(reason: "\(position): \(kind) needs \(field)") }
            guard let text = raw as? String else { throw ProviderParseError(reason: "\(position): \(field) must be a string") }
            return text
        }
        switch kind {
        case "heading":
            return .heading(try string("heading"))
        case "label":
            return .label(title: try string("label"), text: try string("text"))
        case "meter":
            guard let number = fields["value"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), (0...1).contains(number.doubleValue) else {
                throw ProviderParseError(reason: "\(position): value must be a number from 0 to 1")
            }
            return .meter(title: try string("meter"), text: try string("text"), value: number.doubleValue)
        default:
            guard fields["separator"] as? Bool == true else { throw ProviderParseError(reason: "\(position): separator must be true") }
            return .separator
        }
    }

    public static func run(
        executable: URL,
        arguments: [String] = [],
        environment: [String: String],
        workingDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeout: TimeInterval = Provider.timeout
    ) throws -> ProviderOutput {
        let name = executable.lastPathComponent
        let result: ProcessResult
        do {
            result = try ProcessRunner.run(
                executable: executable,
                arguments: arguments,
                environment: environment,
                workingDirectory: workingDirectory,
                timeout: timeout
            )
        } catch {
            throw ProviderFailure.couldNotStart(name: name, reason: error.localizedDescription)
        }
        if result.timedOut { throw ProviderFailure.timedOut(name: name, seconds: timeout) }
        guard result.status == 0 else {
            throw ProviderFailure.exited(name: name, status: result.status, lastErrorLine: result.lastErrorLine)
        }
        do {
            return try parse(result.standardOutput)
        } catch let error as ProviderParseError {
            throw ProviderFailure.unreadableOutput(name: name, reason: error.reason)
        }
    }
}
