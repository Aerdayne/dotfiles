import AppKit
import Foundation

public enum ColorToken: String, CaseIterable {
    case bg, fg, muted, faint, line, key
    case keyBorder = "key-border"
    case selection, app, config, tmux, wm, hs, mac, warn
}

public enum FontSizeToken: String, CaseIterable {
    case field, title, detail, body, small, key
}

public enum RadiusToken: String, CaseIterable {
    case panel, row, key
}

public enum TokensError: Error, CustomStringConvertible {
    case unreadable(path: String, reason: String)
    case invalidJSON(reason: String)
    case missing(token: String)
    case malformed(token: String, value: String, expected: String)

    public var description: String {
        switch self {
        case .unreadable(let path, let reason): return "Can't read \(path): \(reason)"
        case .invalidJSON(let reason): return "Tokens file is not valid JSON: \(reason)"
        case .missing(let token): return "Token \(token) is missing"
        case .malformed(let token, let value, let expected): return "Token \(token) is malformed: \(value) (expected \(expected))"
        }
    }
}

public struct Tokens {
    private let colors: [ColorToken: NSColor]
    private let fontSizes: [FontSizeToken: CGFloat]
    private let radii: [RadiusToken: CGFloat]

    public static func load(from url: URL) throws -> Tokens {
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            throw TokensError.unreadable(path: url.path, reason: error.localizedDescription)
        }
        return try Tokens(data: data)
    }

    public init(data: Data) throws {
        let root: [String: Any]
        do {
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw TokensError.invalidJSON(reason: "the top level is not an object")
            }
            root = object
        } catch let error as TokensError {
            throw error
        } catch {
            throw TokensError.invalidJSON(reason: error.localizedDescription)
        }

        func section(_ name: String) throws -> [String: Any] {
            guard let value = root[name] else { throw TokensError.missing(token: name) }
            guard let object = value as? [String: Any] else {
                throw TokensError.malformed(token: name, value: "\(value)", expected: "an object")
            }
            return object
        }

        func number(_ section: [String: Any], _ group: String, _ name: String) throws -> CGFloat {
            let token = "\(group).\(name)"
            guard let value = section[name] else { throw TokensError.missing(token: token) }
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue >= 0 else {
                throw TokensError.malformed(token: token, value: "\(value)", expected: "a number of at least 0")
            }
            return CGFloat(number.doubleValue)
        }

        let colorSection = try section("colors")
        var colors: [ColorToken: NSColor] = [:]
        for token in ColorToken.allCases {
            let path = "colors.\(token.rawValue)"
            guard let value = colorSection[token.rawValue] else { throw TokensError.missing(token: path) }
            guard let variants = value as? [String: Any] else {
                throw TokensError.malformed(token: path, value: "\(value)", expected: "an object with dark and light")
            }
            var parsed: [String: NSColor] = [:]
            for variant in ["dark", "light"] {
                let variantPath = "\(path).\(variant)"
                guard let raw = variants[variant] else { throw TokensError.missing(token: variantPath) }
                guard let text = raw as? String, let color = Tokens.parseColor(text) else {
                    throw TokensError.malformed(token: variantPath, value: "\(raw)", expected: "#rrggbb or #rrggbbaa")
                }
                parsed[variant] = color
            }
            let dark = parsed["dark"]!
            let light = parsed["light"]!
            colors[token] = NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            }
        }
        self.colors = colors

        let sizeSection = try section("fontSizes")
        var fontSizes: [FontSizeToken: CGFloat] = [:]
        for token in FontSizeToken.allCases {
            fontSizes[token] = try number(sizeSection, "fontSizes", token.rawValue)
        }
        self.fontSizes = fontSizes

        let radiusSection = try section("radii")
        var radii: [RadiusToken: CGFloat] = [:]
        for token in RadiusToken.allCases {
            radii[token] = try number(radiusSection, "radii", token.rawValue)
        }
        self.radii = radii
    }

    public func color(_ token: ColorToken) -> NSColor { colors[token]! }
    public func fontSize(_ token: FontSizeToken) -> CGFloat { fontSizes[token]! }
    public func radius(_ token: RadiusToken) -> CGFloat { radii[token]! }

    private static func parseColor(_ text: String) -> NSColor? {
        guard text.hasPrefix("#"), text.count == 7 || text.count == 9 else { return nil }
        let digits = text.dropFirst()
        guard digits.allSatisfy(\.isHexDigit), let value = UInt64(digits, radix: 16) else { return nil }
        let hasAlpha = digits.count == 8
        let shifted = hasAlpha ? value : value << 8 | 0xff
        return NSColor(
            srgbRed: CGFloat(shifted >> 24 & 0xff) / 255,
            green: CGFloat(shifted >> 16 & 0xff) / 255,
            blue: CGFloat(shifted >> 8 & 0xff) / 255,
            alpha: CGFloat(shifted & 0xff) / 255
        )
    }
}
