import Foundation
import PlumeModels

/// Readiness classification for a draft message.
public enum DraftReadinessState: String, Codable, Sendable, CaseIterable, Hashable {
    case ready
    case needsAttention
    case stale

    public var sfSymbol: String {
        switch self {
        case .ready: "checkmark.circle"
        case .needsAttention: "exclamationmark.triangle"
        case .stale: "clock.arrow.circlepath"
        }
    }

    /// Priority rank for `.readyFirst` ordering (lower comes first).
    public var priorityRank: Int {
        switch self {
        case .ready: 0
        case .needsAttention: 1
        case .stale: 2
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .ready: DraftsTriageL10n.string("drafts.triage.state.ready", localeCode: localeCode)
        case .needsAttention: DraftsTriageL10n.string("drafts.triage.state.needs_attention", localeCode: localeCode)
        case .stale: DraftsTriageL10n.string("drafts.triage.state.stale", localeCode: localeCode)
        }
    }
}

/// Filter pills for the Drafts Readiness & Stale Triage Bar.
public enum DraftsTriageFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case ready
    case needsAttention
    case stale

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "square.and.pencil"
        case .ready: "checkmark.circle"
        case .needsAttention: "exclamationmark.circle"
        case .stale: "clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: DraftsTriageL10n.string("drafts.triage.filter.all", localeCode: localeCode)
        case .ready: DraftsTriageL10n.string("drafts.triage.filter.ready", localeCode: localeCode)
        case .needsAttention: DraftsTriageL10n.string("drafts.triage.filter.needs_attention", localeCode: localeCode)
        case .stale: DraftsTriageL10n.string("drafts.triage.filter.stale", localeCode: localeCode)
        }
    }
}

/// Sort modes for the Drafts smart folder.
public enum DraftsTriageSort: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case newestEdited
    case oldestFirst
    case readyFirst

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .newestEdited: DraftsTriageL10n.string("drafts.triage.sort.newest_edited", localeCode: localeCode)
        case .oldestFirst: DraftsTriageL10n.string("drafts.triage.sort.oldest_first", localeCode: localeCode)
        case .readyFirst: DraftsTriageL10n.string("drafts.triage.sort.ready_first", localeCode: localeCode)
        }
    }
}

/// Aggregated readiness counts and stale draft IDs across draft messages.
public struct DraftsTriageSummary: Equatable, Sendable {
    public let totalCount: Int
    public let readyCount: Int
    public let needsAttentionCount: Int
    public let staleCount: Int
    public let staleDraftIds: [String]

    public init(
        totalCount: Int,
        readyCount: Int,
        needsAttentionCount: Int,
        staleCount: Int,
        staleDraftIds: [String]
    ) {
        self.totalCount = totalCount
        self.readyCount = readyCount
        self.needsAttentionCount = needsAttentionCount
        self.staleCount = staleCount
        self.staleDraftIds = staleDraftIds
    }

    public static let zero = DraftsTriageSummary(
        totalCount: 0,
        readyCount: 0,
        needsAttentionCount: 0,
        staleCount: 0,
        staleDraftIds: []
    )

    public func count(for filter: DraftsTriageFilter) -> Int {
        switch filter {
        case .all: totalCount
        case .ready: readyCount
        case .needsAttention: needsAttentionCount
        case .stale: staleCount
        }
    }
}

/// Pure, deterministic engine for draft readiness classification, triage summary,
/// filtering, sorting, and preferred initial selection.
public enum DraftsTriageEngine {
    public static let defaultStaleAfterDays: Int = 7
    public static let secondsPerDay: Int64 = 86_400

    /// Returns true if the subject is empty, whitespace-only, or a placeholder such as `(No Subject)`.
    public static func isMissingSubject(_ subject: String) -> Bool {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return true
        }
        if trimmed.caseInsensitiveCompare("(No Subject)") == .orderedSame {
            return true
        }
        return trimmed == "（无主题）" || trimmed == "(无主题)"
    }

    /// Evaluates a draft's readiness state against `now` (default stale threshold: 7 days / 604,800s).
    public static func classify(
        _ message: MessageSummary,
        now: Date = Date(),
        staleAfterDays: Int = defaultStaleAfterDays
    ) -> DraftReadinessState {
        let clampedDays = max(1, staleAfterDays)
        let staleThresholdSeconds = Int64(clampedDays) * secondsPerDay
        let nowTs = Int64(now.timeIntervalSince1970)
        if nowTs - message.dateTs >= staleThresholdSeconds {
            return .stale
        }
        let hasEmptySnippet = message.snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isMissingSubject(message.subject) || hasEmptySnippet {
            return .needsAttention
        }
        return .ready
    }

    /// Computes total/per-bucket readiness counts and collects stale draft IDs.
    public static func summarize(
        _ messages: [MessageSummary],
        now: Date = Date(),
        staleAfterDays: Int = defaultStaleAfterDays
    ) -> DraftsTriageSummary {
        var readyCount = 0
        var needsAttentionCount = 0
        var staleDraftIds: [String] = []

        for message in messages {
            switch classify(message, now: now, staleAfterDays: staleAfterDays) {
            case .ready:
                readyCount += 1
            case .needsAttention:
                needsAttentionCount += 1
            case .stale:
                staleDraftIds.append(message.id)
            }
        }

        return DraftsTriageSummary(
            totalCount: messages.count,
            readyCount: readyCount,
            needsAttentionCount: needsAttentionCount,
            staleCount: staleDraftIds.count,
            staleDraftIds: staleDraftIds
        )
    }

    /// Filters drafts by readiness filter and sorts deterministically by `sort`.
    public static func filterAndSort(
        _ messages: [MessageSummary],
        filter: DraftsTriageFilter,
        sort: DraftsTriageSort,
        now: Date = Date(),
        staleAfterDays: Int = defaultStaleAfterDays
    ) -> [MessageSummary] {
        let classified = messages.compactMap { msg -> (msg: MessageSummary, state: DraftReadinessState)? in
            let state = classify(msg, now: now, staleAfterDays: staleAfterDays)
            switch filter {
            case .all:
                return (msg, state)
            case .ready:
                return state == .ready ? (msg, state) : nil
            case .needsAttention:
                return state == .needsAttention ? (msg, state) : nil
            case .stale:
                return state == .stale ? (msg, state) : nil
            }
        }

        return classified.sorted { lhs, rhs in
            switch sort {
            case .newestEdited:
                if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs > rhs.msg.dateTs }
                return lhs.msg.id < rhs.msg.id
            case .oldestFirst:
                if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs < rhs.msg.dateTs }
                return lhs.msg.id < rhs.msg.id
            case .readyFirst:
                if lhs.state.priorityRank != rhs.state.priorityRank {
                    return lhs.state.priorityRank < rhs.state.priorityRank
                }
                if lhs.msg.dateTs != rhs.msg.dateTs { return lhs.msg.dateTs > rhs.msg.dateTs }
                return lhs.msg.id < rhs.msg.id
            }
        }.map(\.msg)
    }

    /// Picks the best initial draft to highlight: `.ready` > `.needsAttention` > `.stale`,
    /// tie-broken by most recently edited `dateTs`.
    public static func preferredInitialSelection(
        in messages: [MessageSummary],
        now: Date = Date(),
        staleAfterDays: Int = defaultStaleAfterDays
    ) -> MessageSummary? {
        filterAndSort(
            messages,
            filter: .all,
            sort: .readyFirst,
            now: now,
            staleAfterDays: staleAfterDays
        ).first
    }
}
