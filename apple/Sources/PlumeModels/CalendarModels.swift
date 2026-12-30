import Foundation

/// Participant response status (`PARTSTAT`) for a calendar invite attendee.
public enum CalendarRsvpStatus: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case needsAction = "needs_action"
    case accepted = "accepted"
    case tentative = "tentative"
    case declined = "declined"
    case delegated = "delegated"
    case unknown = "unknown"

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = CalendarRsvpStatus(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .unknown
    }

    /// Canonical RFC 5545 `PARTSTAT` value.
    public var icsPartStat: String {
        switch self {
        case .needsAction, .unknown: "NEEDS-ACTION"
        case .accepted: "ACCEPTED"
        case .tentative: "TENTATIVE"
        case .declined: "DECLINED"
        case .delegated: "DELEGATED"
        }
    }
}

/// An invited participant in a calendar event.
public struct CalendarAttendee: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let name: String?
    public let email: String
    public let status: CalendarRsvpStatus
    public let role: String?

    public var id: String {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !normalizedEmail.isEmpty {
            return normalizedEmail
        }
        if let normalizedName = name?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !normalizedName.isEmpty
        {
            return normalizedName
        }
        return "attendee"
    }

    public init(
        name: String? = nil,
        email: String,
        status: CalendarRsvpStatus = .needsAction,
        role: String? = nil
    ) {
        self.name = name
        self.email = email
        self.status = status
        self.role = role
    }

    enum CodingKeys: String, CodingKey {
        case name
        case email
        case status
        case role
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decodeIfPresent(String.self, forKey: .name)
        self.email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        self.status = try c.decodeIfPresent(CalendarRsvpStatus.self, forKey: .status) ?? .needsAction
        self.role = try c.decodeIfPresent(String.self, forKey: .role)
    }
}

/// Structured representation of a parsed RFC 5545 `VEVENT` invitation.
public struct CalendarInvite: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let uid: String
    public let summary: String
    public let description: String?
    public let location: String?
    public let conferenceUrl: String?
    public let organizerName: String?
    public let organizerEmail: String?
    public let attendees: [CalendarAttendee]
    public let startRaw: String
    public let endRaw: String?
    public let startTs: Int64?
    public let endTs: Int64?
    public let timezone: String?
    public let isAllDay: Bool
    public let method: String?
    public let status: String?
    public let rrule: String?
    public let sequence: UInt32?
    public let rawIcs: String

    public var id: String {
        let trimmedUid = uid.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUid.isEmpty {
            return "\(trimmedUid)|\(startRaw)"
        }
        return "\(summary)|\(startRaw)"
    }

    public init(
        uid: String = "",
        summary: String = "",
        description: String? = nil,
        location: String? = nil,
        conferenceUrl: String? = nil,
        organizerName: String? = nil,
        organizerEmail: String? = nil,
        attendees: [CalendarAttendee] = [],
        startRaw: String = "",
        endRaw: String? = nil,
        startTs: Int64? = nil,
        endTs: Int64? = nil,
        timezone: String? = nil,
        isAllDay: Bool = false,
        method: String? = nil,
        status: String? = nil,
        rrule: String? = nil,
        sequence: UInt32? = nil,
        rawIcs: String = ""
    ) {
        self.uid = uid
        self.summary = summary
        self.description = description
        self.location = location
        self.conferenceUrl = conferenceUrl
        self.organizerName = organizerName
        self.organizerEmail = organizerEmail
        self.attendees = attendees
        self.startRaw = startRaw
        self.endRaw = endRaw
        self.startTs = startTs
        self.endTs = endTs
        self.timezone = timezone
        self.isAllDay = isAllDay
        self.method = method
        self.status = status
        self.rrule = rrule
        self.sequence = sequence
        self.rawIcs = rawIcs
    }

    enum CodingKeys: String, CodingKey {
        case uid
        case summary
        case description
        case location
        case conferenceUrl = "conference_url"
        case organizerName = "organizer_name"
        case organizerEmail = "organizer_email"
        case attendees
        case startRaw = "start_raw"
        case endRaw = "end_raw"
        case startTs = "start_ts"
        case endTs = "end_ts"
        case timezone
        case isAllDay = "is_all_day"
        case method
        case status
        case rrule
        case sequence
        case rawIcs = "raw_ics"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.uid = try c.decodeIfPresent(String.self, forKey: .uid) ?? ""
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.description = try c.decodeIfPresent(String.self, forKey: .description)
        self.location = try c.decodeIfPresent(String.self, forKey: .location)
        self.conferenceUrl = try c.decodeIfPresent(String.self, forKey: .conferenceUrl)
        self.organizerName = try c.decodeIfPresent(String.self, forKey: .organizerName)
        self.organizerEmail = try c.decodeIfPresent(String.self, forKey: .organizerEmail)
        self.attendees = try c.decodeIfPresent([CalendarAttendee].self, forKey: .attendees) ?? []
        self.startRaw = try c.decodeIfPresent(String.self, forKey: .startRaw) ?? ""
        self.endRaw = try c.decodeIfPresent(String.self, forKey: .endRaw)
        self.startTs = try c.decodeIfPresent(Int64.self, forKey: .startTs)
        self.endTs = try c.decodeIfPresent(Int64.self, forKey: .endTs)
        self.timezone = try c.decodeIfPresent(String.self, forKey: .timezone)
        self.isAllDay = try c.decodeIfPresent(Bool.self, forKey: .isAllDay) ?? false
        self.method = try c.decodeIfPresent(String.self, forKey: .method)
        self.status = try c.decodeIfPresent(String.self, forKey: .status)
        self.rrule = try c.decodeIfPresent(String.self, forKey: .rrule)
        self.sequence = try c.decodeIfPresent(UInt32.self, forKey: .sequence)
        self.rawIcs = try c.decodeIfPresent(String.self, forKey: .rawIcs) ?? ""
    }
}

/// Pure helper utilities for sanitizing, formatting, and replying to calendar invitations.
public enum CalendarInviteHelper {
    private static let maxFilenameStemLength = 80

    /// Produces a safe `.ics` filename from an event summary, stripping path separators,
    /// control characters, quotes, and traversal tokens (`.` / `..`).
    public static func safeFilename(summary: String) -> String {
        let forbidden: Set<Character> = ["/", "\\", ":", "\"", "'", "*", "?", "<", ">", "|"]
        var cleanedScalars = String.UnicodeScalarView()
        for scalar in summary.unicodeScalars {
            if CharacterSet.controlCharacters.contains(scalar) || scalar.value == 0 {
                cleanedScalars.append(" ")
            } else if forbidden.contains(Character(scalar)) {
                cleanedScalars.append(" ")
            } else {
                cleanedScalars.append(scalar)
            }
        }

        let collapsed = String(cleanedScalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))

        var stem = collapsed
        if stem.lowercased().hasSuffix(".ics") {
            stem = String(stem.dropLast(4)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        }

        if stem.count > maxFilenameStemLength {
            stem = String(stem.prefix(maxFilenameStemLength))
                .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        }

        if stem.isEmpty || stem == "." || stem == ".." {
            stem = "event"
        }

        return "\(stem).ics"
    }

    /// Returns a validated `http` or `https` conference URL with a non-empty host and no userinfo, or `nil`.
    public static func safeConferenceURL(from invite: CalendarInvite) -> URL? {
        guard let raw = invite.conferenceUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty,
              url.user == nil,
              url.password == nil
        else {
            return nil
        }
        return url
    }

    /// Validates and extracts a single safe email address, stripping an optional `mailto:` prefix
    /// and rejecting multiple-recipient smuggling, query parameters, angle brackets, whitespace,
    /// and control characters.
    public static func singleSafeEmail(_ raw: String?) -> String? {
        guard let raw else { return nil }
        for scalar in raw.unicodeScalars {
            if scalar.value == 0 || CharacterSet.controlCharacters.contains(scalar) {
                return nil
            }
        }
        var candidate = raw.trimmingCharacters(in: .whitespaces)
        if candidate.lowercased().hasPrefix("mailto:") {
            candidate = String(candidate.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        }
        guard !candidate.isEmpty else { return nil }

        let forbidden: Set<UnicodeScalar> = [",", ";", "?", "<", ">"]
        for scalar in candidate.unicodeScalars {
            if forbidden.contains(scalar) || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                return nil
            }
        }

        let parts = candidate.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              !parts[1].isEmpty
        else {
            return nil
        }
        return candidate
    }

    /// Returns localized `(month, day)` strings for rendering a visual calendar date tile.
    public static func dateTileParts(
        for invite: CalendarInvite,
        locale: Locale,
        calendar: Calendar = .current
    ) -> (month: String, day: String) {
        guard let startDate = resolveStartDate(for: invite) else {
            return ("--", "--")
        }

        let tz = effectiveTimeZone(for: invite, override: nil, fallback: calendar.timeZone)
        let month = PlumeDateFormatterPool.shared.string(
            from: startDate,
            localizedTemplate: "MMM",
            locale: locale,
            timeZone: tz,
            calendar: calendar
        )
        let day = PlumeDateFormatterPool.shared.string(
            from: startDate,
            dateFormat: "d",
            locale: locale,
            timeZone: tz,
            calendar: calendar
        )

        return (month, day)
    }

    /// Formats the invite's start/end time range for display, handling both all-day and timed events.
    public static func formattedTimeRange(
        for invite: CalendarInvite,
        locale: Locale,
        timeZone: TimeZone? = nil
    ) -> String {
        guard let startDate = resolveStartDate(for: invite) else {
            if let endRaw = invite.endRaw, !endRaw.isEmpty, !invite.startRaw.isEmpty {
                return "\(invite.startRaw) – \(endRaw)"
            }
            return invite.startRaw
        }

        let tz = effectiveTimeZone(for: invite, override: timeZone, fallback: .current)
        let endDate = resolveEndDate(for: invite)
        let isZh = locale.identifier.lowercased().hasPrefix("zh")

        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        cal.timeZone = tz

        if invite.isAllDay {
            let allDayLabel = isZh ? "全天" : "All day"
            let startText = PlumeDateFormatterPool.shared.string(
                from: startDate,
                dateStyle: .medium,
                timeStyle: .none,
                locale: locale,
                timeZone: tz
            )

            if let endDate, endDate.timeIntervalSince(startDate) > 86_400 {
                // RFC 5545 all-day DTEND is exclusive; display inclusive end day.
                let inclusiveEnd = endDate.addingTimeInterval(-86_400)
                if !cal.isDate(startDate, inSameDayAs: inclusiveEnd) {
                    let endText = PlumeDateFormatterPool.shared.string(
                        from: inclusiveEnd,
                        dateStyle: .medium,
                        timeStyle: .none,
                        locale: locale,
                        timeZone: tz
                    )
                    return "\(startText) – \(endText) (\(allDayLabel))"
                }
            }
            return "\(startText) (\(allDayLabel))"
        }

        let startDateText = PlumeDateFormatterPool.shared.string(
            from: startDate,
            dateStyle: .medium,
            timeStyle: .none,
            locale: locale,
            timeZone: tz
        )
        let startTimeText = PlumeDateFormatterPool.shared.string(
            from: startDate,
            dateStyle: .none,
            timeStyle: .short,
            locale: locale,
            timeZone: tz
        )

        let tzLabel = tz.abbreviation(for: startDate) ?? invite.timezone

        let rangeText: String
        if let endDate, endDate > startDate {
            let endTimeText = PlumeDateFormatterPool.shared.string(
                from: endDate,
                dateStyle: .none,
                timeStyle: .short,
                locale: locale,
                timeZone: tz
            )
            if cal.isDate(startDate, inSameDayAs: endDate) {
                rangeText = "\(startDateText), \(startTimeText) – \(endTimeText)"
            } else {
                let endDateText = PlumeDateFormatterPool.shared.string(
                    from: endDate,
                    dateStyle: .medium,
                    timeStyle: .none,
                    locale: locale,
                    timeZone: tz
                )
                rangeText = "\(startDateText) \(startTimeText) – \(endDateText) \(endTimeText)"
            }
        } else {
            rangeText = "\(startDateText), \(startTimeText)"
        }

        if let tzLabel, !tzLabel.isEmpty {
            return "\(rangeText) \(tzLabel)"
        }
        return rangeText
    }

    /// Maps an RFC 5545 `RRULE` string to a localization key (`daily`, `weekly`, `monthly`, `yearly`).
    public static func recurrenceSummaryKey(for rrule: String?) -> String? {
        guard let rrule else { return nil }
        for token in rrule.split(separator: ";") {
            let parts = token.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard key == "FREQ" else { continue }
            let val = parts[1].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            switch val {
            case "DAILY": return "daily"
            case "WEEKLY": return "weekly"
            case "MONTHLY": return "monthly"
            case "YEARLY": return "yearly"
            default: return nil
            }
        }
        return nil
    }

    /// Builds a sanitized RSVP reply email subject line (CR/LF stripped).
    public static func rsvpReplySubject(
        for invite: CalendarInvite,
        status: CalendarRsvpStatus,
        localeCode: String
    ) -> String {
        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
        let prefix: String
        switch status {
        case .accepted:
            prefix = isZh ? "已接受" : "Accepted"
        case .tentative:
            prefix = isZh ? "暂定" : "Tentative"
        case .declined:
            prefix = isZh ? "已谢绝" : "Declined"
        case .delegated:
            prefix = isZh ? "已委托" : "Delegated"
        case .needsAction, .unknown:
            prefix = isZh ? "回复" : "Re"
        }

        let cleanSummary = sanitizeSingleLine(invite.summary)
        if cleanSummary.isEmpty {
            return prefix
        }
        return "\(prefix): \(cleanSummary)"
    }

    /// Builds a localized plain-text RSVP reply email body.
    public static func rsvpReplyBody(
        for invite: CalendarInvite,
        status: CalendarRsvpStatus,
        senderName: String?,
        localeCode: String
    ) -> String {
        let isZh = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US")
        let cleanSummary = sanitizeSingleLine(invite.summary)
        let title = cleanSummary.isEmpty ? (isZh ? "本次会议" : "this meeting") : cleanSummary
        let timeRange = formattedTimeRange(for: invite, locale: locale)

        let verb: String
        if isZh {
            switch status {
            case .accepted: verb = "已接受"
            case .tentative: verb = "暂定参加"
            case .declined: verb = "无法参加（已谢绝）"
            case .delegated: verb = "已委托他人参加"
            case .needsAction, .unknown: verb = "回复"
            }
        } else {
            switch status {
            case .accepted: verb = "accepted"
            case .tentative: verb = "tentatively accepted"
            case .declined: verb = "declined"
            case .delegated: verb = "delegated"
            case .needsAction, .unknown: verb = "responded to"
            }
        }

        var lines: [String] = []
        if isZh {
            lines.append("我\(verb)「\(title)」的日程邀请。")
            if !timeRange.isEmpty {
                lines.append("时间：\(timeRange)")
            }
            if let name = senderName.map(sanitizeSingleLine), !name.isEmpty {
                lines.append("")
                lines.append(name)
            }
        } else {
            lines.append("I have \(verb) the invitation for \"\(title)\".")
            if !timeRange.isEmpty {
                lines.append("When: \(timeRange)")
            }
            if let name = senderName.map(sanitizeSingleLine), !name.isEmpty {
                lines.append("")
                lines.append("Best,\n\(name)")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Generates a CRLF-escaped RFC 5545 `METHOD:REPLY` calendar payload on the client side.
    public static func buildClientRsvpICS(
        invite: CalendarInvite,
        attendeeEmail: String,
        attendeeName: String?,
        status: CalendarRsvpStatus
    ) -> String {
        let uid = sanitizeSingleLine(invite.uid)
        let safeUid = uid.isEmpty ? "plume-rsvp-event" : uid
        let safeEmail = stripMailto(sanitizeSingleLine(attendeeEmail))
        let safeSummary = escapeIcsText(invite.summary)
        let dtstamp = utcTimestampNow()

        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Plume Mail//Calendar RSVP//EN",
            "METHOD:REPLY",
            "BEGIN:VEVENT",
            "UID:\(safeUid)",
            "DTSTAMP:\(dtstamp)",
        ]

        let startVal = sanitizeSingleLine(invite.startRaw)
        if !startVal.isEmpty {
            lines.append(formatDateTimeProperty("DTSTART", value: startVal, isAllDay: invite.isAllDay, timezone: invite.timezone))
        }

        if let endRaw = invite.endRaw {
            let endVal = sanitizeSingleLine(endRaw)
            if !endVal.isEmpty {
                lines.append(formatDateTimeProperty("DTEND", value: endVal, isAllDay: invite.isAllDay, timezone: invite.timezone))
            }
        }

        if !safeSummary.isEmpty {
            lines.append("SUMMARY:\(safeSummary)")
        }

        if let orgEmailRaw = invite.organizerEmail {
            let orgEmail = stripMailto(sanitizeSingleLine(orgEmailRaw))
            if !orgEmail.isEmpty {
                if let orgName = invite.organizerName.map(sanitizeParamValue), !orgName.isEmpty {
                    lines.append("ORGANIZER;CN=\"\(orgName)\":mailto:\(orgEmail)")
                } else {
                    lines.append("ORGANIZER:mailto:\(orgEmail)")
                }
            }
        }

        if !safeEmail.isEmpty {
            let partStat = status.icsPartStat
            if let name = attendeeName.map(sanitizeParamValue), !name.isEmpty {
                lines.append("ATTENDEE;CN=\"\(name)\";PARTSTAT=\(partStat):mailto:\(safeEmail)")
            } else {
                lines.append("ATTENDEE;PARTSTAT=\(partStat):mailto:\(safeEmail)")
            }
        }

        if let seq = invite.sequence {
            lines.append("SEQUENCE:\(seq)")
        }

        lines.append("END:VEVENT")
        lines.append("END:VCALENDAR")

        return lines.joined(separator: "\r\n") + "\r\n"
    }

    // MARK: - Private Helpers

    private static let windowsTimeZoneMap: [String: String] = [
        "utc": "UTC",
        "gmt": "UTC",
        "coordinated universal time": "UTC",
        "gmt standard time": "Europe/London",
        "pacific standard time": "America/Los_Angeles",
        "mountain standard time": "America/Denver",
        "central standard time": "America/Chicago",
        "eastern standard time": "America/New_York",
        "atlantic standard time": "America/Halifax",
        "alaskan standard time": "America/Anchorage",
        "hawaiian standard time": "Pacific/Honolulu",
        "w. europe standard time": "Europe/Berlin",
        "romance standard time": "Europe/Paris",
        "central european standard time": "Europe/Warsaw",
        "central europe standard time": "Europe/Budapest",
        "e. europe standard time": "Europe/Bucharest",
        "russian standard time": "Europe/Moscow",
        "china standard time": "Asia/Shanghai",
        "taipei standard time": "Asia/Taipei",
        "tokyo standard time": "Asia/Tokyo",
        "korea standard time": "Asia/Seoul",
        "singapore standard time": "Asia/Singapore",
        "india standard time": "Asia/Kolkata",
        "se asia standard time": "Asia/Bangkok",
        "aus eastern standard time": "Australia/Sydney",
        "new zealand standard time": "Pacific/Auckland",
        "arabian standard time": "Asia/Dubai",
        "israel standard time": "Asia/Jerusalem",
        "e. south america standard time": "America/Sao_Paulo",
    ]

    private static func resolveTimeZone(identifier: String?) -> TimeZone? {
        guard let raw = identifier?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\""))),
              !raw.isEmpty
        else {
            return nil
        }
        if let tz = TimeZone(identifier: raw) {
            return tz
        }
        if let iana = windowsTimeZoneMap[raw.lowercased()], let tz = TimeZone(identifier: iana) {
            return tz
        }
        return nil
    }

    private static func parseIcsDate(_ raw: String, isAllDay: Bool, timezone: String?) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let posixLocale = Locale(identifier: "en_US_POSIX")
        let gregorian = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0) ?? .gmt

        if trimmed.count == 8 && trimmed.allSatisfy(\.isNumber) {
            let tz = isAllDay ? utc : (resolveTimeZone(identifier: timezone) ?? .current)
            return PlumeDateFormatterPool.shared.date(
                from: trimmed,
                dateFormat: "yyyyMMdd",
                locale: posixLocale,
                timeZone: tz,
                calendar: gregorian
            )
        }

        if trimmed.count == 16 && (trimmed.hasSuffix("Z") || trimmed.hasSuffix("z")) {
            return PlumeDateFormatterPool.shared.date(
                from: String(trimmed.dropLast()),
                dateFormat: "yyyyMMdd'T'HHmmss",
                locale: posixLocale,
                timeZone: utc,
                calendar: gregorian
            )
        }

        if trimmed.count == 15 && trimmed.contains("T") {
            let tz = resolveTimeZone(identifier: timezone) ?? .current
            return PlumeDateFormatterPool.shared.date(
                from: trimmed,
                dateFormat: "yyyyMMdd'T'HHmmss",
                locale: posixLocale,
                timeZone: tz,
                calendar: gregorian
            )
        }

        return nil
    }

    private static func resolveStartDate(for invite: CalendarInvite) -> Date? {
        if let ts = invite.startTs {
            return Date(timeIntervalSince1970: TimeInterval(ts))
        }
        return parseIcsDate(invite.startRaw, isAllDay: invite.isAllDay, timezone: invite.timezone)
    }

    private static func resolveEndDate(for invite: CalendarInvite) -> Date? {
        if let ts = invite.endTs {
            return Date(timeIntervalSince1970: TimeInterval(ts))
        }
        guard let endRaw = invite.endRaw else { return nil }
        return parseIcsDate(endRaw, isAllDay: invite.isAllDay, timezone: invite.timezone)
    }

    private static func effectiveTimeZone(
        for invite: CalendarInvite,
        override: TimeZone?,
        fallback: TimeZone
    ) -> TimeZone {
        if invite.isAllDay {
            return TimeZone(secondsFromGMT: 0) ?? fallback
        }
        if let override {
            return override
        }
        if let parsed = resolveTimeZone(identifier: invite.timezone) {
            return parsed
        }
        return fallback
    }

    private static func sanitizeSingleLine(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if scalar == "\r" || scalar == "\n" || scalar.value == 0 || CharacterSet.controlCharacters.contains(scalar) {
                continue
            }
            scalars.append(scalar)
        }
        return String(scalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sanitizeParamValue(_ raw: String) -> String {
        sanitizeSingleLine(raw).replacingOccurrences(of: "\"", with: "'")
    }

    private static func escapeIcsText(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        for ch in raw {
            switch ch {
            case "\r", "\0":
                continue
            case "\n":
                out.append("\\n")
            case "\\":
                out.append("\\\\")
            case ";":
                out.append("\\;")
            case ",":
                out.append("\\,")
            default:
                if let firstScalar = ch.unicodeScalars.first,
                   ch.unicodeScalars.count == 1,
                   CharacterSet.controlCharacters.contains(firstScalar)
                {
                    continue
                }
                out.append(ch)
            }
        }
        return out
    }

    private static func stripMailto(_ raw: String) -> String {
        if raw.lowercased().hasPrefix("mailto:") {
            return String(raw.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw
    }

    private static func sanitizeTzid(_ raw: String) -> String {
        let forbidden: Set<UnicodeScalar> = ["\"", ";", ":", "\r", "\n", "\0"]
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if forbidden.contains(scalar) || CharacterSet.controlCharacters.contains(scalar) {
                continue
            }
            scalars.append(scalar)
        }
        return String(scalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func formatDateTimeProperty(
        _ name: String,
        value: String,
        isAllDay: Bool,
        timezone: String?
    ) -> String {
        if isAllDay && value.count == 8 && value.allSatisfy(\.isNumber) {
            return "\(name);VALUE=DATE:\(value)"
        }
        if !value.hasSuffix("Z") && !value.hasSuffix("z"),
           let tz = timezone.map(sanitizeTzid),
           !tz.isEmpty,
           tz.uppercased() != "UTC"
        {
            return "\(name);TZID=\"\(tz)\":\(value)"
        }
        return "\(name):\(value)"
    }

    private static func utcTimestampNow() -> String {
        PlumeDateFormatterPool.shared.string(
            from: Date(),
            dateFormat: "yyyyMMdd'T'HHmmss'Z'",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt
        )
    }
}
