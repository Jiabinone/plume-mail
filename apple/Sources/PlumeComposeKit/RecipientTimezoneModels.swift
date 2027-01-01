import Foundation
import PlumeModels

/// How a recipient's timezone was determined.
public enum RecipientTimezoneConfidence: String, Codable, Sendable, Equatable, Hashable {
    /// Explicitly configured by the user for this email address or domain.
    case confirmed
    /// Conservatively inferred from a country/region ccTLD.
    case estimated
}

/// Courtesy window classification for a recipient's local time.
public enum RecipientCourtesyStatus: String, Codable, Sendable, Equatable, Hashable {
    /// Weekday 09:00..<18:00 local time.
    case workingHours
    /// Weekday 18:00..<21:00 local time.
    case earlyEvening
    /// Weekday 21:00..<24:00 or 00:00..<09:00 local time.
    case quietHours
    /// Saturday or Sunday in the recipient's local calendar.
    case weekend

    /// True when sending immediately risks disturbing the recipient outside waking/workday hours.
    public var needsCourtesyHint: Bool {
        self == .quietHours || self == .weekend
    }
}

/// Calendar day difference between the recipient's local date and the sender's local date.
public enum RecipientDayOffset: String, Codable, Sendable, Equatable, Hashable {
    case yesterday
    case today
    case tomorrow
}

/// User-configured timezone override scoped either to a specific email or an entire `@domain`.
public struct RecipientTimezoneOverride: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { scopeKey }
    public var scopeKey: String
    public var isDomainScope: Bool
    public var timeZoneId: String
    public var updatedAt: Date

    public init(
        scopeKey: String,
        isDomainScope: Bool,
        timeZoneId: String,
        updatedAt: Date = Date()
    ) {
        self.scopeKey = Self.normalizeScopeKey(scopeKey, isDomainScope: isDomainScope)
        self.isDomainScope = isDomainScope
        self.timeZoneId = timeZoneId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.updatedAt = updatedAt
    }

    public static func normalizeScopeKey(_ raw: String, isDomainScope: Bool) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if isDomainScope, trimmed.hasPrefix("@") {
            trimmed.removeFirst()
        }
        return trimmed
    }
}

/// Normalized recipient parsed from RFC 5322 `To` / `Cc` / `Bcc` headers.
public struct ParsedRecipientAddress: Sendable, Equatable, Hashable {
    public var email: String
    public var displayName: String?
    public var domain: String

    public init(email: String, displayName: String?, domain: String) {
        self.email = email
        self.displayName = displayName
        self.domain = domain
    }
}

/// Resolution result for a single recipient's timezone before clock/courtesy evaluation.
public struct ResolvedRecipientTimezone: Sendable, Equatable, Hashable {
    public var timeZone: TimeZone
    public var confidence: RecipientTimezoneConfidence
    public var matchedOverrideKey: String?

    public init(
        timeZone: TimeZone,
        confidence: RecipientTimezoneConfidence,
        matchedOverrideKey: String? = nil
    ) {
        self.timeZone = timeZone
        self.confidence = confidence
        self.matchedOverrideKey = matchedOverrideKey
    }
}

/// Evaluated local clock and courtesy status for a single recipient.
public struct RecipientTimezoneEntry: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { email }
    public var email: String
    public var displayName: String?
    public var domain: String
    public var timeZone: TimeZone
    public var confidence: RecipientTimezoneConfidence
    public var localTimeFormatted: String
    public var offsetMinutesFromLocal: Int
    public var courtesyStatus: RecipientCourtesyStatus
    public var dayOffset: RecipientDayOffset
    public var localWeekdayIndex: Int
    public var needsHint: Bool
    public var matchedOverrideKey: String?

    public var timeZoneId: String { timeZone.identifier }

    public var relativeOffsetHours: Double {
        Double(offsetMinutesFromLocal) / 60.0
    }

    public var displayLabel: String {
        if let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        if let atIdx = email.firstIndex(of: "@") {
            return String(email[..<atIdx])
        }
        return email
    }

    public init(
        email: String,
        displayName: String?,
        domain: String,
        timeZone: TimeZone,
        confidence: RecipientTimezoneConfidence,
        localTimeFormatted: String,
        offsetMinutesFromLocal: Int,
        courtesyStatus: RecipientCourtesyStatus,
        dayOffset: RecipientDayOffset,
        localWeekdayIndex: Int,
        needsHint: Bool,
        matchedOverrideKey: String? = nil
    ) {
        self.email = email
        self.displayName = displayName
        self.domain = domain
        self.timeZone = timeZone
        self.confidence = confidence
        self.localTimeFormatted = localTimeFormatted
        self.offsetMinutesFromLocal = offsetMinutesFromLocal
        self.courtesyStatus = courtesyStatus
        self.dayOffset = dayOffset
        self.localWeekdayIndex = localWeekdayIndex
        self.needsHint = needsHint
        self.matchedOverrideKey = matchedOverrideKey
    }
}

/// Compact header capsule group aggregating recipients sharing a domain and resolved timezone.
public struct RecipientTimezoneStripGroup: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { "\(domain)|\(timeZone.identifier)" }
    public var domain: String
    public var timeZone: TimeZone
    public var confidence: RecipientTimezoneConfidence
    public var localTimeFormatted: String
    public var offsetMinutesFromLocal: Int
    public var courtesyStatus: RecipientCourtesyStatus
    public var dayOffset: RecipientDayOffset
    public var entries: [RecipientTimezoneEntry]

    public var count: Int { entries.count }

    public init(
        domain: String,
        timeZone: TimeZone,
        confidence: RecipientTimezoneConfidence,
        localTimeFormatted: String,
        offsetMinutesFromLocal: Int,
        courtesyStatus: RecipientCourtesyStatus,
        dayOffset: RecipientDayOffset,
        entries: [RecipientTimezoneEntry]
    ) {
        self.domain = domain
        self.timeZone = timeZone
        self.confidence = confidence
        self.localTimeFormatted = localTimeFormatted
        self.offsetMinutesFromLocal = offsetMinutesFromLocal
        self.courtesyStatus = courtesyStatus
        self.dayOffset = dayOffset
        self.entries = entries
    }
}

/// Recommended future timestamp for polite delivery during recipients' workday hours.
public struct PoliteSendSuggestion: Sendable, Equatable, Hashable {
    public var targetDate: Date
    public var reasonKey: String
    public var impactedCount: Int
    public var coveredRecipientNames: [String]
    public var allRecipientsInWorkingHours: Bool

    public init(
        targetDate: Date,
        reasonKey: String,
        impactedCount: Int,
        coveredRecipientNames: [String],
        allRecipientsInWorkingHours: Bool
    ) {
        self.targetDate = targetDate
        self.reasonKey = reasonKey
        self.impactedCount = impactedCount
        self.coveredRecipientNames = coveredRecipientNames
        self.allRecipientsInWorkingHours = allRecipientsInWorkingHours
    }
}

/// Full output from ``RecipientTimezoneEngine/evaluate(to:cc:bcc:overrides:now:localTimeZone:)``.
public struct RecipientTimezoneEvaluation: Sendable, Equatable {
    public var entries: [RecipientTimezoneEntry]
    public var groups: [RecipientTimezoneStripGroup]
    public var suggestion: PoliteSendSuggestion?

    public init(
        entries: [RecipientTimezoneEntry],
        groups: [RecipientTimezoneStripGroup],
        suggestion: PoliteSendSuggestion?
    ) {
        self.entries = entries
        self.groups = groups
        self.suggestion = suggestion
    }
}

/// Curated high-frequency business IANA timezone presets for manual override selection.
public struct RecipientTimezonePreset: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { timeZoneId }
    public var timeZoneId: String
    public var l10nKey: String

    public init(timeZoneId: String, l10nKey: String) {
        self.timeZoneId = timeZoneId
        self.l10nKey = l10nKey
    }

    public static let curated: [RecipientTimezonePreset] = [
        RecipientTimezonePreset(timeZoneId: "UTC", l10nKey: "tz.preset.utc"),
        RecipientTimezonePreset(timeZoneId: "Europe/London", l10nKey: "tz.preset.london"),
        RecipientTimezonePreset(timeZoneId: "Europe/Paris", l10nKey: "tz.preset.paris"),
        RecipientTimezonePreset(timeZoneId: "Europe/Berlin", l10nKey: "tz.preset.berlin"),
        RecipientTimezonePreset(timeZoneId: "Europe/Zurich", l10nKey: "tz.preset.zurich"),
        RecipientTimezonePreset(timeZoneId: "Europe/Amsterdam", l10nKey: "tz.preset.amsterdam"),
        RecipientTimezonePreset(timeZoneId: "Asia/Dubai", l10nKey: "tz.preset.dubai"),
        RecipientTimezonePreset(timeZoneId: "Asia/Singapore", l10nKey: "tz.preset.singapore"),
        RecipientTimezonePreset(timeZoneId: "Asia/Shanghai", l10nKey: "tz.preset.shanghai"),
        RecipientTimezonePreset(timeZoneId: "Asia/Hong_Kong", l10nKey: "tz.preset.hong_kong"),
        RecipientTimezonePreset(timeZoneId: "Asia/Taipei", l10nKey: "tz.preset.taipei"),
        RecipientTimezonePreset(timeZoneId: "Asia/Seoul", l10nKey: "tz.preset.seoul"),
        RecipientTimezonePreset(timeZoneId: "Asia/Tokyo", l10nKey: "tz.preset.tokyo"),
        RecipientTimezonePreset(timeZoneId: "Australia/Sydney", l10nKey: "tz.preset.sydney"),
        RecipientTimezonePreset(timeZoneId: "America/New_York", l10nKey: "tz.preset.new_york"),
        RecipientTimezonePreset(timeZoneId: "America/Toronto", l10nKey: "tz.preset.toronto"),
        RecipientTimezonePreset(timeZoneId: "America/Chicago", l10nKey: "tz.preset.chicago"),
        RecipientTimezonePreset(timeZoneId: "America/Denver", l10nKey: "tz.preset.denver"),
        RecipientTimezonePreset(timeZoneId: "America/Los_Angeles", l10nKey: "tz.preset.los_angeles"),
    ]

    public static func preset(for timeZoneId: String) -> RecipientTimezonePreset? {
        curated.first { $0.timeZoneId == timeZoneId }
    }
}
