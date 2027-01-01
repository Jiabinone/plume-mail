import Foundation
import PlumeModels

// MARK: - Scoped RAG Time Window

/// Lookback time-window preset passed to `ai.ask_inbox` (`window_hours`).
public enum AskInboxTimeWindow: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all = "all"
    case last24h = "24h"
    case last7d = "7d"
    case last30d = "30d"

    public var id: String { rawValue }

    /// Hour lookback value expected by the Rust daemon (`nil` means unrestricted).
    public var windowHours: Int? {
        switch self {
        case .all: nil
        case .last24h: 24
        case .last7d: 168
        case .last30d: 720
        }
    }

    public func chipTitle(localeCode: String) -> String {
        AskInboxScopeL10n.string("ask_scope.window.\(rawValue)", localeCode: localeCode)
    }

    public func summaryTitle(localeCode: String) -> String? {
        switch self {
        case .all:
            return nil
        case .last24h, .last7d, .last30d:
            return AskInboxScopeL10n.string("ask_scope.summary.window.\(rawValue)", localeCode: localeCode)
        }
    }
}

// MARK: - Scoped RAG Filter Model

/// Structured filter narrowing local SQLite FTS5 retrieval in Ask My Inbox.
public struct AskInboxScopeFilter: Codable, Sendable, Equatable, Hashable {
    public var timeWindow: AskInboxTimeWindow
    public var vipOnly: Bool
    public var hasAttachment: Bool
    public var sender: String

    public init(
        timeWindow: AskInboxTimeWindow = .all,
        vipOnly: Bool = false,
        hasAttachment: Bool = false,
        sender: String = ""
    ) {
        self.timeWindow = timeWindow
        self.vipOnly = vipOnly
        self.hasAttachment = hasAttachment
        self.sender = sender
    }

    /// Trimmed sender constraint, or `nil` when blank.
    public var normalizedSender: String? {
        let trimmed = sender.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Copy with trimmed `sender` suitable for RPC submission and history storage.
    public var canonicalized: AskInboxScopeFilter {
        AskInboxScopeFilter(
            timeWindow: timeWindow,
            vipOnly: vipOnly,
            hasAttachment: hasAttachment,
            sender: normalizedSender ?? ""
        )
    }

    public var isDefault: Bool {
        timeWindow == .all && !vipOnly && !hasAttachment && normalizedSender == nil
    }

    public var activeFilterCount: Int {
        (timeWindow != .all ? 1 : 0)
            + (vipOnly ? 1 : 0)
            + (hasAttachment ? 1 : 0)
            + (normalizedSender != nil ? 1 : 0)
    }

    public var rpcWindowHours: Int? {
        timeWindow.windowHours
    }

    public var rpcVipOnly: Bool? {
        vipOnly ? true : nil
    }

    public var rpcHasAttachment: Bool? {
        hasAttachment ? true : nil
    }

    public var rpcSender: String? {
        normalizedSender
    }

    /// Deterministic compact scope chips for provenance badges and history rows.
    public func summaryTokens(localeCode: String) -> [String] {
        var tokens: [String] = []
        if let windowLabel = timeWindow.summaryTitle(localeCode: localeCode) {
            tokens.append(windowLabel)
        }
        if vipOnly {
            tokens.append(AskInboxScopeL10n.string("ask_scope.filter.vip", localeCode: localeCode))
        }
        if hasAttachment {
            tokens.append(AskInboxScopeL10n.string("ask_scope.filter.attachments", localeCode: localeCode))
        }
        if let senderName = normalizedSender {
            tokens.append(
                AskInboxScopeL10n.format("ask_scope.filter.sender_with_value", localeCode: localeCode, senderName)
            )
        }
        return tokens
    }

    public func summaryText(localeCode: String) -> String? {
        let tokens = summaryTokens(localeCode: localeCode)
        guard !tokens.isEmpty else { return nil }
        return tokens.joined(separator: " · ")
    }

    public func provenanceBadgeText(localeCode: String) -> String? {
        guard let summary = summaryText(localeCode: localeCode) else { return nil }
        return AskInboxScopeL10n.format("ask_scope.provenance.prefix", localeCode: localeCode, summary)
    }

    /// Individual removable chips for active non-default facets on the Ask Inbox answer card.
    public func activeFacetChips(localeCode: String) -> [AskInboxScopeChipItem] {
        var chips: [AskInboxScopeChipItem] = []
        if let windowLabel = timeWindow.summaryTitle(localeCode: localeCode) {
            chips.append(
                AskInboxScopeChipItem(
                    facet: .timeWindow,
                    label: windowLabel,
                    systemImage: "clock"
                )
            )
        }
        if vipOnly {
            chips.append(
                AskInboxScopeChipItem(
                    facet: .vipOnly,
                    label: AskInboxScopeL10n.string("ask_scope.filter.vip", localeCode: localeCode),
                    systemImage: "crown.fill"
                )
            )
        }
        if hasAttachment {
            chips.append(
                AskInboxScopeChipItem(
                    facet: .hasAttachment,
                    label: AskInboxScopeL10n.string("ask_scope.filter.attachments", localeCode: localeCode),
                    systemImage: "paperclip"
                )
            )
        }
        if let senderName = normalizedSender {
            chips.append(
                AskInboxScopeChipItem(
                    facet: .sender,
                    label: AskInboxScopeL10n.format("ask_scope.filter.sender_with_value", localeCode: localeCode, senderName),
                    systemImage: "person.crop.circle"
                )
            )
        }
        return chips
    }

    /// Returns a canonicalized copy with the specified facet reset to its default.
    public func removing(_ facet: AskInboxScopeFacet) -> AskInboxScopeFilter {
        var copy = self
        switch facet {
        case .timeWindow:
            copy.timeWindow = .all
        case .vipOnly:
            copy.vipOnly = false
        case .hasAttachment:
            copy.hasAttachment = false
        case .sender:
            copy.sender = ""
        }
        return copy.canonicalized
    }

    /// Canonical case-insensitive signature used for history deduplication.
    public var dedupSignature: String {
        let senderKey = (normalizedSender ?? "").lowercased()
        return "\(timeWindow.rawValue)|\(vipOnly ? 1 : 0)|\(hasAttachment ? 1 : 0)|\(senderKey)"
    }
}

/// Discrete filter facets for interactive Ask Inbox answer provenance chips.
public enum AskInboxScopeFacet: String, CaseIterable, Sendable, Hashable, Identifiable {
    case timeWindow
    case vipOnly
    case hasAttachment
    case sender

    public var id: String { rawValue }
}

/// Presentation model for a single removable scope chip on an Ask Inbox answer card.
public struct AskInboxScopeChipItem: Sendable, Equatable, Identifiable {
    public var id: AskInboxScopeFacet { facet }
    public let facet: AskInboxScopeFacet
    public let label: String
    public let systemImage: String

    public init(facet: AskInboxScopeFacet, label: String, systemImage: String) {
        self.facet = facet
        self.label = label
        self.systemImage = systemImage
    }
}

// MARK: - Local Sender Autocomplete Suggestions

/// Candidate sender presented inside the Ask Inbox sender filter popover.
public struct AskInboxSenderSuggestion: Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var displayName: String
    public var email: String
    public var isPinned: Bool
    public var interactionCount: Int
    public var lastUsedTs: Int64

    public init(
        displayName: String,
        email: String,
        isPinned: Bool = false,
        interactionCount: Int = 1,
        lastUsedTs: Int64 = 0
    ) {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = !trimmedEmail.isEmpty ? trimmedEmail : "name:\(trimmedName.lowercased())"
        self.displayName = trimmedName
        self.email = trimmedEmail
        self.isPinned = isPinned
        self.interactionCount = max(1, interactionCount)
        self.lastUsedTs = lastUsedTs
    }

    /// Value applied to `AskInboxScopeFilter.sender` when this suggestion is clicked.
    public var filterValue: String {
        if !email.isEmpty { return email }
        return displayName
    }
}

/// Pure helper merging local `ContactAutocompleteStore` records with loaded inbox messages.
public enum AskInboxSenderSuggester: Sendable {
    private enum MatchTier: Int, Comparable {
        case exactOrPrefix = 0
        case substring = 1

        static func < (lhs: MatchTier, rhs: MatchTier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public static func suggest(
        query: String,
        contacts: [ContactSuggestion],
        messages: [MessageSummary],
        limit: Int = 5
    ) -> [AskInboxSenderSuggestion] {
        guard limit > 0 else { return [] }

        var byKey: [String: AskInboxSenderSuggestion] = [:]
        for contact in contacts {
            let normEmail = contact.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let cleanName = cleanDisplayName(contact.displayName, email: normEmail)
            guard !normEmail.isEmpty || !cleanName.isEmpty else { continue }
            let suggestion = AskInboxSenderSuggestion(
                displayName: cleanName,
                email: normEmail,
                isPinned: contact.isPinned,
                interactionCount: contact.interactionCount,
                lastUsedTs: contact.lastUsedTs
            )
            merge(suggestion, into: &byKey, incrementInteractionIfExisting: false)
        }

        for msg in messages {
            let normEmail = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let cleanName = cleanDisplayName(msg.from.name, email: normEmail)
            guard !normEmail.isEmpty || !cleanName.isEmpty else { continue }
            let suggestion = AskInboxSenderSuggestion(
                displayName: cleanName,
                email: normEmail,
                isPinned: msg.isVip,
                interactionCount: 1,
                lastUsedTs: msg.dateTs
            )
            merge(suggestion, into: &byKey, incrementInteractionIfExisting: true)
        }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let foldedQuery = trimmedQuery.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)

        var matched: [(suggestion: AskInboxSenderSuggestion, tier: MatchTier)] = []
        for candidate in byKey.values {
            if foldedQuery.isEmpty {
                matched.append((candidate, .substring))
            } else if let tier = matchTier(for: candidate, foldedQuery: foldedQuery) {
                matched.append((candidate, tier))
            }
        }

        matched.sort { lhs, rhs in
            if !foldedQuery.isEmpty, lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            if lhs.suggestion.isPinned != rhs.suggestion.isPinned {
                return lhs.suggestion.isPinned && !rhs.suggestion.isPinned
            }
            if lhs.suggestion.lastUsedTs != rhs.suggestion.lastUsedTs {
                return lhs.suggestion.lastUsedTs > rhs.suggestion.lastUsedTs
            }
            if lhs.suggestion.interactionCount != rhs.suggestion.interactionCount {
                return lhs.suggestion.interactionCount > rhs.suggestion.interactionCount
            }
            return lhs.suggestion.filterValue < rhs.suggestion.filterValue
        }

        return Array(matched.prefix(limit).map(\.suggestion))
    }

    private static func cleanDisplayName(_ raw: String?, email: String) -> String {
        guard let raw else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || (!email.isEmpty && trimmed.caseInsensitiveCompare(email) == .orderedSame) {
            return ""
        }
        return trimmed
    }

    private static func merge(
        _ incoming: AskInboxSenderSuggestion,
        into map: inout [String: AskInboxSenderSuggestion],
        incrementInteractionIfExisting: Bool
    ) {
        if var existing = map[incoming.id] {
            if existing.displayName.isEmpty && !incoming.displayName.isEmpty {
                existing.displayName = incoming.displayName
            }
            existing.isPinned = existing.isPinned || incoming.isPinned
            existing.lastUsedTs = max(existing.lastUsedTs, incoming.lastUsedTs)
            if incrementInteractionIfExisting {
                existing.interactionCount += 1
            } else {
                existing.interactionCount = max(existing.interactionCount, incoming.interactionCount)
            }
            map[incoming.id] = existing
        } else {
            map[incoming.id] = incoming
        }
    }

    private static func matchTier(for item: AskInboxSenderSuggestion, foldedQuery q: String) -> MatchTier? {
        let email = item.email.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let name = item.displayName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        if email.hasPrefix(q) || (!name.isEmpty && name.hasPrefix(q)) {
            return .exactOrPrefix
        }
        if email.contains(q) || (!name.isEmpty && name.contains(q)) {
            return .substring
        }
        return nil
    }
}

// MARK: - Recent Question History Entry & Ring-Buffer Store

public struct AskInboxHistoryEntry: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var question: String
    public var scope: AskInboxScopeFilter
    public var askedAt: Date

    public init(
        id: String? = nil,
        question: String,
        scope: AskInboxScopeFilter = AskInboxScopeFilter(),
        askedAt: Date = Date()
    ) {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonicalScope = scope.canonicalized
        self.id = id ?? Self.dedupKey(question: trimmedQuestion, scope: canonicalScope)
        self.question = trimmedQuestion
        self.scope = canonicalScope
        self.askedAt = askedAt
    }

    public static func dedupKey(question: String, scope: AskInboxScopeFilter) -> String {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(q)||\(scope.dedupSignature)"
    }
}

/// Pure deduplicating ring-buffer store (max 8 entries, newest first) with `--demo` isolation.
public enum AskInboxHistoryStore: Sendable {
    public static let maxEntries = 8
    public static let defaultStorageKey = "plume.askInbox.recentQuestions"

    /// Records a non-empty question + scope at the front of `entries`, deduplicating
    /// case-insensitively on `(question, scope)` and capping at `maxEntries` (8).
    public static func record(
        question: String,
        scope: AskInboxScopeFilter,
        into entries: [AskInboxHistoryEntry],
        now: Date = Date()
    ) -> [AskInboxHistoryEntry] {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Array(entries.prefix(maxEntries))
        }
        let canonicalScope = scope.canonicalized
        let key = AskInboxHistoryEntry.dedupKey(question: trimmed, scope: canonicalScope)
        var updated = entries.filter {
            AskInboxHistoryEntry.dedupKey(question: $0.question, scope: $0.scope) != key
        }
        let entry = AskInboxHistoryEntry(
            id: key,
            question: trimmed,
            scope: canonicalScope,
            askedAt: now
        )
        updated.insert(entry, at: 0)
        return Array(updated.prefix(maxEntries))
    }

    public static func remove(id: String, from entries: [AskInboxHistoryEntry]) -> [AskInboxHistoryEntry] {
        entries.filter { $0.id != id }
    }

    /// Loads persisted history; returns `[]` without reading `UserDefaults` when `isDemoMode` is active.
    public static func loadPersisted(
        userDefaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> [AskInboxHistoryEntry] {
        guard !isDemoMode else { return [] }
        guard let data = userDefaults.data(forKey: defaultStorageKey),
              let decoded = try? JSONDecoder().decode([AskInboxHistoryEntry].self, from: data) else {
            return []
        }
        return sanitize(decoded)
    }

    /// Persists history to `UserDefaults`; strict no-op when `isDemoMode` is active.
    public static func savePersisted(
        _ entries: [AskInboxHistoryEntry],
        userDefaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode else { return }
        let sanitized = sanitize(entries)
        guard let data = try? JSONEncoder().encode(sanitized) else { return }
        userDefaults.set(data, forKey: defaultStorageKey)
    }

    /// Realistic bilingual sample history for `--demo` sessions (pure in-memory, never persisted).
    public static func demoSeedEntries(
        localeCode: String,
        now: Date = Date()
    ) -> [AskInboxHistoryEntry] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            return [
                AskInboxHistoryEntry(
                    question: "林知遥发了什么附件？",
                    scope: AskInboxScopeFilter(timeWindow: .last7d, vipOnly: true, hasAttachment: true, sender: "林知遥"),
                    askedAt: now.addingTimeInterval(-300)
                ),
                AskInboxHistoryEntry(
                    question: "最近有哪些未付账单或发票？",
                    scope: AskInboxScopeFilter(timeWindow: .last30d, hasAttachment: true),
                    askedAt: now.addingTimeInterval(-1800)
                ),
                AskInboxHistoryEntry(
                    question: "哪些重要邮件需要我今天回复？",
                    scope: AskInboxScopeFilter(timeWindow: .last24h, vipOnly: true),
                    askedAt: now.addingTimeInterval(-5400)
                ),
            ]
        }
        return [
            AskInboxHistoryEntry(
                question: "What attachments did Alex send this week?",
                scope: AskInboxScopeFilter(timeWindow: .last7d, vipOnly: true, hasAttachment: true, sender: "Alex"),
                askedAt: now.addingTimeInterval(-300)
            ),
            AskInboxHistoryEntry(
                question: "Which invoices or bills arrived recently?",
                scope: AskInboxScopeFilter(timeWindow: .last30d, hasAttachment: true),
                askedAt: now.addingTimeInterval(-1800)
            ),
            AskInboxHistoryEntry(
                question: "What urgent replies are waiting from VIPs?",
                scope: AskInboxScopeFilter(timeWindow: .last24h, vipOnly: true),
                askedAt: now.addingTimeInterval(-5400)
            ),
        ]
    }

    private static func sanitize(_ entries: [AskInboxHistoryEntry]) -> [AskInboxHistoryEntry] {
        var seen = Set<String>()
        var result: [AskInboxHistoryEntry] = []
        for raw in entries {
            let trimmed = raw.question.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let canonicalScope = raw.scope.canonicalized
            let key = AskInboxHistoryEntry.dedupKey(question: trimmed, scope: canonicalScope)
            guard seen.insert(key).inserted else { continue }
            result.append(
                AskInboxHistoryEntry(
                    id: key,
                    question: trimmed,
                    scope: canonicalScope,
                    askedAt: raw.askedAt
                )
            )
            if result.count >= maxEntries { break }
        }
        return result
    }
}
