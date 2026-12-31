import Foundation

/// Parsed representation of a Plume Mail Search 2.0 structured query.
///
/// Parity model with Rust `plume_core::search::StructuredSearchQuery`.
public struct StructuredSearchQuery: Codable, Sendable, Equatable {
    public var from: [String]
    public var to: [String]
    public var hasAttachment: Bool?
    public var isRead: Bool?
    public var isStarred: Bool?
    public var isVip: Bool?
    public var isPinned: Bool?
    public var isMuted: Bool?
    public var category: MailCategory?
    public var labels: [String]
    public var afterDate: String?
    public var afterTs: Int64?
    public var beforeDate: String?
    public var beforeTs: Int64?
    public var account: String?
    public var textTerms: [String]

    enum CodingKeys: String, CodingKey {
        case from
        case to
        case hasAttachment = "has_attachment"
        case isRead = "is_read"
        case isStarred = "is_starred"
        case isVip = "is_vip"
        case isPinned = "is_pinned"
        case isMuted = "is_muted"
        case category
        case labels
        case afterDate = "after_date"
        case afterTs = "after_ts"
        case beforeDate = "before_date"
        case beforeTs = "before_ts"
        case account
        case textTerms = "text_terms"
    }

    public init(
        from: [String] = [],
        to: [String] = [],
        hasAttachment: Bool? = nil,
        isRead: Bool? = nil,
        isStarred: Bool? = nil,
        isVip: Bool? = nil,
        isPinned: Bool? = nil,
        isMuted: Bool? = nil,
        category: MailCategory? = nil,
        labels: [String] = [],
        afterDate: String? = nil,
        afterTs: Int64? = nil,
        beforeDate: String? = nil,
        beforeTs: Int64? = nil,
        account: String? = nil,
        textTerms: [String] = []
    ) {
        self.from = from
        self.to = to
        self.hasAttachment = hasAttachment
        self.isRead = isRead
        self.isStarred = isStarred
        self.isVip = isVip
        self.isPinned = isPinned
        self.isMuted = isMuted
        self.category = category
        self.labels = labels
        self.afterDate = afterDate
        self.afterTs = afterTs
        self.beforeDate = beforeDate
        self.beforeTs = beforeTs
        self.account = account
        self.textTerms = textTerms
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.from = try c.decodeIfPresent([String].self, forKey: .from) ?? []
        self.to = try c.decodeIfPresent([String].self, forKey: .to) ?? []
        self.hasAttachment = try c.decodeIfPresent(Bool.self, forKey: .hasAttachment)
        self.isRead = try c.decodeIfPresent(Bool.self, forKey: .isRead)
        self.isStarred = try c.decodeIfPresent(Bool.self, forKey: .isStarred)
        self.isVip = try c.decodeIfPresent(Bool.self, forKey: .isVip)
        self.isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned)
        self.isMuted = try c.decodeIfPresent(Bool.self, forKey: .isMuted)
        self.category = try c.decodeIfPresent(MailCategory.self, forKey: .category)
        self.labels = try c.decodeIfPresent([String].self, forKey: .labels) ?? []
        self.afterDate = try c.decodeIfPresent(String.self, forKey: .afterDate)
        self.afterTs = try c.decodeIfPresent(Int64.self, forKey: .afterTs)
        self.beforeDate = try c.decodeIfPresent(String.self, forKey: .beforeDate)
        self.beforeTs = try c.decodeIfPresent(Int64.self, forKey: .beforeTs)
        self.account = try c.decodeIfPresent(String.self, forKey: .account)
        self.textTerms = try c.decodeIfPresent([String].self, forKey: .textTerms) ?? []
    }

    public var isEmpty: Bool {
        !hasStructuredFilters && textTerms.isEmpty
    }

    public var hasStructuredFilters: Bool {
        !from.isEmpty
            || !to.isEmpty
            || hasAttachment != nil
            || isRead != nil
            || isStarred != nil
            || isVip != nil
            || isPinned != nil
            || isMuted != nil
            || category != nil
            || !labels.isEmpty
            || afterDate != nil
            || afterTs != nil
            || beforeDate != nil
            || beforeTs != nil
            || account != nil
    }

    public mutating func normalize() {
        from = from.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        to = to.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        labels = labels.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        textTerms = textTerms.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if let rawAccount = account?.trimmingCharacters(in: .whitespacesAndNewlines), !rawAccount.isEmpty {
            account = rawAccount
        } else {
            account = nil
        }
        if let rawAfter = afterDate {
            if let parsed = SearchQueryParser.parseUTCDate(rawAfter) {
                afterDate = parsed.canonical
                afterTs = parsed.startTs
            } else {
                afterDate = nil
                afterTs = nil
            }
        }
        if let rawBefore = beforeDate {
            if let parsed = SearchQueryParser.parseUTCDate(rawBefore) {
                beforeDate = parsed.canonical
                beforeTs = parsed.endTs
            } else {
                beforeDate = nil
                beforeTs = nil
            }
        }
    }

    public func toQueryString() -> String {
        var parts: [String] = []

        for sender in from {
            let trimmed = sender.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append(Self.formatOperator("from", value: trimmed))
            }
        }
        for recipient in to {
            let trimmed = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append(Self.formatOperator("to", value: trimmed))
            }
        }
        if hasAttachment == true {
            parts.append("has:attachment")
        }
        if let isRead {
            parts.append(isRead ? "is:read" : "is:unread")
        }
        if isStarred == true {
            parts.append("is:starred")
        }
        if isVip == true {
            parts.append("is:vip")
        }
        if isPinned == true {
            parts.append("is:pinned")
        }
        if isMuted == true {
            parts.append("is:muted")
        }
        if let category {
            parts.append("category:\(category.rawValue)")
        }
        for label in labels {
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append(Self.formatOperator("label", value: trimmed))
            }
        }
        if let after = afterDate?.trimmingCharacters(in: .whitespacesAndNewlines), !after.isEmpty {
            parts.append("after:\(after)")
        }
        if let before = beforeDate?.trimmingCharacters(in: .whitespacesAndNewlines), !before.isEmpty {
            parts.append("before:\(before)")
        }
        if let account = account?.trimmingCharacters(in: .whitespacesAndNewlines), !account.isEmpty {
            parts.append(Self.formatOperator("account", value: account))
        }
        for term in textTerms {
            let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append(Self.formatTextTerm(trimmed))
            }
        }

        return parts.joined(separator: " ")
    }

    private static func formatOperator(_ key: String, value: String) -> String {
        "\(key):\(formatValue(value))"
    }

    private static func looksLikeOperatorToken(_ term: String) -> Bool {
        guard let colonIdx = term.firstIndex(of: ":") else { return false }
        let key = term[..<colonIdx].lowercased()
        let val = term[term.index(after: colonIdx)...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !val.isEmpty else { return false }
        switch key {
        case "from", "to", "has", "is", "category", "label", "after", "before", "account":
            return true
        default:
            return false
        }
    }

    private static func formatTextTerm(_ term: String) -> String {
        if looksLikeOperatorToken(term) {
            let escaped = term
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escaped)\""
        }
        return formatValue(term)
    }

    private static func formatValue(_ value: String) -> String {
        let needsQuotes = value.contains { $0.isWhitespace || $0 == "\"" }
        guard needsQuotes else { return value }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}

/// RPC response payload for `ai.parse_search`.
public struct AiParseSearchResult: Codable, Sendable, Equatable {
    public var structuredQuery: String
    public var parsed: StructuredSearchQuery
    public var explanation: String

    enum CodingKeys: String, CodingKey {
        case structuredQuery = "structured_query"
        case parsed
        case explanation
    }

    public init(structuredQuery: String, parsed: StructuredSearchQuery, explanation: String) {
        self.structuredQuery = structuredQuery
        self.parsed = parsed
        self.explanation = explanation
    }
}

/// Interactive filter chip extracted from a `StructuredSearchQuery`.
public struct SearchFilterChip: Identifiable, Sendable, Equatable, Hashable {
    public enum Kind: String, Sendable, Equatable, Hashable, CaseIterable {
        case from
        case to
        case hasAttachment
        case readState
        case starred
        case vip
        case pinned
        case muted
        case category
        case label
        case after
        case before
        case account
    }

    public let id: String
    public var kind: Kind
    public var value: String
    public var occurrenceIndex: Int

    public init(kind: Kind, value: String, occurrenceIndex: Int = 0) {
        self.kind = kind
        self.value = value
        self.occurrenceIndex = occurrenceIndex
        switch kind {
        case .from, .to, .label:
            self.id = "\(kind.rawValue):\(occurrenceIndex):\(value)"
        case .muted:
            self.id = "is:muted"
        default:
            self.id = kind.rawValue
        }
    }

    public var systemImage: String {
        switch kind {
        case .from: "person"
        case .to: "arrow.turn.up.right"
        case .hasAttachment: "paperclip"
        case .readState: value == "read" ? "envelope.open" : "envelope.badge"
        case .starred: "star.fill"
        case .vip: "crown.fill"
        case .pinned: "pin.fill"
        case .muted: "bell.slash.fill"
        case .category: "tag"
        case .label: "tag.fill"
        case .after: "calendar"
        case .before: "calendar.badge.clock"
        case .account: "at"
        }
    }

    public func localizedLabel(localeCode: String, accountDisplayName: String? = nil) -> String {
        switch kind {
        case .from:
            return L10n.format("search.chip.from", localeCode: localeCode, value)
        case .to:
            return L10n.format("search.chip.to", localeCode: localeCode, value)
        case .hasAttachment:
            return L10n.string("search.chip.has_attachment", localeCode: localeCode)
        case .readState:
            return L10n.string(value == "read" ? "search.chip.read" : "search.chip.unread", localeCode: localeCode)
        case .starred:
            return L10n.string("search.chip.starred", localeCode: localeCode)
        case .vip:
            return L10n.string("search.chip.vip", localeCode: localeCode)
        case .pinned:
            return L10n.string("search.chip.pinned", localeCode: localeCode)
        case .muted:
            return L10n.string("search.chip.muted", localeCode: localeCode)
        case .category:
            let catTitle = MailCategory(rawValue: value)?.localizedTitle(localeCode: localeCode) ?? value
            return L10n.format("search.chip.category", localeCode: localeCode, catTitle)
        case .label:
            return L10n.format("labels.filter_chip", localeCode: localeCode, value)
        case .after:
            return L10n.format("search.chip.after", localeCode: localeCode, value)
        case .before:
            return L10n.format("search.chip.before", localeCode: localeCode, value)
        case .account:
            let label = accountDisplayName ?? value
            return L10n.format("search.chip.account", localeCode: localeCode, label)
        }
    }
}
