import AppKit
import Design
import LauncherCore
import UniformTypeIdentifiers

enum RowIcon {
    case symbol(String)
    case app(URL)
    case type(UTType)
    case blank
}

struct RowCommand {
    var label: String
    var perform: () -> Void
}

struct Row {
    var label: String
    var highlights: [Range<String.Index>]
    var detail: String
    var tone: String
    var icon: RowIcon
    var accessory: Accessory
    var footer: String
    var footerMonospaced: Bool
    var primary: RowCommand?
    var secondary: RowCommand?
}

struct Preview {
    var text: String?
    var image: NSImage?
    var lines: [String]
}

struct Banner {
    var message: String
    var action: RowCommand?
    var isPersistent = false
}

struct Screen {
    var chip: (text: String, tone: String)?
    var placeholder = "Search apps and actions"
    var rows: [Row] = []
    var selection = 0
    var isAltHeld = false
    var emptyState: (title: String, text: String)?
    var preview: Preview?
    var detail: (blocks: [DetailBlock], tone: String)?
    var banner: Banner?
    var retryLabel: String?
    var providerFooter: String?
    var footerIsHidden: Bool { banner == nil && retryLabel == nil && (selection >= rows.count || rows[selection].primary == nil) }
}

final class LauncherPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?
    var modifiersHandler: ((NSEvent.ModifierFlags) -> Void)?
    var resignHandler: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 720, height: 56), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        colorSpace = .sRGB
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !((firstResponder as? NSTextView)?.hasMarkedText() ?? false), keyHandler?(event) == true { return }
        if event.type == .flagsChanged { modifiersHandler?(event.modifierFlags) }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        resignHandler?()
    }
}

final class OverlayScrollView: NSScrollView {
    override var scrollerStyle: NSScroller.Style {
        get { super.scrollerStyle }
        set { super.scrollerStyle = .overlay }
    }
}

final class ThemedScroller: NSScroller {
    static let gutter: CGFloat = 10
    private var isHovered = false

    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        needsDisplay = true
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let knob = rect(for: .knob)
        let width: CGFloat = 6
        let bar = NSRect(x: bounds.maxX - 6 - width, y: knob.minY, width: width, height: knob.height)
        Theme.color(isHovered ? .faint : .keyBorder).setFill()
        NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
    }
}

final class RowCell: NSView {
    static let height: CGFloat = 44
    var row: Row!
    var isSelected = false
    var isAltHeld = false
    static var icons: [AnyHashable: NSImage] = [:]

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let midY = bounds.midY
        let hasAction = row.primary != nil
        if isSelected && hasAction {
            Theme.color(.selection).setFill()
            let radius = Theme.tokens.radius(.row)
            NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 0), xRadius: radius, yRadius: radius).fill()
        }

        let iconRect = NSRect(x: 18, y: midY - 14, width: 28, height: 28)
        func drawImage(_ key: AnyHashable, _ load: () -> NSImage) {
            let image = RowCell.icons[key] ?? load()
            RowCell.icons[key] = image
            image.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        switch row.icon {
        case .app(let url):
            drawImage(url) { NSWorkspace.shared.icon(forFile: url.path) }
        case .type(let type):
            drawImage(type) { NSWorkspace.shared.icon(for: type) }
        case .symbol, .blank:
            let shape = NSBezierPath(roundedRect: iconRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
            Theme.color(.key).setFill()
            shape.fill()
            Theme.color(.keyBorder).setStroke()
            shape.stroke()
            if case .symbol(let name) = row.icon {
                drawSymbol(name, pointSize: 14, color: Theme.color(.fg), centeredIn: iconRect)
            }
        }

        var accessory = row.accessory
        if isSelected && isAltHeld, let secondary = row.secondary {
            accessory = .pill(secondary.label)
        }
        let right = accessory.draw(rightEdge: bounds.width - 18, midY: midY)
        let left: CGFloat = 18 + 28 + 12
        let available = max(0, right - 12 - left)

        let labelFont = Theme.font(.title)
        let label = NSMutableAttributedString(attributedString: attributed(row.label, font: labelFont, color: Theme.color(hasAction ? .fg : .muted)))
        for highlight in row.highlights {
            label.addAttributes(
                [.foregroundColor: Theme.color(.app), .font: Theme.font(.title, weight: .semibold)],
                range: NSRange(highlight, in: row.label)
            )
        }
        let labelWidth = min(ceil(label.size().width), available)
        label.drawTruncated(x: left, midY: midY, width: labelWidth)

        let detailWidth = available - labelWidth - 10
        if detailWidth > 24 {
            attributed(row.detail, font: Theme.font(.detail), color: Theme.toneColor(row.tone))
                .drawTruncated(x: left + labelWidth + 10, midY: midY, width: detailWidth)
        }
    }
}

final class EmptyStateView: NSView {
    var title = ""
    var text = ""

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let title = attributed(self.title, font: Theme.font(.title), color: Theme.color(.fg))
        let text = attributed(self.text, font: Theme.font(.detail), color: Theme.color(.muted))
        title.drawTruncated(x: 24, midY: bounds.midY - 12, width: bounds.width - 48)
        text.drawTruncated(x: 24, midY: bounds.midY + 14, width: bounds.width - 48)
    }
}

final class PreviewView: NSView {
    var preview: Preview?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        Theme.color(.line).setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
        guard let preview else { return }
        let lineHeight: CGFloat = 20
        let metaHeight = CGFloat(preview.lines.count) * lineHeight
        let contentRect = NSRect(x: 16, y: 14, width: bounds.width - 32, height: bounds.height - 28 - metaHeight - 12)

        if let image = preview.image {
            let shape = NSBezierPath(roundedRect: contentRect.insetBy(dx: 0.5, dy: 0.5), xRadius: Theme.tokens.radius(.row), yRadius: Theme.tokens.radius(.row))
            Theme.color(.key).setFill()
            shape.fill()
            Theme.color(.keyBorder).setStroke()
            shape.stroke()
            let box = contentRect.insetBy(dx: 8, dy: 8)
            let scale = min(box.width / image.size.width, box.height / image.size.height, 1)
            let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(
                in: NSRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil
            )
        } else if let text = preview.text {
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byCharWrapping
            style.minimumLineHeight = 19
            style.maximumLineHeight = 19
            NSAttributedString(string: text, attributes: [.font: Theme.monospacedFont(.small), .foregroundColor: Theme.color(.fg), .paragraphStyle: style])
                .draw(with: contentRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
        for (index, line) in preview.lines.enumerated() {
            attributed(line, font: Theme.font(.small), color: Theme.color(.muted))
                .drawTruncated(x: 16, midY: bounds.height - 14 - metaHeight + CGFloat(index) * lineHeight + lineHeight / 2, width: bounds.width - 32)
        }
    }
}

final class DetailPaneView: NSView {
    static let padding: CGFloat = 14
    var blocks: [DetailBlock] = []
    var tone = "app"

    override var isFlipped: Bool { true }

    static func height(of block: DetailBlock) -> CGFloat {
        switch block {
        case .heading: 28
        case .label: 24
        case .meter: 38
        case .separator: 13
        }
    }

    static func height(for blocks: [DetailBlock]) -> CGFloat {
        blocks.map(height(of:)).reduce(0, +) + padding * 2
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.color(.line).setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
        let left: CGFloat = 16
        let width = bounds.width - 32
        var y = DetailPaneView.padding
        func pair(_ title: String, _ text: String, titleColor: NSColor, textColor: NSColor, midY: CGFloat) {
            let value = attributed(text, font: Theme.font(.body), color: textColor)
            let valueWidth = min(ceil(value.size().width), width * 0.6)
            value.drawTruncated(x: left + width - valueWidth, midY: midY, width: valueWidth)
            attributed(title, font: Theme.font(.body), color: titleColor).drawTruncated(x: left, midY: midY, width: width - valueWidth - 12)
        }
        for block in blocks {
            let height = DetailPaneView.height(of: block)
            switch block {
            case .heading(let text):
                attributed(text, font: Theme.font(.small, weight: .semibold), color: Theme.color(.muted)).drawTruncated(x: left, midY: y + height - 10, width: width)
            case .label(let title, let text):
                pair(title, text, titleColor: Theme.color(.muted), textColor: Theme.color(.fg), midY: y + height / 2)
            case .meter(let title, let text, let value):
                pair(title, text, titleColor: Theme.color(.fg), textColor: Theme.color(.muted), midY: y + 10)
                let track = NSRect(x: left, y: y + 23, width: width, height: 6)
                Theme.color(.selection).setFill()
                NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
                let filled = track.width * min(max(value, 0), 1)
                if filled > 0 {
                    Theme.toneColor(tone).setFill()
                    NSBezierPath(roundedRect: NSRect(x: left, y: track.minY, width: max(filled, 6), height: 6), xRadius: 3, yRadius: 3).fill()
                }
            case .separator:
                Theme.color(.line).setFill()
                NSRect(x: left, y: y + 6, width: width, height: 1).fill()
            }
            y += height
        }
    }
}

final class FooterView: NSView {
    static let height: CGFloat = 37
    var screen = Screen()

    override var isFlipped: Bool { true }

    static func height(for screen: Screen, width: CGFloat) -> CGFloat {
        guard let banner = screen.banner else { return height }
        let message = attributed(banner.message, font: Theme.font(.small), color: .clear)
        let rect = message.boundingRect(with: NSSize(width: width - 28 - 26 - 190, height: 1000), options: [.usesLineFragmentOrigin])
        return max(height, ceil(rect.height) + 20)
    }

    private func drawHints(_ hints: [(label: String, keys: [String])], midY: CGFloat) -> CGFloat {
        var edge = bounds.width - 14
        for hint in hints.reversed() {
            for key in hint.keys.reversed() {
                edge -= Accessory.drawKeycap(key, rightEdge: edge, midY: midY) + (key == hint.keys.first ? 0 : 4)
            }
            edge -= 6
            let label = attributed(hint.label, font: Theme.font(.small), color: Theme.color(.muted))
            let width = ceil(label.size().width)
            label.drawTruncated(x: edge - width, midY: midY, width: width)
            edge -= width + 14
        }
        return edge
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.color(.line).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        let midY = bounds.midY + 0.5

        if let banner = screen.banner {
            drawSymbol("exclamationmark.triangle", pointSize: 13, color: Theme.color(.warn), centeredIn: NSRect(x: 14, y: midY - 8, width: 16, height: 16))
            var hints: [(label: String, keys: [String])] = []
            if let action = banner.action { hints.append((action.label, ["\u{21B5}"])) }
            hints.append(("Dismiss", ["esc"]))
            let edge = drawHints(hints, midY: midY)
            let text = attributed(banner.message, font: Theme.font(.small), color: Theme.color(.warn))
            text.draw(with: NSRect(x: 40, y: 10, width: edge - 40 - 10, height: bounds.height - 20), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            return
        }

        var hints: [(label: String, keys: [String])] = []
        let footer: String
        var monospaced = false
        if let retryLabel = screen.retryLabel {
            hints.append((retryLabel, ["\u{21B5}"]))
            footer = screen.providerFooter ?? ""
            monospaced = true
        } else {
            let row = screen.rows[screen.selection]
            footer = row.footer
            monospaced = row.footerMonospaced
            if screen.isAltHeld, let secondary = row.secondary {
                hints.append((secondary.label, ["\u{2325}", "\u{21B5}"]))
            } else {
                if let primary = row.primary { hints.append((primary.label, ["\u{21B5}"])) }
                if let secondary = row.secondary { hints.append((secondary.label, ["\u{2325}", "\u{21B5}"])) }
            }
        }
        let edge = drawHints(hints, midY: midY)
        let font = monospaced ? Theme.monospacedFont(.small) : Theme.font(.small)
        attributed(footer, font: font, color: Theme.color(.muted)).drawTruncated(x: 14, midY: midY, width: edge - 14 - 4)
    }
}

final class PanelContentView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    static let width: CGFloat = 720
    static let fieldHeight: CGFloat = 56
    static let listLimit: CGFloat = 364
    static let previewListWidth: CGFloat = 330
    static let detailListWidth: CGFloat = 400

    let field = NSTextField()
    let scrollView = OverlayScrollView()
    let tableView = NSTableView()
    let emptyState = EmptyStateView()
    let previewView = PreviewView()
    let detailView = DetailPaneView()
    let footerView = FooterView()
    var screen = Screen()
    var onClick: ((Int) -> Void)?
    private var chipRect = NSRect.zero

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: PanelContentView.width, height: PanelContentView.fieldHeight))

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = Theme.font(.field)
        field.textColor = Theme.color(.fg)
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        addSubview(field)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("row"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.style = .plain
        tableView.headerView = nil
        tableView.rowHeight = RowCell.height
        tableView.intercellSpacing = .zero
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .none
        tableView.focusRingType = .none
        tableView.refusesFirstResponder = true
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(clicked)
        scrollView.documentView = tableView
        scrollView.drawsBackground = false
        let scroller = ThemedScroller()
        scroller.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: scroller))
        scrollView.verticalScroller = scroller
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        addSubview(scrollView)
        addSubview(emptyState)
        addSubview(previewView)
        addSubview(detailView)
        addSubview(footerView)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func clicked() {
        if tableView.clickedRow >= 0 { onClick?(tableView.clickedRow) }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { screen.rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row index: Int) -> NSView? {
        let cell = RowCell()
        cell.row = screen.rows[index]
        cell.isSelected = index == screen.selection
        cell.isAltHeld = screen.isAltHeld
        return cell
    }

    func apply(_ screen: Screen, rowsChanged: Bool) -> CGFloat {
        let previous = self.screen.selection
        self.screen = screen

        let chipText = screen.chip.map { attributed($0.text, font: Theme.font(.body, weight: .semibold), color: .clear) }
        var fieldX: CGFloat = 50
        if let chipText {
            let width = ceil(chipText.size().width) + 16
            chipRect = NSRect(x: 50, y: (PanelContentView.fieldHeight - 22) / 2, width: width, height: 22)
            fieldX = chipRect.maxX + 12
        } else {
            chipRect = .zero
        }
        field.frame = NSRect(x: fieldX, y: 14, width: PanelContentView.width - 18 - fieldX, height: 28)
        field.placeholderAttributedString = attributed(screen.placeholder, font: Theme.font(.field), color: Theme.color(.muted))

        var listWidth = PanelContentView.width
        if screen.preview != nil { listWidth = PanelContentView.previewListWidth }
        if screen.detail != nil { listWidth = PanelContentView.detailListWidth }
        var bodyHeight: CGFloat = 0
        if !screen.rows.isEmpty {
            bodyHeight = min(CGFloat(screen.rows.count) * RowCell.height + 12, PanelContentView.listLimit)
            if screen.preview != nil { bodyHeight = max(bodyHeight, 230) }
            if let detail = screen.detail { bodyHeight = min(max(bodyHeight, DetailPaneView.height(for: detail.blocks)), PanelContentView.listLimit) }
        } else if screen.emptyState != nil {
            bodyHeight = 96
        }
        let bodyY = PanelContentView.fieldHeight + 1
        scrollView.isHidden = screen.rows.isEmpty
        scrollView.frame = NSRect(x: 0, y: bodyY, width: listWidth, height: bodyHeight)
        let overflows = CGFloat(screen.rows.count) * RowCell.height + 12 > bodyHeight
        tableView.tableColumns[0].width = listWidth - (overflows ? ThemedScroller.gutter : 0)
        emptyState.isHidden = screen.emptyState == nil || !screen.rows.isEmpty
        emptyState.frame = NSRect(x: 0, y: bodyY, width: PanelContentView.width, height: bodyHeight)
        if let state = screen.emptyState {
            emptyState.title = state.title
            emptyState.text = state.text
            emptyState.needsDisplay = true
        }
        previewView.isHidden = screen.preview == nil
        previewView.preview = screen.preview
        previewView.frame = NSRect(x: listWidth, y: bodyY, width: PanelContentView.width - listWidth, height: bodyHeight)
        previewView.needsDisplay = true
        detailView.isHidden = screen.detail == nil
        detailView.blocks = screen.detail?.blocks ?? []
        detailView.tone = screen.detail?.tone ?? "app"
        detailView.frame = previewView.frame
        detailView.needsDisplay = true

        var bottom = PanelContentView.fieldHeight
        if bodyHeight > 0 { bottom = bodyY + bodyHeight }
        footerView.screen = screen
        footerView.isHidden = screen.footerIsHidden
        if !screen.footerIsHidden {
            let height = FooterView.height(for: screen, width: PanelContentView.width)
            footerView.frame = NSRect(x: 0, y: bottom, width: PanelContentView.width, height: height)
            footerView.needsDisplay = true
            bottom += height
        }

        if rowsChanged {
            tableView.reloadData()
        } else {
            let changed = IndexSet([previous, screen.selection].filter { $0 < screen.rows.count })
            tableView.reloadData(forRowIndexes: changed, columnIndexes: IndexSet(integer: 0))
        }
        if !screen.rows.isEmpty { tableView.scrollRowToVisible(screen.selection) }
        needsDisplay = true
        return bottom
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = Theme.tokens.radius(.panel)
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        Theme.color(.bg).setFill()
        shape.fill()
        Theme.color(.keyBorder).setStroke()
        shape.stroke()

        drawSymbol("magnifyingglass", pointSize: 16, weight: .medium, color: Theme.color(.muted), centeredIn: NSRect(x: 18, y: (PanelContentView.fieldHeight - 20) / 2, width: 20, height: 20))
        if let chip = screen.chip {
            let chipShape = NSBezierPath(roundedRect: chipRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            Theme.color(.key).setFill()
            chipShape.fill()
            Theme.color(.keyBorder).setStroke()
            chipShape.stroke()
            attributed(chip.text, font: Theme.font(.body, weight: .semibold), color: Theme.toneColor(chip.tone))
                .drawTruncated(x: chipRect.minX + 8, midY: chipRect.midY, width: chipRect.width - 16)
        }
        if !scrollView.isHidden || !emptyState.isHidden {
            Theme.color(.line).setFill()
            NSRect(x: 0, y: PanelContentView.fieldHeight, width: bounds.width, height: 1).fill()
        }
    }
}
