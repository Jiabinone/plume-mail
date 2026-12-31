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
