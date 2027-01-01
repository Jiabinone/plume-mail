import Foundation

/// Card layout density for `UnifiedScheduleEventCardView`.
public enum UnifiedScheduleCardDensity: String, CaseIterable, Sendable, Hashable {
    /// Full-width card used in Week day-detail and Agenda stream views.
    case regular
    /// Compact inspector card used in Month view's 340pt right-hand pane.
    case compactSidePane
}

/// Visual tone for a schedule event badge.
public enum UnifiedScheduleBadgeTone: String, CaseIterable, Sendable, Hashable {
    case kind
    case danger
    case warning
    case subtle
}

/// Pure, localized badge descriptor for a `UnifiedScheduleEvent`.
public struct UnifiedScheduleBadgeDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let systemImage: String?
    public let tone: UnifiedScheduleBadgeTone

    public init(
        id: String,
        text: String,
        systemImage: String? = nil,
        tone: UnifiedScheduleBadgeTone
    ) {
        self.id = id
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
    }
}

/// Action type resolved for a schedule event card.
public enum UnifiedScheduleActionKind: String, CaseIterable, Sendable, Hashable {
    case joinMeeting
    case unverifiedMeetingLink
    case openEmail
    case viewScheduled
    case viewRecurring
}

/// Pure, localized action descriptor for a `UnifiedScheduleEvent`.
public struct UnifiedScheduleActionDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { kind.rawValue }
    public let kind: UnifiedScheduleActionKind
    public let title: String
    public let systemImage: String
    public let isProminent: Bool

    public init(
        kind: UnifiedScheduleActionKind,
        title: String,
        systemImage: String,
        isProminent: Bool
    ) {
        self.kind = kind
        self.title = title
        self.systemImage = systemImage
        self.isProminent = isProminent
    }
}

/// Pure presentation model driving `UnifiedScheduleEventCardView` across `.regular` and `.compactSidePane` densities.
public struct UnifiedScheduleCardPresentation: Equatable, Sendable {
    public let density: UnifiedScheduleCardDensity
    public let badges: [UnifiedScheduleBadgeDescriptor]
    public let actions: [UnifiedScheduleActionDescriptor]
    public let resolvedJoinURL: URL?

    public var isCompactPane: Bool { density == .compactSidePane }
    public var stacksTitleAndTime: Bool { density == .compactSidePane }
    public var stacksSubtitleAndActions: Bool { density == .compactSidePane }
    public var placesAccountInMetadataRow: Bool { density == .compactSidePane }
    public var titleLineLimit: Int { density == .compactSidePane ? 2 : 1 }
    public var subtitleLineLimit: Int { density == .compactSidePane ? 2 : 1 }

    public init(
        event: UnifiedScheduleEvent,
        density: UnifiedScheduleCardDensity,
        localeCode: String
    ) {
        self.density = density
        self.badges = Self.buildBadges(for: event, localeCode: localeCode)
        let resolution = Self.buildActions(for: event, localeCode: localeCode)
        self.actions = resolution.actions
        self.resolvedJoinURL = resolution.resolvedJoinURL
    }

    private static func buildBadges(
        for event: UnifiedScheduleEvent,
        localeCode: String
    ) -> [UnifiedScheduleBadgeDescriptor] {
        var result: [UnifiedScheduleBadgeDescriptor] = [
            UnifiedScheduleBadgeDescriptor(
                id: "kind",
                text: event.kind.localizedTitle(localeCode: localeCode),
                systemImage: event.kind.systemImage,
                tone: .kind
            )
        ]

        if event.isOverdue {
            result.append(
                UnifiedScheduleBadgeDescriptor(
                    id: "overdue",
                    text: UnifiedScheduleCalendarL10n.string("sched_hub.badge.overdue", localeCode: localeCode),
                    systemImage: "exclamationmark.circle.fill",
                    tone: .danger
                )
            )
        }

        if event.isConflict {
            result.append(
                UnifiedScheduleBadgeDescriptor(
                    id: "conflict",
                    text: UnifiedScheduleCalendarL10n.string("sched_hub.badge.conflict", localeCode: localeCode),
                    systemImage: "exclamationmark.triangle.fill",
                    tone: .warning
                )
            )
        }

        if let rawBadge = event.badgeText?.trimmingCharacters(in: .whitespacesAndNewlines), !rawBadge.isEmpty {
            result.append(
                UnifiedScheduleBadgeDescriptor(
                    id: "badgeText",
                    text: rawBadge,
                    systemImage: nil,
                    tone: .subtle
                )
            )
        }

        if event.isSample {
            result.append(
                UnifiedScheduleBadgeDescriptor(
                    id: "sample",
                    text: UnifiedScheduleCalendarL10n.string("sched_hub.badge.sample", localeCode: localeCode),
                    systemImage: nil,
                    tone: .subtle
                )
            )
        }

        return result
    }

    private static func buildActions(
        for event: UnifiedScheduleEvent,
        localeCode: String
    ) -> (actions: [UnifiedScheduleActionDescriptor], resolvedJoinURL: URL?) {
        var actions: [UnifiedScheduleActionDescriptor] = []
        var safeJoinURL: URL? = nil

        if event.kind == .meeting {
            if let validated = UnifiedScheduleCalendarEngine.validateJoinURL(event.joinUrl) {
                safeJoinURL = validated
                actions.append(
                    UnifiedScheduleActionDescriptor(
                        kind: .joinMeeting,
                        title: UnifiedScheduleCalendarL10n.string("sched_hub.action.join_meeting", localeCode: localeCode),
                        systemImage: "video.fill",
                        isProminent: true
                    )
                )
            } else if let rawJoin = event.joinUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !rawJoin.isEmpty {
                actions.append(
                    UnifiedScheduleActionDescriptor(
                        kind: .unverifiedMeetingLink,
                        title: UnifiedScheduleCalendarL10n.string("sched_hub.action.join_meeting", localeCode: localeCode),
                        systemImage: "exclamationmark.shield",
                        isProminent: false
                    )
                )
            }
        }

        if let msgId = event.messageId?.trimmingCharacters(in: .whitespacesAndNewlines), !msgId.isEmpty {
            actions.append(
                UnifiedScheduleActionDescriptor(
                    kind: .openEmail,
                    title: UnifiedScheduleCalendarL10n.string("sched_hub.action.open_email", localeCode: localeCode),
                    systemImage: "arrow.up.right.square",
                    isProminent: false
                )
            )
        } else if event.kind == .scheduledSend {
            actions.append(
                UnifiedScheduleActionDescriptor(
                    kind: .viewScheduled,
                    title: UnifiedScheduleCalendarL10n.string("sched_hub.action.view_scheduled", localeCode: localeCode),
                    systemImage: "paperplane",
                    isProminent: false
                )
            )
        } else if event.kind == .recurringSend {
            actions.append(
                UnifiedScheduleActionDescriptor(
                    kind: .viewRecurring,
                    title: UnifiedScheduleCalendarL10n.string("sched_hub.action.view_recurring", localeCode: localeCode),
                    systemImage: "repeat",
                    isProminent: false
                )
            )
        }

        return (actions, safeJoinURL)
    }

    /// Formats an event's start (and optional end) timestamp for card display.
    public static func formattedTime(
        for event: UnifiedScheduleEvent,
        includeDate: Bool,
        locale: Locale
    ) -> String {
        let startStyle = includeDate
            ? Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)
            : Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
        let startStr = event.date.formatted(startStyle)
        if let end = event.endDate, end > event.date {
            return "\(startStr) – \(end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))"
        }
        return startStr
    }
}

/// Stat pill category displayed in the Schedule Hub controls bar.
public enum UnifiedScheduleStatKind: String, CaseIterable, Identifiable, Sendable, Hashable {
    case today
    case overdue
    case conflicts

    public var id: String { rawValue }
}

/// Pure descriptor for a KPI stat pill (`Today`, `Overdue`, `Conflicts`).
public struct UnifiedScheduleStatDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { kind.rawValue }
    public let kind: UnifiedScheduleStatKind
    public let text: String
    public let count: Int
    public let systemImage: String
    public let isAlertActive: Bool
    public let isInteractiveFilter: Bool
    public let isFilterSelected: Bool

    public init(
        kind: UnifiedScheduleStatKind,
        text: String,
        count: Int,
        systemImage: String,
        isAlertActive: Bool,
        isInteractiveFilter: Bool,
        isFilterSelected: Bool
    ) {
        self.kind = kind
        self.text = text
        self.count = count
        self.systemImage = systemImage
        self.isAlertActive = isAlertActive
        self.isInteractiveFilter = isInteractiveFilter
        self.isFilterSelected = isFilterSelected
    }
}

/// Pure presentation state for `UnifiedScheduleToolbarView` filter reset and interactive KPI stats.
public struct UnifiedScheduleToolbarPresentation: Equatable, Sendable {
    public let isDefaultKindSelection: Bool
    public let isSearchActive: Bool
    public let attentionOnly: Bool
    public let activeFilterCount: Int
    public let shouldShowResetButton: Bool
    public let stats: [UnifiedScheduleStatDescriptor]

    public init(
        stats: UnifiedScheduleStats,
        selectedKinds: Set<UnifiedScheduleKind>,
        attentionOnly: Bool,
        searchQuery: String,
        localeCode: String
    ) {
        let defaultKinds = selectedKinds.count == UnifiedScheduleKind.allCases.count
        let searchActive = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        self.isDefaultKindSelection = defaultKinds
        self.isSearchActive = searchActive
        self.attentionOnly = attentionOnly

        var active = 0
        if !defaultKinds { active += 1 }
        if attentionOnly { active += 1 }
        if searchActive { active += 1 }
        self.activeFilterCount = active
        self.shouldShowResetButton = active > 0

        self.stats = [
            UnifiedScheduleStatDescriptor(
                kind: .today,
                text: UnifiedScheduleCalendarL10n.format("sched_hub.stats.today", localeCode: localeCode, Int64(stats.todayCount)),
                count: stats.todayCount,
                systemImage: "sun.max.fill",
                isAlertActive: false,
                isInteractiveFilter: false,
                isFilterSelected: false
            ),
            UnifiedScheduleStatDescriptor(
                kind: .overdue,
                text: UnifiedScheduleCalendarL10n.format("sched_hub.stats.overdue", localeCode: localeCode, Int64(stats.overdueCount)),
                count: stats.overdueCount,
                systemImage: "exclamationmark.circle.fill",
                isAlertActive: stats.overdueCount > 0,
                isInteractiveFilter: true,
                isFilterSelected: attentionOnly
            ),
            UnifiedScheduleStatDescriptor(
                kind: .conflicts,
                text: UnifiedScheduleCalendarL10n.format("sched_hub.stats.conflict", localeCode: localeCode, Int64(stats.conflictCount)),
                count: stats.conflictCount,
                systemImage: "exclamationmark.triangle.fill",
                isAlertActive: stats.conflictCount > 0,
                isInteractiveFilter: true,
                isFilterSelected: attentionOnly
            ),
        ]
    }

    /// Formats the navigation period heading for Week and Month views.
    public static func periodTitle(
        viewMode: UnifiedScheduleViewMode,
        anchorDate: Date,
        weekDays: [UnifiedScheduleDaySummary],
        locale: Locale
    ) -> String {
        if viewMode == .month {
            return anchorDate.formatted(Date.FormatStyle().year().month(.wide).locale(locale))
        }
        guard let first = weekDays.first?.dayStart, let last = weekDays.last?.dayStart else {
            return anchorDate.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
        }
        let startFmt = first.formatted(Date.FormatStyle().month(.abbreviated).day().locale(locale))
        let endFmt = last.formatted(Date.FormatStyle().month(.abbreviated).day().year().locale(locale))
        return "\(startFmt) – \(endFmt)"
    }
}
