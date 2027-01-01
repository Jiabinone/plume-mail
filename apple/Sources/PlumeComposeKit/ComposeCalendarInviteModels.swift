import Foundation
import PlumeModels

/// Supported duration chips for composed calendar invites.
public enum CalendarInviteDuration: Int, CaseIterable, Codable, Sendable, Identifiable {
    case min15 = 15
    case min30 = 30
    case min45 = 45
    case min60 = 60
    case min90 = 90

    public var id: Int { rawValue }
    public var minutes: Int { rawValue }
    public var timeInterval: TimeInterval { TimeInterval(rawValue * 60) }

    public func shortLabel(localeCode: String) -> String {
        ComposeCalendarInviteL10n.format("cal_invite.form.duration_min_fmt", localeCode: localeCode, Int64(rawValue))
    }
}

/// Supported RFC 5545 recurrence rules for outgoing invitations.
public enum CalendarInviteRecurrence: String, CaseIterable, Codable, Sendable, Identifiable {
    case none
    case daily
    case weekly
    case biweekly
    case monthly

    public var id: String { rawValue }

    /// RFC 5545 `RRULE` value without the `RRULE:` prefix, or `nil` when non-repeating.
    public var rruleValue: String? {
        switch self {
        case .none:
            return nil
        case .daily:
            return "FREQ=DAILY"
        case .weekly:
            return "FREQ=WEEKLY"
        case .biweekly:
            return "INTERVAL=2;FREQ=WEEKLY"
        case .monthly:
            return "FREQ=MONTHLY"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ComposeCalendarInviteL10n.string("cal_invite.recurrence.\(rawValue)", localeCode: localeCode)
    }
}

/// Supported RFC 5545 `VALARM` reminder trigger offsets.
public enum CalendarInviteReminder: String, CaseIterable, Codable, Sendable, Identifiable {
    case none
    case min10 = "10m"
    case min15 = "15m"
    case min30 = "30m"
    case hour1 = "1h"

    public var id: String { rawValue }

    /// RFC 5545 `TRIGGER` duration value, or `nil` when disabled.
    public var triggerValue: String? {
        switch self {
        case .none:
            return nil
        case .min10:
            return "-PT10M"
        case .min15:
            return "-PT15M"
        case .min30:
            return "-PT30M"
        case .hour1:
            return "-PT1H"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        let key = switch self {
        case .none: "cal_invite.reminder.none"
        case .min10: "cal_invite.reminder.min10"
        case .min15: "cal_invite.reminder.min15"
        case .min30: "cal_invite.reminder.min30"
        case .hour1: "cal_invite.reminder.hour1"
        }
        return ComposeCalendarInviteL10n.string(key, localeCode: localeCode)
    }
}

/// An invited attendee extracted from Compose recipients or added manually.
public struct CalendarInviteAttendee: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let email: String
    public let name: String?

    public var id: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public init(email: String, name: String? = nil) {
        self.email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = (trimmedName?.isEmpty == false) ? trimmedName : nil
    }

    public var displayLabel: String {
        if let name, !name.isEmpty {
            return "\(name) <\(email)>"
        }
        return email
    }
}

/// Common IANA timezone options offered in the Calendar Invite Studio picker.
public enum CalendarInviteTimezoneOption: String, CaseIterable, Sendable, Identifiable {
    case utc = "UTC"
    case americaLosAngeles = "America/Los_Angeles"
    case americaNewYork = "America/New_York"
    case europeLondon = "Europe/London"
    case europeBerlin = "Europe/Berlin"
    case asiaSingapore = "Asia/Singapore"
    case asiaShanghai = "Asia/Shanghai"
    case asiaTokyo = "Asia/Tokyo"

    public var id: String { rawValue }

    /// Resolves a stored timezone identifier, falling back to `TimeZone.current`.
    public static func resolveTimeZone(identifier: String) -> TimeZone {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.uppercased() == "UTC" {
            return TimeZone(secondsFromGMT: 0) ?? .gmt
        }
        if !trimmed.isEmpty, let tz = TimeZone(identifier: trimmed) {
            return tz
        }
        return .current
    }

    /// Returns ordered selectable timezone identifiers ensuring `current` and `selected` are always present.
    public static func availableTimeZoneIds(
        currentId: String = TimeZone.current.identifier,
        selectedId: String
    ) -> [String] {
        var seen: Set<String> = []
        var ids: [String] = []
        for candidate in [currentId, selectedId] + allCases.map(\.rawValue) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            ids.append(trimmed)
        }
        return ids
    }

    public static func displayLabel(for timeZoneId: String, localeCode: String, at date: Date = Date()) -> String {
        if timeZoneId.uppercased() == "UTC" {
            return ComposeCalendarInviteL10n.string("cal_invite.form.tz_utc", localeCode: localeCode)
        }
        let tz = resolveTimeZone(identifier: timeZoneId)
        let abbr = tz.abbreviation(for: date) ?? timeZoneId
        if timeZoneId == TimeZone.current.identifier {
            return ComposeCalendarInviteL10n.format("cal_invite.form.tz_local_fmt", localeCode: localeCode, "\(timeZoneId) · \(abbr)")
        }
        return "\(timeZoneId) (\(abbr))"
    }
}

/// Editable draft model for composing an outgoing RFC 5545 calendar invite.
public struct CalendarInviteDraft: Codable, Sendable, Equatable {
    public var summary: String
    public var isAllDay: Bool
    public var startDate: Date
    public var duration: CalendarInviteDuration
    public var timeZoneId: String
    public var recurrence: CalendarInviteRecurrence
    public var reminder: CalendarInviteReminder
    public var location: String
    public var meetingUrl: String
    public var notes: String
    public var organizerName: String?
    public var organizerEmail: String?
    public var attendees: [CalendarInviteAttendee]

    public init(
        summary: String = "",
        isAllDay: Bool = false,
        startDate: Date = CalendarInviteDraft.defaultStartDate(),
        duration: CalendarInviteDuration = .min30,
        timeZoneId: String = TimeZone.current.identifier,
        recurrence: CalendarInviteRecurrence = .none,
        reminder: CalendarInviteReminder = .min15,
        location: String = "",
        meetingUrl: String = "",
        notes: String = "",
        organizerName: String? = nil,
        organizerEmail: String? = nil,
        attendees: [CalendarInviteAttendee] = []
    ) {
        self.summary = summary
        self.isAllDay = isAllDay
        self.startDate = startDate
        self.duration = duration
        self.timeZoneId = timeZoneId
        self.recurrence = recurrence
        self.reminder = reminder
        self.location = location
        self.meetingUrl = meetingUrl
        self.notes = notes
        self.organizerName = organizerName
        self.organizerEmail = organizerEmail
        self.attendees = attendees
    }

    public var endDate: Date {
        if isAllDay {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = resolvedTimeZone
            let startDay = cal.startOfDay(for: startDate)
            return cal.date(byAdding: .day, value: 1, to: startDay) ?? startDate.addingTimeInterval(86_400)
        }
        return startDate.addingTimeInterval(duration.timeInterval)
    }

    public var resolvedTimeZone: TimeZone {
        CalendarInviteTimezoneOption.resolveTimeZone(identifier: timeZoneId)
    }

    /// Next top-of-hour or half-hour slot at least 15 minutes from `referenceDate`.
    public static func defaultStartDate(from referenceDate: Date = Date()) -> Date {
        let stepSeconds: TimeInterval = 1800
        let minimum = referenceDate.timeIntervalSince1970 + 900
        let rounded = ceil(minimum / stepSeconds) * stepSeconds
        return Date(timeIntervalSince1970: rounded)
    }
}

/// Persisted user defaults for Calendar Invite Studio.
public struct CalendarInvitePreferences: Codable, Sendable, Equatable {
    public var defaultDuration: CalendarInviteDuration
    public var defaultReminder: CalendarInviteReminder
    public var defaultTimeZoneId: String

    public init(
        defaultDuration: CalendarInviteDuration = .min30,
        defaultReminder: CalendarInviteReminder = .min15,
        defaultTimeZoneId: String = TimeZone.current.identifier
    ) {
        self.defaultDuration = defaultDuration
        self.defaultReminder = defaultReminder
        self.defaultTimeZoneId = defaultTimeZoneId
    }
}

/// Validation errors returned when generating or validating a calendar invite draft.
public enum CalendarInviteValidationError: Error, Equatable, Sendable {
    case emptySummary
    case invalidMeetingUrl(String)
}
