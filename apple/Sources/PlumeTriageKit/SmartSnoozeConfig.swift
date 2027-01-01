import Foundation
import PlumeModels

/// User-customizable schedule preferences for Smart Snooze named periods and presets.
public struct SmartSnoozeSchedulePrefs: Codable, Equatable, Sendable {
    public static let defaultsKey = "plume.smartSnooze.schedulePrefs"

    public static let defaultLaterTodayOffsetHours = 3
    public static let defaultMorningHour = 8
    public static let defaultMorningMinute = 30
    public static let defaultAfternoonHour = 14
    public static let defaultAfternoonMinute = 0
    public static let defaultEveningHour = 19
    public static let defaultEveningMinute = 0
    public static let defaultWeekendHour = 10
    public static let defaultWeekendMinute = 0
    public static let defaultNextWeekHour = 8
    public static let defaultNextWeekMinute = 30

    public var laterTodayOffsetHours: Int
    public var morningHour: Int
    public var morningMinute: Int
    public var afternoonHour: Int
    public var afternoonMinute: Int
    public var eveningHour: Int
    public var eveningMinute: Int
    public var weekendHour: Int
    public var weekendMinute: Int
    public var nextWeekHour: Int
    public var nextWeekMinute: Int

    public init(
        laterTodayOffsetHours: Int = defaultLaterTodayOffsetHours,
        morningHour: Int = defaultMorningHour,
        morningMinute: Int = defaultMorningMinute,
        afternoonHour: Int = defaultAfternoonHour,
        afternoonMinute: Int = defaultAfternoonMinute,
        eveningHour: Int = defaultEveningHour,
        eveningMinute: Int = defaultEveningMinute,
        weekendHour: Int = defaultWeekendHour,
        weekendMinute: Int = defaultWeekendMinute,
        nextWeekHour: Int = defaultNextWeekHour,
        nextWeekMinute: Int = defaultNextWeekMinute
    ) {
        self.laterTodayOffsetHours = Self.clampOffsetHours(laterTodayOffsetHours)
        self.morningHour = Self.clampHour(morningHour)
        self.morningMinute = Self.clampMinute(morningMinute)
        self.afternoonHour = Self.clampHour(afternoonHour)
        self.afternoonMinute = Self.clampMinute(afternoonMinute)
        self.eveningHour = Self.clampHour(eveningHour)
        self.eveningMinute = Self.clampMinute(eveningMinute)
        self.weekendHour = Self.clampHour(weekendHour)
        self.weekendMinute = Self.clampMinute(weekendMinute)
        self.nextWeekHour = Self.clampHour(nextWeekHour)
        self.nextWeekMinute = Self.clampMinute(nextWeekMinute)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            laterTodayOffsetHours: try c.decodeIfPresent(Int.self, forKey: .laterTodayOffsetHours)
                ?? Self.defaultLaterTodayOffsetHours,
            morningHour: try c.decodeIfPresent(Int.self, forKey: .morningHour)
                ?? Self.defaultMorningHour,
            morningMinute: try c.decodeIfPresent(Int.self, forKey: .morningMinute)
                ?? Self.defaultMorningMinute,
            afternoonHour: try c.decodeIfPresent(Int.self, forKey: .afternoonHour)
                ?? Self.defaultAfternoonHour,
            afternoonMinute: try c.decodeIfPresent(Int.self, forKey: .afternoonMinute)
                ?? Self.defaultAfternoonMinute,
            eveningHour: try c.decodeIfPresent(Int.self, forKey: .eveningHour)
                ?? Self.defaultEveningHour,
            eveningMinute: try c.decodeIfPresent(Int.self, forKey: .eveningMinute)
                ?? Self.defaultEveningMinute,
            weekendHour: try c.decodeIfPresent(Int.self, forKey: .weekendHour)
                ?? Self.defaultWeekendHour,
            weekendMinute: try c.decodeIfPresent(Int.self, forKey: .weekendMinute)
                ?? Self.defaultWeekendMinute,
            nextWeekHour: try c.decodeIfPresent(Int.self, forKey: .nextWeekHour)
                ?? Self.defaultNextWeekHour,
            nextWeekMinute: try c.decodeIfPresent(Int.self, forKey: .nextWeekMinute)
                ?? Self.defaultNextWeekMinute
        )
    }

    public static func clampOffsetHours(_ value: Int) -> Int {
        min(12, max(1, value))
    }

    public static func clampHour(_ value: Int) -> Int {
        min(23, max(0, value))
    }

    public static func clampMinute(_ value: Int) -> Int {
        min(59, max(0, value))
    }

    public static func clampMinuteOfDay(_ value: Int) -> Int {
        min(1439, max(0, value))
    }

    public static func formatClock(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", clampHour(hour), clampMinute(minute))
    }

    public static func formatMinuteOfDay(_ minuteOfDay: Int) -> String {
        let clamped = clampMinuteOfDay(minuteOfDay)
        return formatClock(hour: clamped / 60, minute: clamped % 60)
    }

    public var morningMinuteOfDay: Int {
        get { morningHour * 60 + morningMinute }
        set {
            let clamped = Self.clampMinuteOfDay(newValue)
            morningHour = clamped / 60
            morningMinute = clamped % 60
        }
    }

    public var afternoonMinuteOfDay: Int {
        get { afternoonHour * 60 + afternoonMinute }
        set {
            let clamped = Self.clampMinuteOfDay(newValue)
            afternoonHour = clamped / 60
            afternoonMinute = clamped % 60
        }
    }

    public var eveningMinuteOfDay: Int {
        get { eveningHour * 60 + eveningMinute }
        set {
            let clamped = Self.clampMinuteOfDay(newValue)
            eveningHour = clamped / 60
            eveningMinute = clamped % 60
        }
    }

    public var weekendMinuteOfDay: Int {
        get { weekendHour * 60 + weekendMinute }
        set {
            let clamped = Self.clampMinuteOfDay(newValue)
            weekendHour = clamped / 60
            weekendMinute = clamped % 60
        }
    }

    public var nextWeekMinuteOfDay: Int {
        get { nextWeekHour * 60 + nextWeekMinute }
        set {
            let clamped = Self.clampMinuteOfDay(newValue)
            nextWeekHour = clamped / 60
            nextWeekMinute = clamped % 60
        }
    }

    /// Loads persisted schedule preferences, returning clean defaults without touching
    /// `UserDefaults` when `--demo` mode is active.
    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> SmartSnoozeSchedulePrefs {
        guard !isDemoMode,
              let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(SmartSnoozeSchedulePrefs.self, from: data) else {
            return SmartSnoozeSchedulePrefs()
        }
        return decoded
    }

    /// Persists schedule preferences unless running in `--demo` mode.
    public static func save(
        _ prefs: SmartSnoozeSchedulePrefs,
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode, let data = try? JSONEncoder().encode(prefs) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}

public enum SmartSnoozePresetKind: String, CaseIterable, Identifiable, Sendable {
    case laterToday = "later_today"
    case tonight = "tonight"
    case tomorrowMorning = "tomorrow_morning"
    case thisWeekend = "this_weekend"
    case nextWeek = "next_week"
    case nextMonth = "next_month"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .laterToday: "snooze.preset.later_today"
        case .tonight: "snooze.preset.tonight"
        case .tomorrowMorning: "snooze.preset.tomorrow_morning"
        case .thisWeekend: "snooze.preset.this_weekend"
        case .nextWeek: "snooze.preset.next_week"
        case .nextMonth: "snooze.preset.next_month"
        }
    }

    public var systemImage: String {
        switch self {
        case .laterToday: "clock"
        case .tonight: "moon.stars"
        case .tomorrowMorning: "sunrise"
        case .thisWeekend: "sun.max"
        case .nextWeek: "calendar.badge.clock"
        case .nextMonth: "calendar"
        }
    }
}

public struct SmartSnoozePreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: SmartSnoozePresetKind
    public let quickIndex: Int
    public let title: String
    public let subtitle: String
    public let icon: String
    public let targetDate: Date

    public init(
        kind: SmartSnoozePresetKind,
        quickIndex: Int,
        title: String,
        subtitle: String,
        icon: String,
        targetDate: Date
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.quickIndex = quickIndex
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.targetDate = targetDate
    }
}

public enum SmartSnoozePresetBuilder {
    public static func presets(
        prefs: SmartSnoozeSchedulePrefs,
        now: Date = Date(),
        calendar: Calendar = .current,
        localeCode: String = "en"
    ) -> [SmartSnoozePreset] {
        SmartSnoozePresetKind.allCases.enumerated().map { idx, kind in
            let target = targetDate(for: kind, prefs: prefs, now: now, calendar: calendar)
            return SmartSnoozePreset(
                kind: kind,
                quickIndex: idx + 1,
                title: SmartSnoozeL10n.string(kind.l10nKey, localeCode: localeCode),
                subtitle: ReminderTimeFormatter.compactLabel(
                    until: target,
                    now: now,
                    localeCode: localeCode,
                    calendar: calendar
                ),
                icon: kind.systemImage,
                targetDate: target
            )
        }
    }

    public static func targetDate(
        for kind: SmartSnoozePresetKind,
        prefs: SmartSnoozeSchedulePrefs,
        now: Date,
        calendar: Calendar
    ) -> Date {
        let startOfToday = calendar.startOfDay(for: now)
        let weekday = calendar.component(.weekday, from: startOfToday) // 1=Sun ... 7=Sat

        switch kind {
        case .laterToday:
            return calendar.date(byAdding: .hour, value: prefs.laterTodayOffsetHours, to: now)
                ?? now.addingTimeInterval(TimeInterval(prefs.laterTodayOffsetHours * 3600))

        case .tonight:
            let todayEvening = dateOnDay(
                startOfToday,
                hour: prefs.eveningHour,
                minute: prefs.eveningMinute,
                calendar: calendar
            )
            if todayEvening > now {
                return todayEvening
            }
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)
                ?? startOfToday.addingTimeInterval(86400)
            return dateOnDay(
                tomorrow,
                hour: prefs.eveningHour,
                minute: prefs.eveningMinute,
                calendar: calendar
            )

        case .tomorrowMorning:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)
                ?? startOfToday.addingTimeInterval(86400)
            return dateOnDay(
                tomorrow,
                hour: prefs.morningHour,
                minute: prefs.morningMinute,
                calendar: calendar
            )

        case .thisWeekend:
            var daysUntilSaturday = (7 - weekday + 7) % 7
            let candidateDay = calendar.date(byAdding: .day, value: daysUntilSaturday, to: startOfToday)
                ?? startOfToday
            let candidate = dateOnDay(
                candidateDay,
                hour: prefs.weekendHour,
                minute: prefs.weekendMinute,
                calendar: calendar
            )
            if candidate > now {
                return candidate
            }
            daysUntilSaturday += 7
            let nextSat = calendar.date(byAdding: .day, value: daysUntilSaturday, to: startOfToday)
                ?? startOfToday.addingTimeInterval(TimeInterval(daysUntilSaturday * 86400))
            return dateOnDay(
                nextSat,
                hour: prefs.weekendHour,
                minute: prefs.weekendMinute,
                calendar: calendar
            )

        case .nextWeek:
            let rawDelta = (2 - weekday + 7) % 7
            let daysUntilNextMonday = rawDelta == 0 ? 7 : rawDelta
            let nextMonday = calendar.date(byAdding: .day, value: daysUntilNextMonday, to: startOfToday)
                ?? startOfToday.addingTimeInterval(TimeInterval(daysUntilNextMonday * 86400))
            return dateOnDay(
                nextMonday,
                hour: prefs.nextWeekHour,
                minute: prefs.nextWeekMinute,
                calendar: calendar
            )

        case .nextMonth:
            let nextMonthDay = calendar.date(byAdding: .month, value: 1, to: startOfToday)
                ?? startOfToday.addingTimeInterval(30 * 86400)
            return dateOnDay(
                nextMonthDay,
                hour: prefs.morningHour,
                minute: prefs.morningMinute,
                calendar: calendar
            )
        }
    }

    private static func dateOnDay(
        _ day: Date,
        hour: Int,
        minute: Int,
        calendar: Calendar
    ) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day], from: day)
        comps.hour = SmartSnoozeSchedulePrefs.clampHour(hour)
        comps.minute = SmartSnoozeSchedulePrefs.clampMinute(minute)
        comps.second = 0
        return calendar.date(from: comps) ?? day
    }
}
