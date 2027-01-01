import Foundation
import PlumeModels

/// Semantic lifecycle status for a recurring email schedule.
public enum RecurringScheduleStatusKind: String, Equatable, Hashable, Sendable {
    case active
    case paused
    case completed

    public init(schedule: RecurringSchedule) {
        if schedule.isCompleted {
            self = .completed
        } else if schedule.enabled {
            self = .active
        } else {
            self = .paused
        }
    }

    public func badgeText(localeCode: String) -> String {
        RecurringEmailL10n.string("rec.status.\(rawValue)", localeCode: localeCode)
    }

    /// Whether a schedule in this status allows resuming or pausing via its lifecycle toggle.
    public var allowsPauseResume: Bool {
        self != .completed
    }

    /// Resolves whether the Pause/Resume action button should be enabled for a specific schedule draft.
    public static func canTogglePause(for schedule: RecurringSchedule) -> Bool {
        schedule.enabled || !schedule.isCompleted
    }
}

/// Aggregated schedule counts rendered in the studio sidebar header.
public struct RecurringSidebarSummary: Equatable, Sendable {
    public let totalCount: Int
    public let activeCount: Int
    public let pausedCount: Int
    public let completedCount: Int
    public let countBadgeText: String
    public let activeBadgeText: String

    public init(schedules: [RecurringSchedule], localeCode: String) {
        var active = 0
        var paused = 0
        var completed = 0
        for schedule in schedules {
            switch RecurringScheduleStatusKind(schedule: schedule) {
            case .active: active += 1
            case .paused: paused += 1
            case .completed: completed += 1
            }
        }
        self.totalCount = schedules.count
        self.activeCount = active
        self.pausedCount = paused
        self.completedCount = completed
        self.countBadgeText = RecurringEmailL10n.format(
            "rec.sidebar.count_badge",
            localeCode: localeCode,
            Int64(schedules.count)
        )
        self.activeBadgeText = RecurringEmailL10n.format(
            "rec.sidebar.active_count",
            localeCode: localeCode,
            Int64(active)
        )
    }
}

/// Semantic identifier for secondary footer buttons in the recurring studio.
public enum RecurringFooterSecondaryActionKind: String, Equatable, Hashable, Sendable {
    case delete
    case togglePause
    case runNow
}

/// Pure presentation descriptor for a secondary action button in the footer bar.
public struct RecurringFooterSecondaryAction: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: RecurringFooterSecondaryActionKind
    public let title: String
    public let systemImage: String
    public let isDisabled: Bool
    public let isDestructive: Bool

    public init(
        kind: RecurringFooterSecondaryActionKind,
        title: String,
        systemImage: String,
        isDisabled: Bool,
        isDestructive: Bool = false
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.title = title
        self.systemImage = systemImage
        self.isDisabled = isDisabled
        self.isDestructive = isDestructive
    }
}

/// Pure presentation descriptor for the primary Save button in the footer bar.
public struct RecurringFooterPrimaryAction: Equatable, Hashable, Sendable {
    public let title: String
    public let isDisabled: Bool

    public init(title: String, isDisabled: Bool) {
        self.title = title
        self.isDisabled = isDisabled
    }
}

/// Pure presentation state for the recurring studio footer bar and validation banner.
public struct RecurringFooterState: Equatable, Sendable {
    public let secondaryActions: [RecurringFooterSecondaryAction]
    public let primaryAction: RecurringFooterPrimaryAction
    public let validationMessage: String?

    public var showsValidationBanner: Bool { validationMessage != nil }

    public init(
        schedule: RecurringSchedule,
        isSaving: Bool,
        isRunningNow: Bool,
        validationError: String?,
        localeCode: String
    ) {
        let isSaved = !schedule.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let trimmedValidation = validationError?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedValidation = (trimmedValidation?.isEmpty == false) ? trimmedValidation : nil

        if isSaved {
            let pauseTitle = RecurringEmailL10n.string(
                schedule.enabled ? "rec.action.pause" : "rec.action.resume",
                localeCode: localeCode
            )
            let pauseIcon = schedule.enabled ? "pause.circle" : "play.circle"
            let canTogglePause = RecurringScheduleStatusKind.canTogglePause(for: schedule)
            let runNowTitle = RecurringEmailL10n.string(
                isRunningNow ? "rec.action.running" : "rec.action.run_now",
                localeCode: localeCode
            )
            self.secondaryActions = [
                RecurringFooterSecondaryAction(
                    kind: .delete,
                    title: RecurringEmailL10n.string("rec.action.delete", localeCode: localeCode),
                    systemImage: "trash",
                    isDisabled: isSaving || isRunningNow,
                    isDestructive: true
                ),
                RecurringFooterSecondaryAction(
                    kind: .togglePause,
                    title: pauseTitle,
                    systemImage: pauseIcon,
                    isDisabled: !canTogglePause || isSaving
                ),
                RecurringFooterSecondaryAction(
                    kind: .runNow,
                    title: runNowTitle,
                    systemImage: "paperplane",
                    isDisabled: isRunningNow || isSaving
                ),
            ]
        } else {
            self.secondaryActions = []
        }

        self.primaryAction = RecurringFooterPrimaryAction(
            title: RecurringEmailL10n.string(
                isSaving ? "rec.action.saving" : "rec.action.save",
                localeCode: localeCode
            ),
            isDisabled: isSaving || normalizedValidation != nil
        )
        self.validationMessage = normalizedValidation
    }
}

/// Deterministic time, timezone offset, and progress formatters for the recurring studio.
public enum RecurringTimeFormatter: Sendable {
    public static func formatUTCOffset(_ minutes: Int) -> String {
        if minutes == 0 { return "UTC" }
        let sign = minutes >= 0 ? "+" : "-"
        let absMin = abs(minutes)
        return String(format: "UTC%@%02d:%02d", sign, absMin / 60, absMin % 60)
    }

    public static func timezoneChoices(including offsetMinutes: Int) -> [Int] {
        var set = Set(RecurringSchedule.commonTimezoneOffsets)
        set.insert(offsetMinutes)
        return set.sorted()
    }

    public static func runCountSummary(for schedule: RecurringSchedule, localeCode: String) -> String {
        if let maxRuns = schedule.maxRuns {
            return RecurringEmailL10n.format(
                "rec.field.run_count_max",
                localeCode: localeCode,
                Int64(schedule.runCount),
                Int64(maxRuns)
            )
        }
        return RecurringEmailL10n.format(
            "rec.field.run_count",
            localeCode: localeCode,
            Int64(schedule.runCount)
        )
    }

    public static func formatScheduledTimestamp(
        _ timestamp: Int64,
        tzOffsetMinutes: Int,
        localeCode: String
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localeCode)
        formatter.timeZone = TimeZone(secondsFromGMT: tzOffsetMinutes * 60) ?? TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd (EEE) HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    public static func enabledStatusHint(for schedule: RecurringSchedule, localeCode: String) -> String {
        switch RecurringScheduleStatusKind(schedule: schedule) {
        case .completed:
            return RecurringEmailL10n.string("rec.field.enabled_completed_hint", localeCode: localeCode)
        case .active:
            return RecurringEmailL10n.string("rec.field.enabled_hint", localeCode: localeCode)
        case .paused:
            return RecurringEmailL10n.string("rec.field.enabled_paused_hint", localeCode: localeCode)
        }
    }
}

/// Facade namespace grouping pure presentation helpers for `RecurringEmailsStudioSheetView`.
public enum RecurringEmailsPresentationModel: Sendable {
    public static func statusKind(for schedule: RecurringSchedule) -> RecurringScheduleStatusKind {
        RecurringScheduleStatusKind(schedule: schedule)
    }

    public static func sidebarSummary(
        for schedules: [RecurringSchedule],
        localeCode: String
    ) -> RecurringSidebarSummary {
        RecurringSidebarSummary(schedules: schedules, localeCode: localeCode)
    }

    public static func footerState(
        for schedule: RecurringSchedule,
        isSaving: Bool,
        isRunningNow: Bool,
        validationError: String?,
        localeCode: String
    ) -> RecurringFooterState {
        RecurringFooterState(
            schedule: schedule,
            isSaving: isSaving,
            isRunningNow: isRunningNow,
            validationError: validationError,
            localeCode: localeCode
        )
    }
}
