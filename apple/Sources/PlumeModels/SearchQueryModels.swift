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

/// Deterministic Search 2.0 query parser, date helper, and chip mutator.
public enum SearchQueryParser {
    private static let secondsPerDay: Int64 = 86_400

    private enum Token {
        case quotedPhrase(String)
        case word(raw: String, key: String?, value: String?)
    }

    /// Parses a raw search string into a `StructuredSearchQuery`.
    public static func parse(_ raw: String) -> StructuredSearchQuery {
        var out = StructuredSearchQuery()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return out }

        for token in tokenize(trimmed) {
            switch token {
            case .quotedPhrase(let phrase):
                let p = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
                if !p.isEmpty {
                    out.textTerms.append(p)
                }
            case .word(let rawTok, let key?, let val?):
                let keyLower = key.lowercased()
                let valTrimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                if valTrimmed.isEmpty {
                    out.textTerms.append(rawTok)
                    continue
                }
                switch keyLower {
                case "from":
                    out.from.append(valTrimmed)
                case "to":
                    out.to.append(valTrimmed)
                case "has":
                    switch valTrimmed.lowercased() {
                    case "attachment", "attachments", "file":
                        out.hasAttachment = true
                    default:
                        out.textTerms.append(rawTok)
                    }
                case "is":
                    switch valTrimmed.lowercased() {
                    case "unread":
                        out.isRead = false
                    case "read":
                        out.isRead = true
                    case "starred":
                        out.isStarred = true
                    case "vip":
                        out.isVip = true
                    case "pinned":
                        out.isPinned = true
                    case "muted":
                        out.isMuted = true
                    default:
                        out.textTerms.append(rawTok)
                    }
                case "category":
                    if let cat = parseCategoryAlias(valTrimmed) {
                        out.category = cat
                    } else {
                        out.textTerms.append(rawTok)
                    }
                case "label":
                    out.labels.append(valTrimmed)
                case "after":
                    if let parsed = parseUTCDate(valTrimmed) {
                        out.afterDate = parsed.canonical
                        out.afterTs = parsed.startTs
                    } else {
                        out.textTerms.append(rawTok)
                    }
                case "before":
                    if let parsed = parseUTCDate(valTrimmed) {
                        out.beforeDate = parsed.canonical
                        out.beforeTs = parsed.endTs
                    } else {
                        out.textTerms.append(rawTok)
                    }
                case "account":
                    out.account = valTrimmed
                default:
                    out.textTerms.append(rawTok)
                }
            case .word(let rawTok, _, _):
                if !rawTok.isEmpty {
                    out.textTerms.append(rawTok)
                }
            }
        }

        return out
    }

    /// Parses a UTC calendar date (`YYYY-MM-DD` or `YYYY/MM/DD`) into
    /// `(canonical_YYYY_MM_DD, start_of_day_00_00_00_utc, end_of_day_23_59_59_utc)`.
    public static func parseUTCDate(_ raw: String) -> (canonical: String, startTs: Int64, endTs: Int64)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let sep: Character
        if trimmed.contains("-") {
            sep = "-"
        } else if trimmed.contains("/") {
            sep = "/"
        } else {
            return nil
        }

        let parts = trimmed.split(separator: sep, omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        let yearStr = parts[0]
        let monthStr = parts[1]
        let dayStr = parts[2]

        guard yearStr.count == 4, yearStr.allSatisfy(\.isASCII), yearStr.allSatisfy(\.isNumber) else { return nil }
        guard (1...2).contains(monthStr.count), monthStr.allSatisfy(\.isASCII), monthStr.allSatisfy(\.isNumber) else { return nil }
        guard (1...2).contains(dayStr.count), dayStr.allSatisfy(\.isASCII), dayStr.allSatisfy(\.isNumber) else { return nil }

        guard let year = Int64(yearStr),
              let month = Int(monthStr),
              let day = Int(dayStr) else {
            return nil
        }
        guard (1...9999).contains(year), (1...12).contains(month) else { return nil }
        let maxDay = daysInMonth(year: year, month: month)
        guard day >= 1 && day <= maxDay else { return nil }

        let days = daysFromCivil(year: year, month: month, day: day)
        let (startTs, overflow1) = days.multipliedReportingOverflow(by: secondsPerDay)
        guard !overflow1 else { return nil }
        let (endTs, overflow2) = startTs.addingReportingOverflow(secondsPerDay - 1)
        guard !overflow2 else { return nil }

        let canonical = String(format: "%04lld-%02d-%02d", year, month, day)
        return (canonical, startTs, endTs)
    }

    /// Formats a UTC `YYYY-MM-DD` date string offset by `daysAgo` from `now`.
    public static func utcDateString(daysAgo: Int = 0, from now: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let target = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        let comps = calendar.dateComponents([.year, .month, .day], from: target)
        return String(
            format: "%04d-%02d-%02d",
            comps.year ?? 1970,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    /// Extracts interactive filter chips in deterministic display order.
    public static func extractChips(from query: StructuredSearchQuery) -> [SearchFilterChip] {
        var chips: [SearchFilterChip] = []
        for (idx, sender) in query.from.enumerated() {
            chips.append(SearchFilterChip(kind: .from, value: sender, occurrenceIndex: idx))
        }
        for (idx, recipient) in query.to.enumerated() {
            chips.append(SearchFilterChip(kind: .to, value: recipient, occurrenceIndex: idx))
        }
        if query.hasAttachment == true {
            chips.append(SearchFilterChip(kind: .hasAttachment, value: "true"))
        }
        if let isRead = query.isRead {
            chips.append(SearchFilterChip(kind: .readState, value: isRead ? "read" : "unread"))
        }
        if query.isStarred == true {
            chips.append(SearchFilterChip(kind: .starred, value: "true"))
        }
        if query.isVip == true {
            chips.append(SearchFilterChip(kind: .vip, value: "true"))
        }
        if query.isPinned == true {
            chips.append(SearchFilterChip(kind: .pinned, value: "true"))
        }
        if query.isMuted == true {
            chips.append(SearchFilterChip(kind: .muted, value: "true"))
        }
        if let category = query.category {
            chips.append(SearchFilterChip(kind: .category, value: category.rawValue))
        }
        for (idx, label) in query.labels.enumerated() {
            chips.append(SearchFilterChip(kind: .label, value: label, occurrenceIndex: idx))
        }
        if let after = query.afterDate {
            chips.append(SearchFilterChip(kind: .after, value: after))
        }
        if let before = query.beforeDate {
            chips.append(SearchFilterChip(kind: .before, value: before))
        }
        if let account = query.account {
            chips.append(SearchFilterChip(kind: .account, value: account))
        }
        return chips
    }

    public static func extractChips(from raw: String) -> [SearchFilterChip] {
        extractChips(from: parse(raw))
    }

    /// Adds or replaces a filter chip inside `raw` and returns the canonical query string.
    public static func applyingChip(_ chip: SearchFilterChip, to raw: String) -> String {
        var q = parse(raw)
        let trimmed = chip.value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch chip.kind {
        case .from:
            if !trimmed.isEmpty, !q.from.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                q.from.append(trimmed)
            }
        case .to:
            if !trimmed.isEmpty, !q.to.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                q.to.append(trimmed)
            }
        case .hasAttachment:
            q.hasAttachment = true
        case .readState:
            q.isRead = (trimmed.lowercased() == "read")
        case .starred:
            q.isStarred = true
        case .vip:
            q.isVip = true
        case .pinned:
            q.isPinned = true
        case .muted:
            q.isMuted = true
        case .category:
            if let cat = parseCategoryAlias(trimmed) {
                q.category = cat
            }
        case .label:
            if !trimmed.isEmpty, !q.labels.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                q.labels.append(trimmed)
            }
        case .after:
            if let parsed = parseUTCDate(trimmed) {
                q.afterDate = parsed.canonical
                q.afterTs = parsed.startTs
            }
        case .before:
            if let parsed = parseUTCDate(trimmed) {
                q.beforeDate = parsed.canonical
                q.beforeTs = parsed.endTs
            }
        case .account:
            if !trimmed.isEmpty {
                q.account = trimmed
            }
        }
        return q.toQueryString()
    }

    /// Updates a specific chip's value in `raw` (or removes it when `newValue` is blank).
    public static func updatingChip(_ oldChip: SearchFilterChip, newValue: String, in raw: String) -> String {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return removingChip(oldChip, from: raw)
        }
        var q = parse(raw)
        switch oldChip.kind {
        case .from:
            if q.from.indices.contains(oldChip.occurrenceIndex) {
                q.from[oldChip.occurrenceIndex] = trimmed
            } else if let idx = q.from.firstIndex(of: oldChip.value) {
                q.from[idx] = trimmed
            } else {
                q.from.append(trimmed)
            }
        case .to:
            if q.to.indices.contains(oldChip.occurrenceIndex) {
                q.to[oldChip.occurrenceIndex] = trimmed
            } else if let idx = q.to.firstIndex(of: oldChip.value) {
                q.to[idx] = trimmed
            } else {
                q.to.append(trimmed)
            }
        case .hasAttachment:
            q.hasAttachment = (trimmed.lowercased() != "false") ? true : nil
        case .readState:
            if trimmed.lowercased() == "read" {
                q.isRead = true
            } else if trimmed.lowercased() == "unread" {
                q.isRead = false
            }
        case .starred:
            q.isStarred = (trimmed.lowercased() != "false") ? true : nil
        case .vip:
            q.isVip = (trimmed.lowercased() != "false") ? true : nil
        case .pinned:
            q.isPinned = (trimmed.lowercased() != "false") ? true : nil
        case .muted:
            q.isMuted = (trimmed.lowercased() != "false") ? true : nil
        case .category:
            if let cat = parseCategoryAlias(trimmed) {
                q.category = cat
            }
        case .label:
            if q.labels.indices.contains(oldChip.occurrenceIndex) {
                q.labels[oldChip.occurrenceIndex] = trimmed
            } else if let idx = q.labels.firstIndex(of: oldChip.value) {
                q.labels[idx] = trimmed
            } else {
                q.labels.append(trimmed)
            }
        case .after:
            if let parsed = parseUTCDate(trimmed) {
                q.afterDate = parsed.canonical
                q.afterTs = parsed.startTs
            }
        case .before:
            if let parsed = parseUTCDate(trimmed) {
                q.beforeDate = parsed.canonical
                q.beforeTs = parsed.endTs
            }
        case .account:
            q.account = trimmed
        }
        return q.toQueryString()
    }

    /// Removes only the specified chip from `raw`, keeping all other operators and text terms intact.
    public static func removingChip(_ chip: SearchFilterChip, from raw: String) -> String {
        var q = parse(raw)
        switch chip.kind {
        case .from:
            if q.from.indices.contains(chip.occurrenceIndex) && q.from[chip.occurrenceIndex] == chip.value {
                q.from.remove(at: chip.occurrenceIndex)
            } else if let idx = q.from.firstIndex(of: chip.value) {
                q.from.remove(at: idx)
            }
        case .to:
            if q.to.indices.contains(chip.occurrenceIndex) && q.to[chip.occurrenceIndex] == chip.value {
                q.to.remove(at: chip.occurrenceIndex)
            } else if let idx = q.to.firstIndex(of: chip.value) {
                q.to.remove(at: idx)
            }
        case .hasAttachment:
            q.hasAttachment = nil
        case .readState:
            q.isRead = nil
        case .starred:
            q.isStarred = nil
        case .vip:
            q.isVip = nil
        case .pinned:
            q.isPinned = nil
        case .muted:
            q.isMuted = nil
        case .category:
            q.category = nil
        case .label:
            if q.labels.indices.contains(chip.occurrenceIndex) && q.labels[chip.occurrenceIndex] == chip.value {
                q.labels.remove(at: chip.occurrenceIndex)
            } else if let idx = q.labels.firstIndex(of: chip.value) {
                q.labels.remove(at: idx)
            }
        case .after:
            q.afterDate = nil
            q.afterTs = nil
        case .before:
            q.beforeDate = nil
            q.beforeTs = nil
        case .account:
            q.account = nil
        }
        return q.toQueryString()
    }

    // MARK: - Private Tokenizer & Date Math

    private static func tokenize(_ input: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(input)
        var i = 0

        while i < chars.count {
            if chars[i].isWhitespace {
                i += 1
                continue
            }

            if chars[i] == "\"" {
                i += 1
                let phrase = readQuoted(chars: chars, index: &i)
                if !phrase.isEmpty {
                    tokens.append(.quotedPhrase(phrase))
                }
                continue
            }

            var raw = ""
            var prefix = ""
            var foundColon = false

            while i < chars.count {
                let c = chars[i]
                if c.isWhitespace {
                    break
                }
                if c == ":" && !foundColon {
                    foundColon = true
                    raw.append(c)
                    i += 1
                    break
                }
                prefix.append(c)
                raw.append(c)
                i += 1
            }

            if !foundColon {
                tokens.append(.word(raw: raw, key: nil, value: nil))
                continue
            }

            var value = ""
            if i < chars.count && chars[i] == "\"" {
                i += 1
                let quoted = readQuoted(chars: chars, index: &i)
                raw.append("\"")
                raw.append(quoted)
                raw.append("\"")
                value = quoted
            } else if i < chars.count && !chars[i].isWhitespace {
                while i < chars.count && !chars[i].isWhitespace {
                    value.append(chars[i])
                    raw.append(chars[i])
                    i += 1
                }
            }

            tokens.append(.word(raw: raw, key: prefix, value: value))
        }

        return tokens
    }

    private static func readQuoted(chars: [Character], index i: inout Int) -> String {
        var out = ""
        while i < chars.count {
            let c = chars[i]
            i += 1
            if c == "\\" && i < chars.count && (chars[i] == "\"" || chars[i] == "\\") {
                out.append(chars[i])
                i += 1
                continue
            }
            if c == "\"" {
                break
            }
            out.append(c)
        }
        return out
    }

    private static func parseCategoryAlias(_ raw: String) -> MailCategory? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "primary", "main", "important", "主要", "重要":
            return .primary
        case "promotions", "promotion", "promo", "ads", "ad", "推广", "促销", "广告":
            return .promotions
        case "newsletters", "newsletter", "subscriptions", "subscription", "订阅", "通讯", "简报":
            return .newsletters
        case "updates", "update", "notifications", "notification", "更新", "通知", "动态":
            return .updates
        default:
            return nil
        }
    }

    private static func isLeapYear(_ year: Int64) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
    }

    private static func daysInMonth(year: Int64, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: 31
        case 4, 6, 9, 11: 30
        case 2: isLeapYear(year) ? 29 : 28
        default: 0
        }
    }

    private static func daysFromCivil(year: Int64, month: Int, day: Int) -> Int64 {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = UInt64(y - era * 400)
        let mAdj = UInt64(month > 2 ? month - 3 : month + 9)
        let doy = (153 * mAdj + 2) / 5 + UInt64(day) - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + Int64(doe) - 719_468
    }
}
