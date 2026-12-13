import Foundation

public struct SearchCandidate: Equatable {
    public enum Kind: Equatable {
        case app, menu, option, other
    }

    public var kind: Kind
    public var label: String
    public var depth: Int
    public var order: Int
    public var isImportant: Bool
    public var isTopLevel: Bool
    var lowercasedLabel: String
    var nameText: String
    var descriptionWords: [String]

    public init(
        kind: Kind,
        label: String,
        leaf: String = "",
        aliases: String = "",
        subtitle: String = "",
        description: String = "",
        depth: Int,
        order: Int,
        isImportant: Bool = false,
        isTopLevel: Bool = false
    ) {
        self.kind = kind
        self.label = label
        self.depth = depth
        self.order = order
        self.isImportant = isImportant
        self.isTopLevel = isTopLevel
        lowercasedLabel = label.lowercased()
        nameText = [label, leaf, aliases, subtitle].joined(separator: " ").lowercased()
        descriptionWords = description.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }
}

public struct SearchHit: Equatable {
    public var index: Int
    public var labelRanges: [Range<String.Index>]
}

public enum Search {
    public static let resultLimit = 60

    public static func rank(_ candidates: [SearchCandidate], query: String, limit: Int = resultLimit) -> [SearchHit] {
        let needle = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let terms = needle.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return [] }

        var ranked: [(index: Int, rank: Int)] = []
        for (index, candidate) in candidates.enumerated() {
            guard terms.allSatisfy({ candidate.nameText.contains($0) || candidate.descriptionWords.contains($0) }) else { continue }
            let labelWords = candidate.lowercasedLabel.split(whereSeparator: \.isWhitespace).map(String.init)
            var score = 80
            if candidate.lowercasedLabel == needle {
                score = candidate.isTopLevel ? 2 : 0
            } else if candidate.kind == .app && labelWords.contains(needle) {
                score = 0
            } else if candidate.lowercasedLabel.hasPrefix(needle) {
                score = 10
            } else if candidate.kind == .app && labelWords.contains(where: { $0.hasPrefix(needle) }) {
                score = 12
            } else if candidate.lowercasedLabel.contains(needle) {
                score = 30
            } else if candidate.nameText.contains(needle) {
                score = 40
            } else if terms.allSatisfy({ candidate.descriptionWords.contains($0) }) {
                score = 60
            }
            if candidate.kind == .app { score -= 5 }
            if candidate.isImportant { score -= 1 }
            if candidate.kind == .option { score += 100 }
            let rank = score * 10_000_000 + candidate.depth * 100_000 + (candidate.kind == .menu ? 0 : 50_000) + candidate.order
            ranked.append((index, rank))
        }
        ranked.sort { $0.rank < $1.rank }
        return ranked.prefix(limit).map { entry in
            let label = candidates[entry.index].label
            return SearchHit(index: entry.index, labelRanges: terms.compactMap { label.range(of: $0, options: .caseInsensitive) })
        }
    }
}

extension MenuEntry {
    var searchCandidate: SearchCandidate {
        var searchKind = SearchCandidate.Kind.other
        if case .menu = kind { searchKind = .menu }
        return SearchCandidate(
            kind: searchKind,
            label: label,
            leaf: leafOfId,
            aliases: aliases,
            description: description,
            depth: depth,
            order: order,
            isImportant: isImportant,
            isTopLevel: parentId == nil
        )
    }

    private var leafOfId: String {
        let last = id.split(separator: ".").last.map(String.init) ?? id
        return last.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
    }
}

extension SettingEntry {
    public func searchCandidate(order: Int) -> SearchCandidate {
        func withoutHyphens(_ text: String) -> String {
            text.split(whereSeparator: \.isWhitespace).filter { $0.contains("-") }.joined(separator: " ").replacingOccurrences(of: "-", with: "")
        }
        return SearchCandidate(
            kind: isPane ? .other : .option,
            label: label,
            aliases: withoutHyphens(label),
            description: "\(words) \(withoutHyphens(words))",
            depth: 1,
            order: order,
            isTopLevel: true
        )
    }
}

extension MenuFile {
    public func topLevelSearchCandidates(apps: [AppEntry], settings: [SettingEntry]) -> [SearchCandidate] {
        entries.map(\.searchCandidate) + apps.enumerated().map { index, app in
            SearchCandidate(
                kind: .app,
                label: app.label,
                aliases: app.aliases,
                depth: 1,
                order: entries.count + index
            )
        } + settings.enumerated().map { $1.searchCandidate(order: entries.count + apps.count + $0) }
    }

    public func childSearchCandidates(of id: String) -> [SearchCandidate] {
        children(of: id).map(\.searchCandidate)
    }
}
