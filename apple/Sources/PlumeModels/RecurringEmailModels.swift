import Foundation

/// Recurrence cadence matching `plume_core::RecurrenceCadence`.
public enum RecurrenceCadence: String, Codable, Hashable, CaseIterable, Identifiable, Sendable {
    case daily = "daily"
    case weekdays = "weekdays"
    case weekly = "weekly"
    case biweekly = "biweekly"
    case monthly = "monthly"
    case lastDayOfMonth = "last_day_of_month"

    public var id: String { rawValue }

    public var usesWeekday: Bool {
        self == .weekly || self == .biweekly
    }

    public var usesDayOfMonth: Bool {
        self == .monthly
    }

    public var systemImage: String {
        switch self {
        case .daily: return "sun.max"
        case .weekdays: return "briefcase"
        case .weekly: return "calendar"
        case .biweekly: return "calendar.badge.plus"
        case .monthly: return "calendar.circle"
        case .lastDayOfMonth: return "calendar.badge.exclamationmark"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RecurringEmailL10n.string("rec.cadence.\(rawValue)", localeCode: localeCode)
    }
}

/// Execution outcome recorded in `recurring_runs`.
public enum RecurringRunStatus: String, Codable, Hashable, CaseIterable, Sendable {
    case enqueued = "enqueued"
    case manual = "manual"
    case skipped = "skipped"

    public func localizedTitle(localeCode: String) -> String {
        RecurringEmailL10n.string("rec.run_status.\(rawValue)", localeCode: localeCode)
    }
}

/// Domain model matching `plume_core::RecurringSchedule`.
public struct RecurringSchedule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var accountId: String
    public var title: String
    public var to: [EmailAddress]
    public var cc: [EmailAddress]
    public var bcc: [EmailAddress]
    public var subject: String
    public var textBody: String
    public var cadence: RecurrenceCadence
    public var hour: Int
    public var minute: Int
    public var tzOffsetMinutes: Int
    public var weekday: Int?
    public var dayOfMonth: Int?
    public var enabled: Bool
    public var nextRunTs: Int64?
    public var endAtTs: Int64?
    public var maxRuns: Int?
    public var runCount: Int
    public var lastRunTs: Int64?
    public var lastOutboxId: String?
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case accountId = "account_id"
        case title
        case to
        case cc
        case bcc
        case subject
        case textBody = "text_body"
        case cadence
        case hour
        case minute
        case tzOffsetMinutes = "tz_offset_minutes"
        case weekday
        case dayOfMonth = "day_of_month"
        case enabled
        case nextRunTs = "next_run_ts"
        case endAtTs = "end_at_ts"
        case maxRuns = "max_runs"
        case runCount = "run_count"
        case lastRunTs = "last_run_ts"
        case lastOutboxId = "last_outbox_id"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String = "",
        accountId: String,
        title: String = "",
        to: [EmailAddress] = [],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String = "",
        textBody: String = "",
        cadence: RecurrenceCadence = .weekly,
        hour: Int = 9,
        minute: Int = 30,
        tzOffsetMinutes: Int = TimeZone.current.secondsFromGMT() / 60,
        weekday: Int? = 1,
        dayOfMonth: Int? = 1,
        enabled: Bool = true,
        nextRunTs: Int64? = nil,
        endAtTs: Int64? = nil,
        maxRuns: Int? = nil,
        runCount: Int = 0,
        lastRunTs: Int64? = nil,
        lastOutboxId: String? = nil,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.accountId = accountId
        self.title = title
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.textBody = textBody
        self.cadence = cadence
        self.hour = hour
        self.minute = minute
        self.tzOffsetMinutes = tzOffsetMinutes
        self.weekday = weekday
        self.dayOfMonth = dayOfMonth
        self.enabled = enabled
        self.nextRunTs = nextRunTs
        self.endAtTs = endAtTs
        self.maxRuns = maxRuns
        self.runCount = runCount
        self.lastRunTs = lastRunTs
        self.lastOutboxId = lastOutboxId
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public var isCompleted: Bool {
        if let maxRuns, runCount >= maxRuns { return true }
        return false
    }

    public var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }

    public var formattedTimezoneOffset: String {
        if tzOffsetMinutes == 0 { return "UTC" }
        let sign = tzOffsetMinutes >= 0 ? "+" : "-"
        let absMin = abs(tzOffsetMinutes)
        return String(format: "UTC%@%02d:%02d", sign, absMin / 60, absMin % 60)
    }

    public func cadenceSummary(localeCode: String) -> String {
        let base = cadence.localizedTitle(localeCode: localeCode)
        switch cadence {
        case .daily, .weekdays, .lastDayOfMonth:
            return "\(base) · \(formattedTime)"
        case .weekly, .biweekly:
            let wd = min(max(weekday ?? 1, 1), 7)
            let wdLabel = RecurringEmailL10n.string("rec.weekday.\(wd)", localeCode: localeCode)
            return "\(base) (\(wdLabel)) · \(formattedTime)"
        case .monthly:
            let dom = min(max(dayOfMonth ?? 1, 1), 31)
            return "\(base) \(dom) · \(formattedTime)"
        }
    }

    public func countdownLabel(nowTs: Int64, localeCode: String) -> String {
        guard enabled, let nextRunTs else {
            return RecurringEmailL10n.string("rec.countdown.none", localeCode: localeCode)
        }
        let delta = nextRunTs - nowTs
        if delta <= 0 {
            return RecurringEmailL10n.string("rec.countdown.due_now", localeCode: localeCode)
        }
        let totalMinutes = delta / 60
        if totalMinutes < 60 {
            return RecurringEmailL10n.format("rec.countdown.minutes", localeCode: localeCode, Int64(max(1, totalMinutes)))
        }
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours < 24 {
            return RecurringEmailL10n.format("rec.countdown.hours", localeCode: localeCode, Int64(hours), Int64(mins))
        }
        let days = hours / 24
        let remHours = hours % 24
        return RecurringEmailL10n.format("rec.countdown.days", localeCode: localeCode, Int64(days), Int64(remHours))
    }

    public func validationError(localeCode: String) -> String? {
        if accountId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return RecurringEmailL10n.string("rec.validation.account", localeCode: localeCode)
        }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty {
            return RecurringEmailL10n.string("rec.validation.title_empty", localeCode: localeCode)
        }
        if trimmedTitle.count > 120 {
            return RecurringEmailL10n.string("rec.validation.title_long", localeCode: localeCode)
        }
        if to.isEmpty {
            return RecurringEmailL10n.string("rec.validation.to_empty", localeCode: localeCode)
        }
        for addr in to + cc + bcc {
            let trimmed = addr.address.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || !trimmed.contains("@") || trimmed.contains(where: \.isWhitespace) {
                return RecurringEmailL10n.format("rec.validation.to_invalid", localeCode: localeCode, trimmed)
            }
        }
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSubject.isEmpty {
            return RecurringEmailL10n.string("rec.validation.subject_empty", localeCode: localeCode)
        }
        if trimmedSubject.count > 240 {
            return RecurringEmailL10n.string("rec.validation.subject_long", localeCode: localeCode)
        }
        if !(0...23).contains(hour) || !(0...59).contains(minute) {
            return RecurringEmailL10n.string("rec.validation.time_range", localeCode: localeCode)
        }
        if !(-720...840).contains(tzOffsetMinutes) {
            return RecurringEmailL10n.string("rec.validation.tz_range", localeCode: localeCode)
        }
        if let maxRuns, maxRuns < 1 {
            return RecurringEmailL10n.string("rec.validation.max_runs", localeCode: localeCode)
        }
        return nil
    }

    public static func parseEmailList(_ raw: String) -> [EmailAddress] {
        raw
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { token in
                if let lt = token.firstIndex(of: "<"), let gt = token.firstIndex(of: ">"), lt < gt {
                    let namePart = token[..<lt].trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"")))
                    let addrPart = token[token.index(after: lt)..<gt].trimmingCharacters(in: .whitespacesAndNewlines)
                    return EmailAddress(name: namePart.isEmpty ? nil : namePart, address: addrPart)
                }
                return EmailAddress(name: nil, address: token)
            }
    }

    public static func formatEmailList(_ list: [EmailAddress]) -> String {
        list.map(\.address).joined(separator: ", ")
    }

    public static let commonTimezoneOffsets: [Int] = [
        -720, -600, -480, -420, -360, -300, -240, 0, 60, 120, 330, 480, 540, 600, 720,
    ]
}

/// Historical delivery log entry matching `plume_core::RecurringRunEntry`.
public struct RecurringRunEntry: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let scheduleId: String
    public let scheduledForTs: Int64
    public let outboxId: String?
    public let status: RecurringRunStatus
    public let createdAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case scheduleId = "schedule_id"
        case scheduledForTs = "scheduled_for_ts"
        case outboxId = "outbox_id"
        case status
        case createdAtTs = "created_at_ts"
    }

    public init(
        id: String,
        scheduleId: String,
        scheduledForTs: Int64,
        outboxId: String?,
        status: RecurringRunStatus,
        createdAtTs: Int64
    ) {
        self.id = id
        self.scheduleId = scheduleId
        self.scheduledForTs = scheduledForTs
        self.outboxId = outboxId
        self.status = status
        self.createdAtTs = createdAtTs
    }
}

/// Result payload returned by `recurring.run_now`.
public struct RecurringRunNowResult: Codable, Hashable, Sendable {
    public let outboxItem: OutboxItem
    public let runEntry: RecurringRunEntry?
    public let warning: String?

    enum CodingKeys: String, CodingKey {
        case outboxItem = "outbox_item"
        case runEntry = "run_entry"
        case warning
    }

    public init(outboxItem: OutboxItem, runEntry: RecurringRunEntry?, warning: String? = nil) {
        self.outboxItem = outboxItem
        self.runEntry = runEntry
        self.warning = warning
    }
}
