import Foundation
import PlumeModels

/// Wake-up time bucket for a snoozed email.
public enum SnoozedQueueBucket: String, Codable, Sendable, CaseIterable, Hashable {
    case wakingToday
    case tomorrow
    case thisWeek
    case later
}

/// Filter options for the Snoozed Queue Wake-Up Timeline bar.
public enum SnoozedQueueFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case wakingToday
    case tomorrow
    case thisWeek
    case later

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "clock"
        case .wakingToday: "sun.max"
        case .tomorrow: "sunrise"
        case .thisWeek: "calendar"
        case .later: "calendar.badge.clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all: SnoozedQueueL10n.string("snoozed.queue.filter.all", localeCode: localeCode)
        case .wakingToday: SnoozedQueueL10n.string("snoozed.queue.filter.waking_today", localeCode: localeCode)
        case .tomorrow: SnoozedQueueL10n.string("snoozed.queue.filter.tomorrow", localeCode: localeCode)
        case .thisWeek: SnoozedQueueL10n.string("snoozed.queue.filter.this_week", localeCode: localeCode)
        case .later: SnoozedQueueL10n.string("snoozed.queue.filter.later", localeCode: localeCode)
        }
    }
}

/// Sort modes for the Snoozed smart folder.
public enum SnoozedQueueSort: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case soonestWake
    case newestReceived

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .soonestWake: SnoozedQueueL10n.string("snoozed.queue.sort.soonest_wake", localeCode: localeCode)
        case .newestReceived: SnoozedQueueL10n.string("snoozed.queue.sort.newest", localeCode: localeCode)
        }
    }
}

/// Aggregated wake-bucket counts across active snoozed messages.
public struct SnoozedQueueCounts: Equatable, Sendable {
    public let total: Int
    public let wakingToday: Int
    public let tomorrow: Int
    public let thisWeek: Int
    public let later: Int

    public init(total: Int, wakingToday: Int, tomorrow: Int, thisWeek: Int, later: Int) {
        self.total = total
        self.wakingToday = wakingToday
        self.tomorrow = tomorrow
        self.thisWeek = thisWeek
        self.later = later
    }

    public static let zero = SnoozedQueueCounts(
        total: 0,
        wakingToday: 0,
        tomorrow: 0,
        thisWeek: 0,
        later: 0
    )

    public func count(for filter: SnoozedQueueFilter) -> Int {
        switch filter {
        case .all: total
        case .wakingToday: wakingToday
        case .tomorrow: tomorrow
        case .thisWeek: thisWeek
        case .later: later
        }
    }
}

/// Pure, deterministic engine for snoozed wake-up bucketing, queue sorting,
/// clean 09:00 push timestamp calculation, and bilingual wake countdown labels.
public enum SnoozedQueueEngine {
    /// Classifies a snooze wake timestamp into `.wakingToday`, `.tomorrow`, `.thisWeek`, or `.later`.
    /// Past-due wake timestamps safely land in `.wakingToday` for immediate attention.
    public static func classify(
        snoozeUntilTs: Int64,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SnoozedQueueBucket {
        let nowTs = Int64(now.timeIntervalSince1970)
        if snoozeUntilTs <= nowTs {
            return .wakingToday
        }

        let targetDate = Date(timeIntervalSince1970: TimeInterval(snoozeUntilTs))
        let startOfToday = calendar.startOfDay(for: now)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? startOfToday.addingTimeInterval(86_400)
        if targetDate < startOfTomorrow {
            return .wakingToday
        }

        let startOfDayAfterTomorrow = calendar.date(byAdding: .day, value: 2, to: startOfToday)
            ?? startOfToday.addingTimeInterval(2 * 86_400)
        if targetDate < startOfDayAfterTomorrow {
            return .tomorrow
        }

        let startOfNextWeek = calendar.date(byAdding: .day, value: 7, to: startOfToday)
            ?? startOfToday.addingTimeInterval(7 * 86_400)
        if targetDate < startOfNextWeek {
            return .thisWeek
        }

        return .later
    }

    /// Convenience overload classifying a `MessageSummary` if `snoozeUntilTs` is present.
    public static func classify(
        _ message: MessageSummary,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SnoozedQueueBucket? {
        guard let ts = message.snoozeUntilTs else { return nil }
        return classify(snoozeUntilTs: ts, now: now, calendar: calendar)
    }

    /// Counts active snoozed messages by wake bucket, ignoring messages without `snoozeUntilTs`.
    public static func counts(
        _ messages: [MessageSummary],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SnoozedQueueCounts {
        var total = 0
        var wakingToday = 0
        var tomorrow = 0
        var thisWeek = 0
        var later = 0

        for msg in messages {
            guard let ts = msg.snoozeUntilTs else { continue }
            total += 1
            switch classify(snoozeUntilTs: ts, now: now, calendar: calendar) {
            case .wakingToday: wakingToday += 1
            case .tomorrow: tomorrow += 1
            case .thisWeek: thisWeek += 1
            case .later: later += 1
            }
        }

        return SnoozedQueueCounts(
            total: total,
            wakingToday: wakingToday,
            tomorrow: tomorrow,
            thisWeek: thisWeek,
            later: later
        )
    }

    /// Filters active snoozed messages by wake bucket and sorts deterministically.
    public static func filterAndSort(
        _ messages: [MessageSummary],
        filter: SnoozedQueueFilter,
        sort: SnoozedQueueSort,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MessageSummary] {
        let filtered = messages.filter { msg in
            guard let ts = msg.snoozeUntilTs else { return false }
            switch filter {
            case .all:
                return true
            case .wakingToday:
                return classify(snoozeUntilTs: ts, now: now, calendar: calendar) == .wakingToday
            case .tomorrow:
                return classify(snoozeUntilTs: ts, now: now, calendar: calendar) == .tomorrow
            case .thisWeek:
                return classify(snoozeUntilTs: ts, now: now, calendar: calendar) == .thisWeek
            case .later:
                return classify(snoozeUntilTs: ts, now: now, calendar: calendar) == .later
            }
        }

        return filtered.sorted { lhs, rhs in
            let lhsTs = lhs.snoozeUntilTs ?? Int64.max
            let rhsTs = rhs.snoozeUntilTs ?? Int64.max
            switch sort {
            case .soonestWake:
                if lhsTs != rhsTs { return lhsTs < rhsTs }
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                return lhs.id < rhs.id
            case .newestReceived:
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                if lhsTs != rhsTs { return lhsTs < rhsTs }
                return lhs.id < rhs.id
            }
        }
    }

    /// Computes a clean local 09:00:00 wake timestamp `+days` from `max(existingWake, now)`,
    /// guaranteeing the returned timestamp is strictly in the future relative to `now`.
    public static func nextPushTimestamp(
        from existingWakeTs: Int64?,
        days: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int64 {
        let clampedDays = max(1, days)
        let nowTs = Int64(now.timeIntervalSince1970)
        let baseDate: Date
        if let existingWakeTs, existingWakeTs > nowTs {
            baseDate = Date(timeIntervalSince1970: TimeInterval(existingWakeTs))
        } else {
            baseDate = now
        }

        let targetDay = calendar.date(byAdding: .day, value: clampedDays, to: baseDate)
            ?? baseDate.addingTimeInterval(TimeInterval(clampedDays * 86_400))
        var normalized = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: targetDay) ?? targetDay
        if Int64(normalized.timeIntervalSince1970) <= nowTs {
            normalized = calendar.date(byAdding: .day, value: 1, to: normalized)
                ?? normalized.addingTimeInterval(86_400)
        }
        return Int64(normalized.timeIntervalSince1970)
    }

    /// Formats a localized countdown badge for a snoozed message (e.g. `Wakes in 2h`,
    /// `Tomorrow 09:00`, `2小时后唤醒`, `明天 09:00`).
    public static func wakeCountdownLabel(
        snoozeUntilTs: Int64,
        now: Date = Date(),
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        let nowTs = Int64(now.timeIntervalSince1970)
        if snoozeUntilTs <= nowTs {
            return SnoozedQueueL10n.string("snoozed.queue.label.waking_now", localeCode: localeCode)
        }

        switch classify(snoozeUntilTs: snoozeUntilTs, now: now, calendar: calendar) {
        case .wakingToday:
            let remaining = snoozeUntilTs - nowTs
            if remaining >= 3_540 {
                let hours = max(1, (remaining + 60) / 3_600)
                return SnoozedQueueL10n.format(
                    "snoozed.queue.label.wakes_in_hours",
                    localeCode: localeCode,
                    hours
                )
            }
            let mins = max(1, (remaining + 30) / 60)
            return SnoozedQueueL10n.format(
                "snoozed.queue.label.wakes_in_minutes",
                localeCode: localeCode,
                mins
            )

        case .tomorrow:
            let targetDate = Date(timeIntervalSince1970: TimeInterval(snoozeUntilTs))
            let comps = calendar.dateComponents([.hour, .minute], from: targetDate)
            let timeText = String(format: "%02d:%02d", comps.hour ?? 9, comps.minute ?? 0)
            return SnoozedQueueL10n.format(
                "snoozed.queue.label.tomorrow_time",
                localeCode: localeCode,
                timeText
            )

        case .thisWeek, .later:
            let startOfToday = calendar.startOfDay(for: now)
            let targetDate = Date(timeIntervalSince1970: TimeInterval(snoozeUntilTs))
            let startOfTarget = calendar.startOfDay(for: targetDate)
            let dayDiff = max(
                2,
                Int64(calendar.dateComponents([.day], from: startOfToday, to: startOfTarget).day ?? 2)
            )
            return SnoozedQueueL10n.format(
                "snoozed.queue.label.wakes_in_days",
                localeCode: localeCode,
                dayDiff
            )
        }
    }
}
