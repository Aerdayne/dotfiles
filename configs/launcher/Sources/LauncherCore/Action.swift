import Foundation

public enum ActionKind: String, CaseIterable {
    case run, open, copy, paste

    public var defaultLabel: String { rawValue.capitalized }
}

public struct Action: Equatable {
    public var kind: ActionKind
    public var value: String
    public var label: String

    public init(kind: ActionKind, value: String, label: String) {
        self.kind = kind
        self.value = value
        self.label = label
    }
}

struct FieldError: Error {
    let reason: String
}

extension Action {
    static func parse(_ object: [String: Any]) throws -> Action {
        let present = ActionKind.allCases.filter { object[$0.rawValue] != nil }
        guard present.count == 1, let kind = present.first else {
            let names = ActionKind.allCases.map(\.rawValue).joined(separator: ", ")
            throw FieldError(reason: "needs exactly one of \(names), found \(present.count)")
        }
        guard let value = object[kind.rawValue] as? String else {
            throw FieldError(reason: "\(kind.rawValue) must be a string")
        }
        var label = kind.defaultLabel
        if let rawLabel = object["label"] {
            guard let text = rawLabel as? String, !text.isEmpty else {
                throw FieldError(reason: "label must be a non-empty string")
            }
            label = text
        }
        return Action(kind: kind, value: value, label: label)
    }
}
