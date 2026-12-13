import AppKit
import Foundation
import Testing
@testable import Design

private let tokensURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("tokens.json")

private func validDocument() throws -> [String: Any] {
    let data = try Data(contentsOf: tokensURL)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func tokens(from document: [String: Any]) throws -> Tokens {
    try Tokens(data: JSONSerialization.data(withJSONObject: document))
}

private func components(of color: NSColor, appearance: NSAppearance.Name) throws -> [Double] {
    let appearance = try #require(NSAppearance(named: appearance))
    var result: [Double] = []
    appearance.performAsCurrentDrawingAppearance {
        let converted = color.usingColorSpace(.sRGB)!
        result = [converted.redComponent, converted.greenComponent, converted.blueComponent, converted.alphaComponent]
            .map { ($0 * 255).rounded() }
    }
    return result
}

@Test func realTokensFileLoads() throws {
    let tokens = try Tokens.load(from: tokensURL)
    for token in ColorToken.allCases { _ = tokens.color(token) }
    #expect(tokens.fontSize(.field) == 20)
    #expect(tokens.fontSize(.small) == 12.5)
    #expect(tokens.fontSize(.key) == 11.5)
    #expect(tokens.radius(.panel) == 12)
    #expect(tokens.radius(.row) == 8)
    #expect(tokens.radius(.key) == 4)
}

@Test func colorsFollowTheAppearance() throws {
    let tokens = try Tokens.load(from: tokensURL)
    #expect(try components(of: tokens.color(.bg), appearance: .darkAqua) == [29, 32, 33, 247])
    #expect(try components(of: tokens.color(.bg), appearance: .aqua) == [251, 241, 199, 247])
    #expect(try components(of: tokens.color(.fg), appearance: .darkAqua) == [235, 219, 178, 255])
    #expect(try components(of: tokens.color(.keyBorder), appearance: .aqua) == [213, 196, 161, 255])
}

@Test(arguments: ColorToken.allCases)
func missingColorNamesTheToken(token: ColorToken) throws {
    var document = try validDocument()
    var colors = try #require(document["colors"] as? [String: Any])
    colors.removeValue(forKey: token.rawValue)
    document["colors"] = colors
    let error = try #require(throws: TokensError.self) { try tokens(from: document) }
    #expect(error.description.contains("colors.\(token.rawValue)"))
}

@Test(arguments: ["dark", "light"])
func missingColorVariantNamesTheToken(variant: String) throws {
    var document = try validDocument()
    var colors = try #require(document["colors"] as? [String: Any])
    var foreground = try #require(colors["fg"] as? [String: Any])
    foreground.removeValue(forKey: variant)
    colors["fg"] = foreground
    document["colors"] = colors
    let error = try #require(throws: TokensError.self) { try tokens(from: document) }
    #expect(error.description.contains("colors.fg.\(variant)"))
}

@Test(arguments: ["ebdbb2", "#ebdbb", "#ebdbbg", "#ebdbb2f", "not a color", "#ebdbb2ffee"])
func malformedColorNamesTheToken(value: String) throws {
    var document = try validDocument()
    var colors = try #require(document["colors"] as? [String: Any])
    colors["muted"] = ["dark": value, "light": "#000000"]
    document["colors"] = colors
    let error = try #require(throws: TokensError.self) { try tokens(from: document) }
    #expect(error.description.contains("colors.muted.dark"))
    #expect(error.description.contains(value))
}

@Test func nonStringColorNamesTheToken() throws {
    var document = try validDocument()
    var colors = try #require(document["colors"] as? [String: Any])
    colors["muted"] = ["dark": 5, "light": "#000000"]
    document["colors"] = colors
    let error = try #require(throws: TokensError.self) { try tokens(from: document) }
    #expect(error.description.contains("colors.muted.dark"))
}

@Test func missingAndMalformedSizesAndRadiiNameTheToken() throws {
    var document = try validDocument()
    var sizes = try #require(document["fontSizes"] as? [String: Any])
    sizes.removeValue(forKey: "title")
    var missingSize = document
    missingSize["fontSizes"] = sizes
    let missing = try #require(throws: TokensError.self) { try tokens(from: missingSize) }
    #expect(missing.description.contains("fontSizes.title"))

    sizes["title"] = "big"
    var malformedSize = document
    malformedSize["fontSizes"] = sizes
    let malformed = try #require(throws: TokensError.self) { try tokens(from: malformedSize) }
    #expect(malformed.description.contains("fontSizes.title"))

    var radii = try #require(document["radii"] as? [String: Any])
    radii["row"] = -1
    document["radii"] = radii
    let negative = try #require(throws: TokensError.self) { try tokens(from: document) }
    #expect(negative.description.contains("radii.row"))
}

@Test func invalidJSONIsAnError() {
    #expect(throws: TokensError.self) { try Tokens(data: Data("{".utf8)) }
}
