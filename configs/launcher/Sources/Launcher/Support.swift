import AppKit
import Design

func log(_ message: String) {
    FileHandle.standardError.write(Data("\(ISO8601DateFormatter().string(from: Date())) \(message)\n".utf8))
}

func die(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

enum Theme {
    static var tokens: Tokens!

    static func color(_ token: ColorToken) -> NSColor { tokens.color(token) }

    static func toneColor(_ tone: String) -> NSColor {
        tone == "app" ? color(.muted) : color(ColorToken(rawValue: tone)!)
    }

    static func font(_ token: FontSizeToken, weight: NSFont.Weight = .regular) -> NSFont {
        .systemFont(ofSize: tokens.fontSize(token), weight: weight)
    }

    static func monospacedFont(_ token: FontSizeToken) -> NSFont {
        .monospacedSystemFont(ofSize: tokens.fontSize(token), weight: .regular)
    }
}

func drawSymbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, centeredIn rect: NSRect) {
    let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else {
        fatalError("\(name) is not an SF Symbol")
    }
    let tinted = NSImage(size: base.size, flipped: false) { bounds in
        base.draw(in: bounds)
        color.set()
        bounds.fill(using: .sourceIn)
        return true
    }
    let target = NSRect(x: rect.midX - base.size.width / 2, y: rect.midY - base.size.height / 2, width: base.size.width, height: base.size.height)
    tinted.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

func attributed(_ text: String, font: NSFont, color: NSColor) -> NSAttributedString {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
}

extension NSAttributedString {
    func drawTruncated(x: CGFloat, midY: CGFloat, width: CGFloat) {
        let height = ceil(size().height)
        draw(with: NSRect(x: x, y: midY - height / 2, width: width, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

enum Accessory {
    case none
    case keycaps([String], isChecked: Bool)
    case pill(String)
    case check
    case chevron

    static let keycapHeight: CGFloat = 20

    @discardableResult
    static func drawKeycap(_ text: String, rightEdge: CGFloat, midY: CGFloat) -> CGFloat {
        let width = ceil(attributed(text, font: Theme.font(.key), color: .clear).size().width) + 14
        let rect = NSRect(x: rightEdge - width, y: midY - keycapHeight / 2, width: width, height: keycapHeight)
        let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: Theme.tokens.radius(.key), yRadius: Theme.tokens.radius(.key))
        Theme.color(.key).setFill()
        shape.fill()
        Theme.color(.keyBorder).setStroke()
        shape.stroke()
        attributed(text, font: Theme.font(.key), color: Theme.color(.muted)).drawTruncated(x: rect.minX + 7, midY: midY, width: width - 14)
        return width
    }

    func draw(rightEdge: CGFloat, midY: CGFloat) -> CGFloat {
        var edge = rightEdge
        switch self {
        case .none:
            break
        case .keycaps(let keys, let isChecked):
            if isChecked {
                drawSymbol("checkmark", pointSize: 14, weight: .semibold, color: Theme.color(.mac), centeredIn: NSRect(x: edge - 18, y: midY - 9, width: 18, height: 18))
                edge -= 22
            }
            for key in keys.reversed() {
                edge -= Accessory.drawKeycap(key, rightEdge: edge, midY: midY) + 4
            }
            edge += 4
        case .pill(let text):
            let label = attributed(text, font: Theme.font(.small), color: Theme.color(.key))
            let width = ceil(label.size().width) + 16
            let rect = NSRect(x: edge - width, y: midY - 10, width: width, height: 20)
            Theme.color(.fg).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
            label.drawTruncated(x: rect.minX + 8, midY: midY, width: width - 16)
            edge -= width
        case .check:
            drawSymbol("checkmark", pointSize: 14, weight: .semibold, color: Theme.color(.mac), centeredIn: NSRect(x: edge - 18, y: midY - 9, width: 18, height: 18))
            edge -= 18
        case .chevron:
            drawSymbol("chevron.right", pointSize: 12, weight: .semibold, color: Theme.color(.muted), centeredIn: NSRect(x: edge - 16, y: midY - 8, width: 16, height: 16))
            edge -= 16
        }
        return edge
    }
}
