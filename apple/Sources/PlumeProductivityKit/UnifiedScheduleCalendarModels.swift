import Foundation
import PlumeModels

/// Source category for each unified commitment in the Schedule & Commitment Calendar Hub.
public enum UnifiedScheduleKind: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case meeting
    case scheduledSend = "scheduled_send"
    case recurringSend = "recurring_send"
    case snoozeWake = "snooze_wake"
    case followUpDue = "follow_up_due"

    public var id: String { rawValue }

    public var l10nKey: String {
        "sched_hub.kind.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .meeting: return "video.fill"
        case .scheduledSend: return "paperplane.circle.fill"
        case .recurringSend: return "repeat.circle.fill"
        case .snoozeWake: return "moon.zzz.fill"
        case .followUpDue: return "bell.badge.fill"
        }
    }

    /// Deterministic display/tie-break priority order.
    public var sortRank: Int {
        switch self {
        case .meeting: return 0
        case .followUpDue: return 1
        case .snoozeWake: return 2
        case .scheduledSend: return 3
        case .recurringSend: return 4
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleCalendarL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Display layout mode inside `UnifiedScheduleCalendarSheetView`.
public enum UnifiedScheduleViewMode: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case week
    case month
    case agenda

    public var id: String { rawValue }

    public var l10nKey: String {
        "sched_hub.mode.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .week: return "calendar.day.timeline.left"
        case .month: return "calendar"
        case .agenda: return "list.bullet.rectangle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleCalendarL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Daily commitment congestion tier derived from event count.
public enum UnifiedScheduleDensityTier: String, Codable, CaseIterable, Sendable, Hashable {
    case free
    case light
    case busy
    case heavy

    public var l10nKey: String {
        "sched_hub.density.\(rawValue)"
    }

    public static func from(eventCount: Int) -> UnifiedScheduleDensityTier {
        switch eventCount {
        case ...0: return .free
        case 1...3: return .light
        case 4...6: return .busy
        default: return .heavy
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleCalendarL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Chronological bucket headings used in Agenda stream mode.
public enum UnifiedScheduleAgendaSection: String, CaseIterable, Identifiable, Sendable, Hashable {
    case overdue
    case today
    case tomorrow
    case thisWeek = "this_week"
    case later

    public var id: String { rawValue }

    public var l10nKey: String {
        "sched_hub.agenda.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleCalendarL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Unified schedule/commitment event normalized across meetings, outbox sends,
/// recurring schedules, snooze wakeups, and follow-up deadlines.
public struct UnifiedScheduleEvent: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let kind: UnifiedScheduleKind
    public let title: String
    public let subtitle: String
    public let timestampTs: Int64
    public let endTimestampTs: Int64?
    public let accountId: String?
    public let messageId: String?
    public let outboxId: String?
    public let recurringId: String?
    public let joinUrl: String?
    public let isOverdue: Bool
    public let isConflict: Bool
    public let badgeText: String?
    public let isSample: Bool

    public init(
        id: String,
        kind: UnifiedScheduleKind,
        title: String,
        subtitle: String = "",
        timestampTs: Int64,
        endTimestampTs: Int64? = nil,
        accountId: String? = nil,
        messageId: String? = nil,
        outboxId: String? = nil,
        recurringId: String? = nil,
        joinUrl: String? = nil,
        isOverdue: Bool = false,
        isConflict: Bool = false,
        badgeText: String? = nil,
        isSample: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.timestampTs = timestampTs
        self.endTimestampTs = endTimestampTs
        self.accountId = accountId
        self.messageId = messageId
        self.outboxId = outboxId
        self.recurringId = recurringId
        self.joinUrl = joinUrl
        self.isOverdue = isOverdue
        self.isConflict = isConflict
        self.badgeText = badgeText
        self.isSample = isSample
    }

    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(timestampTs))
    }

    public var endDate: Date? {
        endTimestampTs.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    public func matches(query: String, localeCode: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }

        var haystack: [String] = [
            title,
            subtitle,
            kind.localizedTitle(localeCode: "en"),
            kind.localizedTitle(localeCode: "zh-Hans"),
        ]
        if let accountId, !accountId.isEmpty { haystack.append(accountId) }
        if let badgeText, !badgeText.isEmpty { haystack.append(badgeText) }
        return haystack.contains { $0.localizedCaseInsensitiveContains(needle) }
    }

    public func withConflict(_ conflict: Bool) -> UnifiedScheduleEvent {
        UnifiedScheduleEvent(
            id: id,
            kind: kind,
            title: title,
            subtitle: subtitle,
            timestampTs: timestampTs,
            endTimestampTs: endTimestampTs,
            accountId: accountId,
            messageId: messageId,
            outboxId: outboxId,
            recurringId: recurringId,
            joinUrl: joinUrl,
            isOverdue: isOverdue,
            isConflict: conflict,
            badgeText: badgeText,
            isSample: isSample
        )
    }
}

/// Aggregated summary for a single local calendar day.
public struct UnifiedScheduleDaySummary: Identifiable, Hashable, Sendable {
    public var id: Int64 { Int64(dayStart.timeIntervalSince1970) }
    public let dayStart: Date
    public let events: [UnifiedScheduleEvent]
    public let countsByKind: [UnifiedScheduleKind: Int]
    public let densityTier: UnifiedScheduleDensityTier

    public var totalCount: Int { events.count }
    public var overdueCount: Int { events.reduce(0) { $0 + ($1.isOverdue ? 1 : 0) } }
    public var conflictCount: Int { events.reduce(0) { $0 + ($1.isConflict ? 1 : 0) } }

    public init(
        dayStart: Date,
        events: [UnifiedScheduleEvent],
        countsByKind: [UnifiedScheduleKind: Int],
        densityTier: UnifiedScheduleDensityTier
    ) {
        self.dayStart = dayStart
        self.events = events
        self.countsByKind = countsByKind
        self.densityTier = densityTier
    }
}

/// Single day cell in a fixed 7x6 (42-cell) Month calendar grid.
public struct UnifiedScheduleMonthCell: Identifiable, Hashable, Sendable {
    public var id: Int64 { summary.id }
    public let dayStart: Date
    public let dayNumber: Int
    public let isCurrentMonth: Bool
    public let isToday: Bool
    public let summary: UnifiedScheduleDaySummary

    public init(
        dayStart: Date,
        dayNumber: Int,
        isCurrentMonth: Bool,
        isToday: Bool,
        summary: UnifiedScheduleDaySummary
    ) {
        self.dayStart = dayStart
        self.dayNumber = dayNumber
        self.isCurrentMonth = isCurrentMonth
        self.isToday = isToday
        self.summary = summary
    }
}

/// Global KPI totals across a visible event set.
public struct UnifiedScheduleStats: Equatable, Sendable {
    public let totalCount: Int
    public let todayCount: Int
    public let overdueCount: Int
    public let conflictCount: Int
    public let countsByKind: [UnifiedScheduleKind: Int]

    public static let empty = UnifiedScheduleStats(
        totalCount: 0,
        todayCount: 0,
        overdueCount: 0,
        conflictCount: 0,
        countsByKind: [:]
    )

    public init(
        totalCount: Int,
        todayCount: Int,
        overdueCount: Int,
        conflictCount: Int,
        countsByKind: [UnifiedScheduleKind: Int]
    ) {
        self.totalCount = totalCount
        self.todayCount = todayCount
        self.overdueCount = overdueCount
        self.conflictCount = conflictCount
        self.countsByKind = countsByKind
    }

    public func count(for kind: UnifiedScheduleKind) -> Int {
        countsByKind[kind] ?? 0
    }
}
