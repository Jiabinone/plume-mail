import Foundation
import PlumeModels

/// User configuration for Focus Mode, scheduled Quiet Hours, and urgent break-through rules.
public struct FocusModeConfig: Codable, Equatable, Sendable {
    public var quietHoursEnabled: Bool
    public var quietStartMinute: Int
    public var quietEndMinute: Int
    public var quietWeekendsAllDay: Bool
    public var allowVipBreakthrough: Bool
    public var allowOtpBreakthrough: Bool
    public var hideUnreadBadgesInFocus: Bool

    public static let defaultQuietStartMinute: Int = 22 * 60 // 22:00
    public static let defaultQuietEndMinute: Int = 8 * 60   // 08:00

    public init(
        quietHoursEnabled: Bool = false,
        quietStartMinute: Int = FocusModeConfig.defaultQuietStartMinute,
        quietEndMinute: Int = FocusModeConfig.defaultQuietEndMinute,
        quietWeekendsAllDay: Bool = false,
        allowVipBreakthrough: Bool = true,
        allowOtpBreakthrough: Bool = true,
        hideUnreadBadgesInFocus: Bool = true
    ) {
        self.quietHoursEnabled = quietHoursEnabled
        self.quietStartMinute = Self.clampedMinute(quietStartMinute)
        self.quietEndMinute = Self.clampedMinute(quietEndMinute)
        self.quietWeekendsAllDay = quietWeekendsAllDay
        self.allowVipBreakthrough = allowVipBreakthrough
        self.allowOtpBreakthrough = allowOtpBreakthrough
        self.hideUnreadBadgesInFocus = hideUnreadBadgesInFocus
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.quietHoursEnabled = try c.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? false
        let rawStart = try c.decodeIfPresent(Int.self, forKey: .quietStartMinute) ?? Self.defaultQuietStartMinute
        let rawEnd = try c.decodeIfPresent(Int.self, forKey: .quietEndMinute) ?? Self.defaultQuietEndMinute
        self.quietStartMinute = Self.clampedMinute(rawStart)
        self.quietEndMinute = Self.clampedMinute(rawEnd)
        self.quietWeekendsAllDay = try c.decodeIfPresent(Bool.self, forKey: .quietWeekendsAllDay) ?? false
        self.allowVipBreakthrough = try c.decodeIfPresent(Bool.self, forKey: .allowVipBreakthrough) ?? true
        self.allowOtpBreakthrough = try c.decodeIfPresent(Bool.self, forKey: .allowOtpBreakthrough) ?? true
        self.hideUnreadBadgesInFocus = try c.decodeIfPresent(Bool.self, forKey: .hideUnreadBadgesInFocus) ?? true
    }

    public static func clampedMinute(_ minute: Int) -> Int {
        min(max(minute, 0), 1439)
    }

    /// Formats a minute-of-day (`0...1439`) as zero-padded `HH:mm`.
    public static func formatMinute(_ minute: Int) -> String {
        let clamped = clampedMinute(minute)
        let hour = clamped / 60
        let min = clamped % 60
        return String(format: "%02d:%02d", hour, min)
    }
}

/// Quick-start durations for timed Focus Mode sessions.
public enum FocusSessionPreset: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case minutes25 = "minutes_25"
    case minutes50 = "minutes_50"
    case minutes90 = "minutes_90"
    case untilTomorrowMorning = "until_tomorrow_morning"

    public var id: String { rawValue }

    public func endDate(
        from start: Date,
        calendar: Calendar = .current,
        morningHour: Int = 8
    ) -> Date {
        switch self {
        case .minutes25:
            return start.addingTimeInterval(25 * 60)
        case .minutes50:
            return start.addingTimeInterval(50 * 60)
        case .minutes90:
            return start.addingTimeInterval(90 * 60)
        case .untilTomorrowMorning:
            let startOfToday = calendar.startOfDay(for: start)
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday),
               let target = calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: tomorrow) {
                return target
            }
            return start.addingTimeInterval(12 * 3600)
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .minutes25:
            return FocusModeL10n.string("focus.preset.25m", localeCode: localeCode)
        case .minutes50:
            return FocusModeL10n.string("focus.preset.50m", localeCode: localeCode)
        case .minutes90:
            return FocusModeL10n.string("focus.preset.90m", localeCode: localeCode)
        case .untilTomorrowMorning:
            return FocusModeL10n.string("focus.preset.tomorrow", localeCode: localeCode)
        }
    }
}

/// Active timed Focus Mode session.
public struct FocusSession: Codable, Equatable, Sendable {
    public var startedAt: Date
    public var endsAt: Date
    public var preset: FocusSessionPreset

    public init(startedAt: Date, endsAt: Date, preset: FocusSessionPreset) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.preset = preset
    }

    public func isActive(at now: Date = Date()) -> Bool {
        now >= startedAt && now < endsAt
    }

    public func remainingMinutes(at now: Date = Date()) -> Int {
        guard isActive(at: now) else { return 0 }
        let seconds = endsAt.timeIntervalSince(now)
        return max(1, Int(ceil(seconds / 60.0)))
    }
}

/// Summary of an incoming mail notification silently held while Focus or Quiet Hours is active.
public struct HeldNotificationRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var senderName: String
    public var subject: String
    public var receivedAt: Date

    public init(id: String, senderName: String, subject: String, receivedAt: Date) {
        self.id = id
        self.senderName = senderName
        self.subject = subject
        self.receivedAt = receivedAt
    }
}

/// Bounded FIFO queue helper for held notification records.
public enum HeldNotificationQueue {
    public static let maxCount: Int = 50

    public static func append(
        _ record: HeldNotificationRecord,
        to queue: [HeldNotificationRecord],
        maxCount: Int = HeldNotificationQueue.maxCount
    ) -> [HeldNotificationRecord] {
        let cap = max(0, maxCount)
        guard cap > 0 else { return [] }
        var updated = queue.filter { $0.id != record.id }
        updated.append(record)
        if updated.count > cap {
            updated.removeFirst(updated.count - cap)
        }
        return updated
    }
}

/// Reason Focus Mode is currently suppressing regular notifications.
public enum FocusActiveReason: Equatable, Sendable {
    case session(remainingMinutes: Int)
    case quietHours
    case weekendQuiet
}

/// Reason an urgent notification bypassed active Focus / Quiet Hours.
public enum BreakthroughReason: String, Codable, Equatable, Sendable {
    case vip
    case otp
}

/// Notification routing decision returned by `FocusModeEvaluator`.
public enum NotificationDeliveryDecision: Equatable, Sendable {
    case deliver
    case deliverBreakthrough(BreakthroughReason)
    case hold(FocusActiveReason)
}

/// Pure, deterministic evaluator for Quiet Hours schedules, Focus sessions, and VIP/OTP break-through rules.
public enum FocusModeEvaluator {
    public static func isQuietHoursActive(
        at date: Date,
        config: FocusModeConfig,
        calendar: Calendar = .current
    ) -> Bool {
        if config.quietWeekendsAllDay && calendar.isDateInWeekend(date) {
            return true
        }
        guard config.quietHoursEnabled else {
            return false
        }
        let start = FocusModeConfig.clampedMinute(config.quietStartMinute)
        let end = FocusModeConfig.clampedMinute(config.quietEndMinute)
        guard start != end else {
            return false
        }
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let minuteOfDay = hour * 60 + minute
        if start < end {
            return minuteOfDay >= start && minuteOfDay < end
        } else {
            // Midnight-wrapping window (e.g. 22:00 -> 08:00)
            return minuteOfDay >= start || minuteOfDay < end
        }
    }

    public static func isFocusActive(
        at date: Date,
        config: FocusModeConfig,
        session: FocusSession?,
        calendar: Calendar = .current
    ) -> FocusActiveReason? {
        if let session, session.isActive(at: date) {
            return .session(remainingMinutes: session.remainingMinutes(at: date))
        }
        if config.quietWeekendsAllDay && calendar.isDateInWeekend(date) {
            return .weekendQuiet
        }
        if isQuietHoursActive(at: date, config: config, calendar: calendar) {
            return .quietHours
        }
        return nil
    }

    public static func shouldDeliverNotification(
        at date: Date,
        config: FocusModeConfig,
        session: FocusSession?,
        isVip: Bool,
        isOtp: Bool,
        calendar: Calendar = .current
    ) -> NotificationDeliveryDecision {
        guard let reason = isFocusActive(at: date, config: config, session: session, calendar: calendar) else {
            return .deliver
        }
        if isOtp && config.allowOtpBreakthrough {
            return .deliverBreakthrough(.otp)
        }
        if isVip && config.allowVipBreakthrough {
            return .deliverBreakthrough(.vip)
        }
        return .hold(reason)
    }
}
