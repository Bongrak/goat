import Foundation
import Observation

/// One searchable conversation message (jump target ID + visible text).
public struct ConversationFindEntry: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }

    public init(message: ThreadMessageItem) {
        self.id = message.id
        self.text = message.body
    }
}

/// One occurrence of a search query inside a conversation message, in conversation order.
public struct ConversationFindMatch: Identifiable, Sendable, Equatable, Hashable {
    public let entryId: String
    public let occurrence: Int
    /// Character offset in `plain`.
    public let offset: Int
    /// Character length in `plain`.
    public let length: Int
    public let plain: String

    public var id: String { "\(entryId)#\(occurrence)" }

    public init(
        entryId: String,
        occurrence: Int,
        offset: Int,
        length: Int,
        plain: String
    ) {
        self.entryId = entryId
        self.occurrence = occurrence
        self.offset = offset
        self.length = length
        self.plain = plain
    }
}

/// Single-line contextual excerpt around a match for the find bar.
public struct ConversationFindExcerpt: Sendable, Equatable {
    public let before: String
    public let match: String
    public let after: String

    public init(before: String, match: String, after: String) {
        self.before = before
        self.match = match
        self.after = after
    }
}

/// Pagination metadata when a conversation still has unloaded older history.
public struct ConversationFindOlderHistory: Sendable, Equatable {
    public let hasMore: Bool
    public let isLoading: Bool

    public init(hasMore: Bool, isLoading: Bool = false) {
        self.hasMore = hasMore
        self.isLoading = isLoading
    }
}

/// Pure, deterministic conversation find engine matching RN `conversationFindMatches.ts`
/// and `packages/goat2-client/src/shared/threadSearch.ts`.
public enum ConversationFindEngine {
    public static let defaultExcerptRadius: Int = 32

    /// Strips lightweight markdown chrome so search matches what the reader sees.
    public static func plainFindText(_ markdown: String) -> String {
        guard !markdown.isEmpty else { return "" }
        var text = markdown
        text = replacing(text, pattern: #"(?m)^[ \t]*(?:```|~~~)[^\n]*(?:\n|$)"#, with: "")
        text = replacing(text, pattern: #"!\[([^\]]*)\]\([^)]*\)"#, with: "$1")
        text = replacing(text, pattern: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1")
        text = replacing(text, pattern: #"(?m)^[ \t]{0,3}(?:#{1,6}[ \t]+|>[ \t]?)"#, with: "")
        text = replacing(text, pattern: #"\*\*|__|~~|`"#, with: "")
        return text
    }

    /// Folds one extended grapheme cluster for case-insensitive, apostrophe-tolerant,
    /// Greek sigma / Turkish dotted-I / Unicode Hangul-safe matching without shifting offsets.
    public static func foldCharacter(_ character: Character) -> Character {
        switch character {
        case "\u{2018}", "\u{2019}":
            return "'"
        case "ς":
            return "σ"
        case "İ", "i\u{0307}", "I\u{0307}":
            return "i"
        default:
            let lowered = String(character).lowercased()
            if lowered == "i\u{0307}" {
                return "i"
            }
            if lowered.count == 1, let single = lowered.first {
                return single == "ς" ? "σ" : single
            }
            return character
        }
    }

    /// Returns non-overlapping character offsets of `query` in `text`.
    public static func findOccurrences(in text: String, query: String) -> [(offset: Int, length: Int)] {
        guard !text.isEmpty, !query.isEmpty else { return [] }
        let foldedText = Array(text).map(foldCharacter)
        let foldedQuery = Array(query).map(foldCharacter)
        let queryCount = foldedQuery.count
        guard queryCount > 0, foldedText.count >= queryCount else { return [] }

        var results: [(offset: Int, length: Int)] = []
        var cursor = 0
        let limit = foldedText.count - queryCount
        while cursor <= limit {
            var matched = true
            for idx in 0..<queryCount {
                if foldedText[cursor + idx] != foldedQuery[idx] {
                    matched = false
                    break
                }
            }
            if matched {
                results.append((offset: cursor, length: queryCount))
                cursor += queryCount
            } else {
                cursor += 1
            }
        }
        return results
    }

    /// Finds every occurrence of `query` across `entries` in conversation order.
    public static func findMatches(
        in entries: [ConversationFindEntry],
        query: String
    ) -> [ConversationFindMatch] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        var matches: [ConversationFindMatch] = []
        for entry in entries where !entry.text.isEmpty {
            let plain = plainFindText(entry.text)
            let occurrences = findOccurrences(in: plain, query: query)
            for (index, item) in occurrences.enumerated() {
                matches.append(
                    ConversationFindMatch(
                        entryId: entry.id,
                        occurrence: index,
                        offset: item.offset,
                        length: item.length,
                        plain: plain
                    )
                )
            }
        }
        return matches
    }

    /// Steps forward (`+1`) or backward (`-1`) across `count` matches with wrap-around at both ends.
    public static func stepIndex(current: Int, count: Int, delta: Int) -> Int {
        guard count > 0 else { return 0 }
        return (((current + delta) % count) + count) % count
    }

    /// Extracts a single-line contextual excerpt around `match`.
    public static func excerpt(
        for match: ConversationFindMatch,
        radius: Int = defaultExcerptRadius
    ) -> ConversationFindExcerpt {
        let characters = Array(match.plain)
        let total = characters.count
        let clampedRadius = max(0, radius)
        let matchStart = min(max(0, match.offset), total)
        let matchEnd = min(max(matchStart, match.offset + match.length), total)
        let start = max(0, matchStart - clampedRadius)
        let end = min(total, matchEnd + clampedRadius)

        func flatten(_ slice: ArraySlice<Character>) -> String {
            let raw = String(slice)
            return replacing(raw, pattern: #"\s+"#, with: " ")
        }

        let before = (start > 0 ? "…" : "") + flatten(characters[start..<matchStart])
        let highlighted = flatten(characters[matchStart..<matchEnd])
        let after = flatten(characters[matchEnd..<end]) + (end < total ? "…" : "")
        return ConversationFindExcerpt(before: before, match: highlighted, after: after)
    }

    private static func replacing(_ input: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: template)
    }
}

/// `@Observable` ViewModel owning in-thread conversation search state, match navigation,
/// wrap-around stepping, and history-start selection.
@Observable
@MainActor
public final class ConversationFindViewModel {
    public private(set) var isOpen: Bool
    public private(set) var openGeneration: Int = 0
    public var query: String {
        didSet {
            if query != oldValue {
                startEntryID = nil
                recomputeMatches(preservingSelection: false)
            }
        }
    }
    public private(set) var entries: [ConversationFindEntry]
    public private(set) var matches: [ConversationFindMatch] = []
    public private(set) var activeIndex: Int = 0

    private var selectedAnchor: (query: String, entryId: String, occurrence: Int)?
    private var startEntryID: String?

    public init(
        entries: [ConversationFindEntry] = [],
        initialQuery: String = "",
        isOpen: Bool = true
    ) {
        self.entries = entries
        self.query = initialQuery
        self.isOpen = isOpen
        recomputeMatches(preservingSelection: false)
    }

    public convenience init(
        messages: [ThreadMessageItem],
        initialQuery: String = "",
        isOpen: Bool = true
    ) {
        self.init(
            entries: messages.filter { !$0.body.isEmpty }.map(ConversationFindEntry.init(message:)),
            initialQuery: initialQuery,
            isOpen: isOpen
        )
    }

    public var hasQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var activeMatch: ConversationFindMatch? {
        guard matches.indices.contains(activeIndex) else { return nil }
        return matches[activeIndex]
    }

    public var activeExcerpt: ConversationFindExcerpt? {
        activeMatch.map { ConversationFindEngine.excerpt(for: $0) }
    }

    /// Human-readable match counter (`"3 of 12"`, `"0 of 0"`, or `""` when query is empty).
    public var counterLabel: String {
        guard hasQuery else { return "" }
        guard !matches.isEmpty else { return "0 of 0" }
        return "\(activeIndex + 1) of \(matches.count)"
    }

    /// Compact slash counter (`"3/12"`, `"0/0"`, or `""` when query is empty).
    public var compactCounterLabel: String {
        guard hasQuery else { return "" }
        guard !matches.isEmpty else { return "0/0" }
        return "\(activeIndex + 1)/\(matches.count)"
    }

    public func statusMessage(hasOlderHistory: Bool) -> String? {
        guard hasQuery, matches.isEmpty else { return nil }
        return hasOlderHistory ? "No results in loaded messages" : "No results"
    }

    // MARK: - Actions

    public func open(initialQuery: String? = nil, startEntryID: String? = nil) {
        isOpen = true
        openGeneration += 1
        self.startEntryID = startEntryID
        if let initialQuery {
            query = initialQuery
            self.startEntryID = startEntryID
            recomputeMatches(preservingSelection: false)
        } else {
            recomputeMatches(preservingSelection: true)
        }
    }

    public func close() {
        isOpen = false
        query = ""
        selectedAnchor = nil
        startEntryID = nil
        matches = []
        activeIndex = 0
    }

    public func clearQuery() {
        query = ""
    }

    public func updateQuery(_ nextQuery: String) {
        query = nextQuery
    }

    public func updateEntries(_ nextEntries: [ConversationFindEntry]) {
        entries = nextEntries
        recomputeMatches(preservingSelection: true)
    }

    @discardableResult
    public func stepNext() -> ConversationFindMatch? {
        step(by: 1)
    }

    @discardableResult
    public func stepPrevious() -> ConversationFindMatch? {
        step(by: -1)
    }

    @discardableResult
    public func selectMatch(at index: Int) -> ConversationFindMatch? {
        guard matches.indices.contains(index) else { return nil }
        activeIndex = index
        let match = matches[index]
        selectedAnchor = (query: query, entryId: match.entryId, occurrence: match.occurrence)
        return match
    }

    @discardableResult
    private func step(by delta: Int) -> ConversationFindMatch? {
        guard !matches.isEmpty else { return nil }
        let nextIndex = ConversationFindEngine.stepIndex(
            current: activeIndex,
            count: matches.count,
            delta: delta
        )
        return selectMatch(at: nextIndex)
    }

    private func recomputeMatches(preservingSelection: Bool) {
        let computed = ConversationFindEngine.findMatches(in: entries, query: query)
        matches = computed
        guard !computed.isEmpty else {
            activeIndex = 0
            selectedAnchor = nil
            return
        }

        if preservingSelection,
           let anchor = selectedAnchor,
           anchor.query == query,
           let preserved = computed.firstIndex(where: {
               $0.entryId == anchor.entryId && $0.occurrence == anchor.occurrence
           }) {
            activeIndex = preserved
            return
        }

        if let startEntryID,
           let startIndex = computed.firstIndex(where: { $0.entryId == startEntryID }) {
            activeIndex = startIndex
            let match = computed[startIndex]
            selectedAnchor = (query: query, entryId: match.entryId, occurrence: match.occurrence)
            return
        }

        // Default to the newest match (nearest the bottom of a conversation), matching RN.
        activeIndex = computed.count - 1
        let newest = computed[activeIndex]
        selectedAnchor = (query: query, entryId: newest.entryId, occurrence: newest.occurrence)
    }
}
