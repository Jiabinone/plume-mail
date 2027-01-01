import Foundation
import PlumeModels

// MARK: - Starter Presets

/// Curated one-click starter templates for creating Saved Views without memorizing Search 2.0 syntax.
public enum SavedViewStarterPreset: String, CaseIterable, Identifiable, Sendable {
    case unreadVips
    case filesAndAttachments
    case starredActionItems
    case updatesAndReceipts
    case recentUnread7d
    case pinnedFocus

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .unreadVips: "builder.preset.unread_vips"
        case .filesAndAttachments: "builder.preset.attachments"
        case .starredActionItems: "builder.preset.starred"
        case .updatesAndReceipts: "builder.preset.updates"
        case .recentUnread7d: "builder.preset.recent_unread_7d"
        case .pinnedFocus: "builder.preset.pinned_focus"
        }
    }

    public var icon: String {
        switch self {
        case .unreadVips: "crown.fill"
        case .filesAndAttachments: "paperclip"
        case .starredActionItems: "star.fill"
        case .updatesAndReceipts: "doc.text.fill"
        case .recentUnread7d: "clock.badge.exclamationmark"
        case .pinnedFocus: "pin.fill"
        }
    }

    public var color: String {
        switch self {
        case .unreadVips: "amber"
        case .filesAndAttachments: "blue"
        case .starredActionItems: "amber"
        case .updatesAndReceipts: "teal"
        case .recentUnread7d: "indigo"
        case .pinnedFocus: "purple"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SavedViewQueryBuilderL10n.string(titleKey, localeCode: localeCode)
    }

    public func query(referenceDate: Date = Date()) -> String {
        switch self {
        case .unreadVips:
            return "is:unread is:vip"
        case .filesAndAttachments:
            return "has:attachment"
        case .starredActionItems:
            return "is:starred"
        case .updatesAndReceipts:
            return "category:updates"
        case .recentUnread7d:
            let cutoff = SavedViewQueryBuilderEngine.utcDateString(daysAgo: 7, from: referenceDate)
            return "is:unread after:\(cutoff)"
        case .pinnedFocus:
            return "is:pinned"
        }
    }

    /// Returns `true` when `name` matches any starter preset's localized EN or ZH-Hans title.
    public static func matchesAnyPresetTitle(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        for preset in allCases {
            let en = preset.localizedTitle(localeCode: "en")
            let zh = preset.localizedTitle(localeCode: "zh-Hans")
            if trimmed.caseInsensitiveCompare(en) == .orderedSame
                || trimmed.caseInsensitiveCompare(zh) == .orderedSame {
                return true
            }
        }
        return false
    }
}

// MARK: - Visual Toggle Filters & Recency Windows

/// One-click boolean Search 2.0 filter toggles exposed in the Visual Query Builder.
public enum SavedViewToggleFilter: String, CaseIterable, Identifiable, Sendable {
    case unread
    case starred
    case vip
    case hasAttachment
    case pinned

    public var id: String { rawValue }

    public var token: String {
        switch self {
        case .unread: "is:unread"
        case .starred: "is:starred"
        case .vip: "is:vip"
        case .hasAttachment: "has:attachment"
        case .pinned: "is:pinned"
        }
    }

    public var systemImage: String {
        switch self {
        case .unread: "envelope.badge"
        case .starred: "star.fill"
        case .vip: "crown.fill"
        case .hasAttachment: "paperclip"
        case .pinned: "pin.fill"
        }
    }

    public var titleKey: String {
        switch self {
        case .unread: "builder.toggle.unread"
        case .starred: "builder.toggle.starred"
        case .vip: "builder.toggle.vip"
        case .hasAttachment: "builder.toggle.attachment"
        case .pinned: "builder.toggle.pinned"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SavedViewQueryBuilderL10n.string(titleKey, localeCode: localeCode)
    }

    public func isActive(in rawQuery: String) -> Bool {
        isActive(in: SearchQueryParser.parse(rawQuery))
    }

    public func isActive(in parsed: StructuredSearchQuery) -> Bool {
        switch self {
        case .unread: parsed.isRead == false
        case .starred: parsed.isStarred == true
        case .vip: parsed.isVip == true
        case .hasAttachment: parsed.hasAttachment == true
        case .pinned: parsed.isPinned == true
        }
    }
}

public typealias ToggleFilterKind = SavedViewToggleFilter

/// Supported relative recency windows mapped bidirectionally to canonical `after:YYYY-MM-DD`.
public enum SavedViewRecencyWindow: String, CaseIterable, Identifiable, Sendable {
    case any
    case last7Days
    case last30Days

    public var id: String { rawValue }

    public var daysOffset: Int? {
        switch self {
        case .any: nil
        case .last7Days: 7
        case .last30Days: 30
        }
    }

    public var titleKey: String {
        switch self {
        case .any: "builder.recency.any"
        case .last7Days: "builder.recency.last_7d"
        case .last30Days: "builder.recency.last_30d"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SavedViewQueryBuilderL10n.string(titleKey, localeCode: localeCode)
    }
}

// MARK: - Live Match Preview Result

/// Summary of local in-memory messages matching a Saved View query.
public struct SavedViewMatchPreview: Equatable, Sendable {
    public var isQueryEmpty: Bool
    public var totalCount: Int
    public var sampleSubjects: [String]

    public init(isQueryEmpty: Bool = false, totalCount: Int = 0, sampleSubjects: [String] = []) {
        self.isQueryEmpty = isQueryEmpty
        self.totalCount = totalCount
        self.sampleSubjects = sampleSubjects
    }
}

// MARK: - Visual Query Builder Engine

/// Pure-Swift bidirectional Search 2.0 query builder and local message evaluator.
public enum SavedViewQueryBuilderEngine: Sendable {
    /// Complete icon palette exposed in `SavedViewEditorSheet` (base icons + starter preset icons).
    public static let editorIconOptions: [String] = {
        var result = SavedViewFormDraft.iconOptions
        for preset in SavedViewStarterPreset.allCases where !result.contains(preset.icon) {
            result.append(preset.icon)
        }
        return result
    }()

    /// Formats a UTC calendar date offset by `daysAgo` from `referenceDate` using Gregorian UTC.
    public static func utcDateString(daysAgo: Int, from referenceDate: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let target = calendar.date(byAdding: .day, value: -daysAgo, to: referenceDate) ?? referenceDate
        let comps = calendar.dateComponents([.year, .month, .day], from: target)
        return String(
            format: "%04d-%02d-%02d",
            comps.year ?? 1970,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    /// Applies a starter preset onto `draft`, updating name when blank or matching another preset.
    public static func applyPreset(
        _ preset: SavedViewStarterPreset,
        to draft: SavedViewFormDraft,
        localeCode: String,
        referenceDate: Date = Date()
    ) -> SavedViewFormDraft {
        var next = draft
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty || SavedViewStarterPreset.matchesAnyPresetTitle(trimmedName) {
            next.name = preset.localizedTitle(localeCode: localeCode)
        }
        next.icon = preset.icon
        next.color = preset.color
        next.query = preset.query(referenceDate: referenceDate)
        return next
    }

    /// Toggles a boolean Search 2.0 filter while preserving all unrelated operators and free-text terms.
    public static func toggleBooleanFilter(_ kind: ToggleFilterKind, in rawQuery: String) -> String {
        var parsed = SearchQueryParser.parse(rawQuery)
        let currentlyActive = kind.isActive(in: parsed)

        switch kind {
        case .unread:
            parsed.isRead = currentlyActive ? nil : false
        case .starred:
            parsed.isStarred = currentlyActive ? nil : true
        case .vip:
            parsed.isVip = currentlyActive ? nil : true
        case .hasAttachment:
            parsed.hasAttachment = currentlyActive ? nil : true
        case .pinned:
            parsed.isPinned = currentlyActive ? nil : true
        }

        return parsed.toQueryString()
    }

    /// Detects whether `rawQuery` has an `after:YYYY-MM-DD` bound matching 7d or 30d from `referenceDate`.
    public static func detectRecencyWindow(
        in rawQuery: String,
        referenceDate: Date = Date()
    ) -> SavedViewRecencyWindow {
        let parsed = SearchQueryParser.parse(rawQuery)
        guard let afterDate = parsed.afterDate else {
            return .any
        }
        if afterDate == utcDateString(daysAgo: 7, from: referenceDate) {
            return .last7Days
        }
        if afterDate == utcDateString(daysAgo: 30, from: referenceDate) {
            return .last30Days
        }
        return .any
    }

    /// Injects or clears the canonical `after:YYYY-MM-DD` bound for `window`.
    public static func applyRecencyWindow(
        _ window: SavedViewRecencyWindow,
        in rawQuery: String,
        referenceDate: Date = Date()
    ) -> String {
        var parsed = SearchQueryParser.parse(rawQuery)
        if let days = window.daysOffset {
            let dateStr = utcDateString(daysAgo: days, from: referenceDate)
            if let resolved = SearchQueryParser.parseUTCDate(dateStr) {
                parsed.afterDate = resolved.canonical
                parsed.afterTs = resolved.startTs
            }
        } else {
            parsed.afterDate = nil
            parsed.afterTs = nil
        }
        return parsed.toQueryString()
    }

    /// Appends a scoped `from:` or `label:` filter (quoting whitespace, deduplicating case-insensitively).
    public static func appendScopedFilter(
        prefix: String,
        value: String,
        to rawQuery: String
    ) -> String {
        var trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2, trimmed.hasPrefix("\""), trimmed.hasSuffix("\"") {
            trimmed = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !trimmed.isEmpty else {
            return rawQuery
        }

        var parsed = SearchQueryParser.parse(rawQuery)
        switch prefix.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "from":
            if !parsed.from.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                parsed.from.append(trimmed)
            }
        case "to":
            if !parsed.to.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                parsed.to.append(trimmed)
            }
        case "label":
            if !parsed.labels.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                parsed.labels.append(trimmed)
            }
        case "account":
            parsed.account = trimmed
        default:
            if !parsed.textTerms.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                parsed.textTerms.append(trimmed)
            }
        }
        return parsed.toQueryString()
    }

    /// Removes a specific `SearchFilterChip` from `rawQuery`, preserving all other filters and terms.
    public static func removeChip(_ chip: SearchFilterChip, from rawQuery: String) -> String {
        SearchQueryParser.removingChip(chip, from: rawQuery)
    }

    /// Deterministically evaluates `query` against loaded in-memory `messages`.
    public static func evaluateLocalMatches(
        query: StructuredSearchQuery,
        messages: [MessageSummary],
        sampleLimit: Int = 2
    ) -> SavedViewMatchPreview {
        var normalized = query
        normalized.normalize()
        guard !normalized.isEmpty else {
            return SavedViewMatchPreview(isQueryEmpty: true, totalCount: 0, sampleSubjects: [])
        }

        let matched = messages.filter { messageMatches($0, query: normalized) }
        let cappedLimit = max(0, sampleLimit)
        var samples: [String] = []
        samples.reserveCapacity(cappedLimit)

        for msg in matched {
            guard samples.count < cappedLimit else { break }
            let trimmedSubject = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            samples.append(trimmedSubject.isEmpty ? msg.from.displayLabel : trimmedSubject)
        }

        return SavedViewMatchPreview(
            isQueryEmpty: false,
            totalCount: matched.count,
            sampleSubjects: samples
        )
    }

    private static func messageMatches(_ message: MessageSummary, query: StructuredSearchQuery) -> Bool {
        for senderNeedle in query.from {
            let nameMatches = (message.from.name ?? "").localizedCaseInsensitiveContains(senderNeedle)
            let addrMatches = message.from.address.localizedCaseInsensitiveContains(senderNeedle)
            if !nameMatches && !addrMatches {
                return false
            }
        }

        for recipientNeedle in query.to {
            let matchesAnyRecipient = message.to.contains { recipient in
                (recipient.name ?? "").localizedCaseInsensitiveContains(recipientNeedle)
                    || recipient.address.localizedCaseInsensitiveContains(recipientNeedle)
            }
            if !matchesAnyRecipient {
                return false
            }
        }

        if let hasAttachment = query.hasAttachment, message.hasAttachments != hasAttachment {
            return false
        }
        if let isRead = query.isRead, message.isRead != isRead {
            return false
        }
        if let isStarred = query.isStarred, message.isStarred != isStarred {
            return false
        }
        if let isVip = query.isVip, message.isVip != isVip {
            return false
        }
        if let isPinned = query.isPinned, message.isPinned != isPinned {
            return false
        }
        if let isMuted = query.isMuted, message.isMuted != isMuted {
            return false
        }
        if let category = query.category, message.category != category {
            return false
        }

        for labelNeedle in query.labels {
            let matchesAnyLabel = message.labels.contains { label in
                label.name.caseInsensitiveCompare(labelNeedle) == .orderedSame
                    || label.id.caseInsensitiveCompare(labelNeedle) == .orderedSame
            }
            if !matchesAnyLabel {
                return false
            }
        }

        if let afterTs = query.afterTs, message.dateTs < afterTs {
            return false
        }
        if let beforeTs = query.beforeTs, message.dateTs > beforeTs {
            return false
        }

        if let accountNeedle = query.account,
           message.accountId.caseInsensitiveCompare(accountNeedle) != .orderedSame {
            return false
        }

        for term in query.textTerms {
            let inSubject = message.subject.localizedCaseInsensitiveContains(term)
            let inSnippet = message.snippet.localizedCaseInsensitiveContains(term)
            let inSenderName = (message.from.name ?? "").localizedCaseInsensitiveContains(term)
            let inSenderAddr = message.from.address.localizedCaseInsensitiveContains(term)
            if !inSubject && !inSnippet && !inSenderName && !inSenderAddr {
                return false
            }
        }

        return true
    }
}
