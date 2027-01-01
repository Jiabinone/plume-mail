import Foundation
import PlumeModels
import os

/// Time/status bucket filter tabs in the Cross-Inbox Meetings & Invites Agenda Hub.
public enum MeetingAgendaBucket: String, CaseIterable, Identifiable, Sendable, Hashable {
    case all
    case needsRsvp
    case today
    case upcoming
    case past

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .all: return "meetings.bucket.all"
        case .needsRsvp: return "meetings.bucket.needs_rsvp"
        case .today: return "meetings.bucket.today"
        case .upcoming: return "meetings.bucket.upcoming"
        case .past: return "meetings.bucket.past"
        }
    }

    public var systemImage: String {
        switch self {
        case .all: return "calendar"
        case .needsRsvp: return "envelope.badge"
        case .today: return "sun.max.fill"
        case .upcoming: return "calendar.badge.clock"
        case .past: return "clock.arrow.circlepath"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MeetingsAgendaL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Unified RSVP state for both `.ics` invites and text-extracted meeting invitations.
public enum MeetingRsvpState: String, Codable, CaseIterable, Sendable, Hashable {
    case pending
    case accepted
    case tentative
    case declined
    case cancelled

    public var l10nKey: String {
        "meetings.rsvp.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        MeetingsAgendaL10n.string(l10nKey, localeCode: localeCode)
    }

    public var calendarRsvpStatus: CalendarRsvpStatus? {
        switch self {
        case .pending: return .needsAction
        case .accepted: return .accepted
        case .tentative: return .tentative
        case .declined: return .declined
        case .cancelled: return nil
        }
    }

    public static func from(
        icsStatus: String?,
        attendeePartStat: CalendarRsvpStatus?
    ) -> MeetingRsvpState {
        let normalized = icsStatus?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        if normalized == "CANCELLED" {
            return .cancelled
        }
        switch attendeePartStat {
        case .accepted: return .accepted
        case .tentative: return .tentative
        case .declined: return .declined
        case .needsAction, .delegated, .unknown, .none:
            return .pending
        }
    }
}

/// Supported video conferencing platforms recognized by `MeetingURLValidator` and text extraction.
public enum MeetingPlatform: String, Codable, CaseIterable, Sendable, Hashable {
    case zoom
    case googleMeet = "google_meet"
    case teams
    case webex
    case tencentMeeting = "tencent_meeting"
    case feishu
    case dingtalk
    case other

    public var l10nKey: String {
        switch self {
        case .zoom: return "meetings.platform.zoom"
        case .googleMeet: return "meetings.platform.google_meet"
        case .teams: return "meetings.platform.teams"
        case .webex: return "meetings.platform.webex"
        case .tencentMeeting: return "meetings.platform.tencent"
        case .feishu: return "meetings.platform.feishu"
        case .dingtalk: return "meetings.platform.dingtalk"
        case .other: return "meetings.platform.other"
        }
    }

    public func displayName(localeCode: String) -> String {
        MeetingsAgendaL10n.string(l10nKey, localeCode: localeCode)
    }

    public var systemImage: String {
        switch self {
        case .zoom, .googleMeet, .teams, .webex, .tencentMeeting, .feishu, .dingtalk:
            return "video.fill"
        case .other:
            return "calendar"
        }
    }
}

/// Strict anti-phishing validator for conferencing join URLs.
/// Enforces `https://` only, verified conferencing host suffixes, no URL userinfo (`@`),
/// and rejects punycode (`xn--`) or mixed-script homograph hosts.
public enum MeetingURLValidator: Sendable {
    private static let domainToPlatform: [(domain: String, platform: MeetingPlatform)] = [
        ("zoom.us", .zoom),
        ("zoomgov.com", .zoom),
        ("zoom.com.cn", .zoom),
        ("meet.google.com", .googleMeet),
        ("teams.microsoft.com", .teams),
        ("teams.live.com", .teams),
        ("teams.microsoft.us", .teams),
        ("webex.com", .webex),
        ("meeting.tencent.com", .tencentMeeting),
        ("voovmeeting.com", .tencentMeeting),
        ("wemeet.qq.com", .tencentMeeting),
        ("vc.feishu.cn", .feishu),
        ("feishu.cn", .feishu),
        ("vc.larksuite.com", .feishu),
        ("larksuite.com", .feishu),
        ("meeting.dingtalk.com", .dingtalk),
        ("dingtalk.com", .dingtalk),
    ]

    /// Returns a validated HTTPS conferencing `URL`, or `nil` if rejected.
    public static func validate(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }

        // Reject raw control chars or whitespace inside URL
        for scalar in raw.unicodeScalars {
            if scalar.value == 0
                || CharacterSet.controlCharacters.contains(scalar)
                || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                return nil
            }
        }

        // Reject explicit userinfo before Foundation normalizes or tolerates it
        if let schemeEnd = raw.range(of: "://") {
            let afterScheme = raw[schemeEnd.upperBound...]
            let authority = afterScheme.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            if authority.contains("@") {
                return nil
            }
        }

        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              url.user == nil,
              url.password == nil else {
            return nil
        }

        let asciiHost = url.host?.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased() ?? ""
        let decodedHost = url.host(percentEncoded: false)?
            .trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased() ?? asciiHost
        guard !asciiHost.isEmpty, !decodedHost.isEmpty else {
            return nil
        }

        if SuspiciousLinkInterceptor.isPunycodeOrHomographHost(asciiHost)
            || SuspiciousLinkInterceptor.isPunycodeOrHomographHost(decodedHost) {
            return nil
        }

        guard platform(forHost: asciiHost) != nil else {
            return nil
        }

        return url
    }

    /// Identifies the conferencing platform for a validated `URL`.
    public static func platform(for url: URL) -> MeetingPlatform {
        let host = (url.host ?? "").trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        return platform(forHost: host) ?? .other
    }

    /// Infers conferencing platform from a validated URL or fallback text keywords.
    public static func inferPlatform(url: URL?, text: String) -> MeetingPlatform {
        if let url, let matched = platform(forHost: (url.host ?? "").lowercased()) {
            return matched
        }
        let lower = text.lowercased()
        if lower.contains("zoom") { return .zoom }
        if lower.contains("google meet") || lower.contains("meet.google") { return .googleMeet }
        if lower.contains("microsoft teams") || lower.contains("teams.microsoft") { return .teams }
        if lower.contains("webex") { return .webex }
        if lower.contains("腾讯会议") || lower.contains("tencent meeting") || lower.contains("voov") {
            return .tencentMeeting
        }
        if lower.contains("飞书") || lower.contains("feishu") || lower.contains("lark") {
            return .feishu
        }
        if lower.contains("钉钉") || lower.contains("dingtalk") {
            return .dingtalk
        }
        return .other
    }

    private static func platform(forHost host: String) -> MeetingPlatform? {
        for entry in domainToPlatform {
            if host == entry.domain || host.hasSuffix(".\(entry.domain)") {
                return entry.platform
            }
        }
        return nil
    }
}

/// Aggregated meeting or calendar invite entry displayed in the Meetings & Invites Agenda Hub.
public struct MeetingAgendaItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let sourceMessageId: String
    public let accountId: String
    public let title: String
    public let organizer: String?
    public let organizerEmail: String?
    public let startDate: Date?
    public let endDate: Date?
    public let location: String?
    public let platform: MeetingPlatform
    public let verifiedJoinUrl: URL?
    public let meetingCode: String?
    public let passcode: String?
    public let rsvpState: MeetingRsvpState
    public let hasIcsInvite: Bool
    public let calendarInvite: CalendarInvite?
    public let conflictingTitles: [String]
    public let isDismissed: Bool
    public let isSample: Bool
    public let receivedAt: Int64

    public var hasConflict: Bool {
        !conflictingTitles.isEmpty
    }

    public var copyableCredentials: String? {
        let code = meetingCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pass = passcode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch (code.isEmpty, pass.isEmpty) {
        case (false, false):
            return "\(code) (\(pass))"
        case (false, true):
            return code
        case (true, false):
            return pass
        case (true, true):
            return nil
        }
    }

    public init(
        id: String,
        sourceMessageId: String,
        accountId: String,
        title: String,
        organizer: String? = nil,
        organizerEmail: String? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        location: String? = nil,
        platform: MeetingPlatform = .other,
        verifiedJoinUrl: URL? = nil,
        meetingCode: String? = nil,
        passcode: String? = nil,
        rsvpState: MeetingRsvpState = .pending,
        hasIcsInvite: Bool = false,
        calendarInvite: CalendarInvite? = nil,
        conflictingTitles: [String] = [],
        isDismissed: Bool = false,
        isSample: Bool = false,
        receivedAt: Int64 = 0
    ) {
        self.id = id
        self.sourceMessageId = sourceMessageId
        self.accountId = accountId
        self.title = title
        self.organizer = organizer
        self.organizerEmail = organizerEmail
        self.startDate = startDate
        self.endDate = endDate
        self.location = location
        self.platform = platform
        self.verifiedJoinUrl = verifiedJoinUrl
        self.meetingCode = meetingCode
        self.passcode = passcode
        self.rsvpState = rsvpState
        self.hasIcsInvite = hasIcsInvite
        self.calendarInvite = calendarInvite
        self.conflictingTitles = conflictingTitles
        self.isDismissed = isDismissed
        self.isSample = isSample
        self.receivedAt = receivedAt
    }

    /// Effective `[start, end)` interval for conflict evaluation and past classification.
    public var effectiveInterval: (start: Date, end: Date)? {
        guard let startDate else { return nil }
        let resolvedEnd: Date
        if let endDate, endDate > startDate {
            resolvedEnd = endDate
        } else {
            let fallback: TimeInterval = (calendarInvite?.isAllDay == true) ? 86_400 : 1_800
            resolvedEnd = startDate.addingTimeInterval(fallback)
        }
        return (startDate, resolvedEnd)
    }

    public func isPast(now: Date = Date()) -> Bool {
        if let interval = effectiveInterval {
            return interval.end <= now
        }
        if receivedAt > 0 {
            let fallbackEnd = Date(timeIntervalSince1970: TimeInterval(receivedAt)).addingTimeInterval(86_400)
            return fallbackEnd <= now
        }
        return false
    }

    public func isToday(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard !isPast(now: now), let startDate else { return false }
        return calendar.isDate(startDate, inSameDayAs: now)
    }

    public func primaryBucket(now: Date = Date(), calendar: Calendar = .current) -> MeetingAgendaBucket {
        if isPast(now: now) {
            return .past
        }
        if rsvpState == .pending {
            return .needsRsvp
        }
        if isToday(now: now, calendar: calendar) {
            return .today
        }
        return .upcoming
    }

    public func matches(bucket: MeetingAgendaBucket, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch bucket {
        case .all:
            return true
        case .needsRsvp:
            return !isPast(now: now) && rsvpState == .pending
        case .today:
            return isToday(now: now, calendar: calendar)
        case .upcoming:
            return !isPast(now: now) && !isToday(now: now, calendar: calendar)
        case .past:
            return isPast(now: now)
        }
    }

    public func matches(query: String, localeCode: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }

        var haystack: [String] = [
            title,
            accountId,
            platform.displayName(localeCode: "en"),
            platform.displayName(localeCode: "zh-Hans"),
            rsvpState.localizedTitle(localeCode: "en"),
            rsvpState.localizedTitle(localeCode: "zh-Hans"),
        ]
        if let organizer { haystack.append(organizer) }
        if let organizerEmail { haystack.append(organizerEmail) }
        if let location { haystack.append(location) }
        if let meetingCode { haystack.append(meetingCode) }
        if let passcode { haystack.append(passcode) }
        for conflict in conflictingTitles {
            haystack.append(conflict)
        }
        return haystack.contains { $0.localizedCaseInsensitiveContains(needle) }
    }

    public func withRsvpState(_ state: MeetingRsvpState) -> MeetingAgendaItem {
        MeetingAgendaItem(
            id: id,
            sourceMessageId: sourceMessageId,
            accountId: accountId,
            title: title,
            organizer: organizer,
            organizerEmail: organizerEmail,
            startDate: startDate,
            endDate: endDate,
            location: location,
            platform: platform,
            verifiedJoinUrl: verifiedJoinUrl,
            meetingCode: meetingCode,
            passcode: passcode,
            rsvpState: state,
            hasIcsInvite: hasIcsInvite,
            calendarInvite: calendarInvite,
            conflictingTitles: conflictingTitles,
            isDismissed: isDismissed,
            isSample: isSample,
            receivedAt: receivedAt
        )
    }

    public func withDismissed(_ dismissed: Bool) -> MeetingAgendaItem {
        MeetingAgendaItem(
            id: id,
            sourceMessageId: sourceMessageId,
            accountId: accountId,
            title: title,
            organizer: organizer,
            organizerEmail: organizerEmail,
            startDate: startDate,
            endDate: endDate,
            location: location,
            platform: platform,
            verifiedJoinUrl: verifiedJoinUrl,
            meetingCode: meetingCode,
            passcode: passcode,
            rsvpState: rsvpState,
            hasIcsInvite: hasIcsInvite,
            calendarInvite: calendarInvite,
            conflictingTitles: conflictingTitles,
            isDismissed: dismissed,
            isSample: isSample,
            receivedAt: receivedAt
        )
    }

    public func withConflictingTitles(_ titles: [String]) -> MeetingAgendaItem {
        MeetingAgendaItem(
            id: id,
            sourceMessageId: sourceMessageId,
            accountId: accountId,
            title: title,
            organizer: organizer,
            organizerEmail: organizerEmail,
            startDate: startDate,
            endDate: endDate,
            location: location,
            platform: platform,
            verifiedJoinUrl: verifiedJoinUrl,
            meetingCode: meetingCode,
            passcode: passcode,
            rsvpState: rsvpState,
            hasIcsInvite: hasIcsInvite,
            calendarInvite: calendarInvite,
            conflictingTitles: titles,
            isDismissed: isDismissed,
            isSample: isSample,
            receivedAt: receivedAt
        )
    }
}

/// KPI summary metrics for the Meetings & Invites Agenda Hub.
public struct MeetingsAgendaSummary: Equatable, Sendable {
    public let totalActive: Int
    public let hiddenCount: Int
    public let pendingRsvpCount: Int
    public let todayCount: Int
    public let conflictCount: Int
    public let upcomingCount: Int
    public let pastCount: Int

    public static let empty = MeetingsAgendaSummary(
        totalActive: 0,
        hiddenCount: 0,
        pendingRsvpCount: 0,
        todayCount: 0,
        conflictCount: 0,
        upcomingCount: 0,
        pastCount: 0
    )

    public init(
        totalActive: Int,
        hiddenCount: Int,
        pendingRsvpCount: Int,
        todayCount: Int,
        conflictCount: Int,
        upcomingCount: Int,
        pastCount: Int = 0
    ) {
        self.totalActive = totalActive
        self.hiddenCount = hiddenCount
        self.pendingRsvpCount = pendingRsvpCount
        self.todayCount = todayCount
        self.conflictCount = conflictCount
        self.upcomingCount = upcomingCount
        self.pastCount = pastCount
    }

    public func count(for bucket: MeetingAgendaBucket) -> Int {
        switch bucket {
        case .all: return totalActive
        case .needsRsvp: return pendingRsvpCount
        case .today: return todayCount
        case .upcoming: return upcomingCount
        case .past: return pastCount
        }
    }
}

/// Generates RFC 5545 `.ics` payloads for exporting any `MeetingAgendaItem`.
public enum MeetingICSGenerator: Sendable {
    public static func generateICS(for item: MeetingAgendaItem) -> String {
        if let raw = item.calendarInvite?.rawIcs.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty,
           raw.contains("BEGIN:VCALENDAR"),
           raw.contains("BEGIN:VEVENT") {
            return raw.hasSuffix("\n") ? raw : "\(raw)\r\n"
        }

        let posix = Locale(identifier: "en_US_POSIX")
        let utc = TimeZone(secondsFromGMT: 0) ?? .gmt
        let start = item.startDate ?? Date(timeIntervalSince1970: TimeInterval(max(item.receivedAt, 0)))
        let end = (item.endDate.flatMap { $0 > start ? $0 : nil }) ?? start.addingTimeInterval(1_800)

        let dtstamp = PlumeDateFormatterPool.shared.string(
            from: Date(),
            dateFormat: "yyyyMMdd'T'HHmmss'Z'",
            locale: posix,
            timeZone: utc
        )
        let dtstart = PlumeDateFormatterPool.shared.string(
            from: start,
            dateFormat: "yyyyMMdd'T'HHmmss'Z'",
            locale: posix,
            timeZone: utc
        )
        let dtend = PlumeDateFormatterPool.shared.string(
            from: end,
            dateFormat: "yyyyMMdd'T'HHmmss'Z'",
            locale: posix,
            timeZone: utc
        )

        let cleanUid = sanitizeSingleLine(item.calendarInvite?.uid ?? item.id)
        let uid = cleanUid.isEmpty ? "plume-meeting-\(UUID().uuidString)" : cleanUid

        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Plume Mail//Meetings Agenda Hub//EN",
            "METHOD:PUBLISH",
            "BEGIN:VEVENT",
            "UID:\(uid)",
            "DTSTAMP:\(dtstamp)",
            "DTSTART:\(dtstart)",
            "DTEND:\(dtend)",
            "SUMMARY:\(escapeIcsText(item.title))",
        ]

        if let location = item.location?.trimmingCharacters(in: .whitespacesAndNewlines), !location.isEmpty {
            lines.append("LOCATION:\(escapeIcsText(location))")
        }

        if let joinUrl = item.verifiedJoinUrl {
            lines.append("URL:\(joinUrl.absoluteString)")
        }

        var descParts: [String] = []
        if let joinUrl = item.verifiedJoinUrl {
            descParts.append("Join: \(joinUrl.absoluteString)")
        }
        if let code = item.meetingCode, !code.isEmpty {
            descParts.append("Meeting ID: \(code)")
        }
        if let pass = item.passcode, !pass.isEmpty {
            descParts.append("Passcode: \(pass)")
        }
        if !descParts.isEmpty {
            lines.append("DESCRIPTION:\(escapeIcsText(descParts.joined(separator: "\n")))")
        }

        if let orgEmail = CalendarInviteHelper.singleSafeEmail(item.organizerEmail) {
            if let orgName = item.organizer.map(sanitizeSingleLine), !orgName.isEmpty {
                let quoted = orgName.replacingOccurrences(of: "\"", with: "'")
                lines.append("ORGANIZER;CN=\"\(quoted)\":mailto:\(orgEmail)")
            } else {
                lines.append("ORGANIZER:mailto:\(orgEmail)")
            }
        }

        lines.append("END:VEVENT")
        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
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
                   CharacterSet.controlCharacters.contains(firstScalar) {
                    continue
                }
                out.append(ch)
            }
        }
        return out
    }
}

/// Persistence store for hidden/dismissed meeting IDs and local RSVP overrides,
/// keeping `--demo` sessions strictly in memory so real `UserDefaults` stay untouched.
public final class MeetingsAgendaStateStore: @unchecked Sendable {
    public static let dismissedUserDefaultsKey = "plume.meetings.dismissed_ids"
    public static let rsvpUserDefaultsKey = "plume.meetings.rsvp_overrides"

    private struct StateSnapshot: Sendable {
        var dismissedIds: Set<String> = []
        var rsvpOverrides: [String: MeetingRsvpState] = [:]
    }

    private static let sharedDemoStorage = OSAllocatedUnfairLock<StateSnapshot>(initialState: StateSnapshot())

    private let userDefaults: UserDefaults
    private let dismissedKey: String
    private let rsvpKey: String
    private let isDemo: Bool
    private let useSharedDemoStore: Bool
    private let localDemoStorage = OSAllocatedUnfairLock<StateSnapshot>(initialState: StateSnapshot())

    public init(
        isDemo: Bool = false,
        defaults: UserDefaults = .standard,
        dismissedKey: String = MeetingsAgendaStateStore.dismissedUserDefaultsKey,
        rsvpKey: String = MeetingsAgendaStateStore.rsvpUserDefaultsKey,
        useSharedDemoStore: Bool = true
    ) {
        self.isDemo = isDemo
        self.userDefaults = defaults
        self.dismissedKey = dismissedKey
        self.rsvpKey = rsvpKey
        self.useSharedDemoStore = useSharedDemoStore
    }

    public func loadDismissedIds() -> Set<String> {
        if isDemo {
            return readDemoSnapshot().dismissedIds
        }
        return Set(userDefaults.stringArray(forKey: dismissedKey) ?? [])
    }

    public func saveDismissedIds(_ ids: Set<String>) {
        if isDemo {
            updateDemoSnapshot { $0.dismissedIds = ids }
            return
        }
        userDefaults.set(ids.sorted(), forKey: dismissedKey)
    }

    public func dismiss(_ id: String) {
        var current = loadDismissedIds()
        current.insert(id)
        saveDismissedIds(current)
    }

    public func restore(_ id: String) {
        var current = loadDismissedIds()
        current.remove(id)
        saveDismissedIds(current)
    }

    public func loadRsvpOverrides() -> [String: MeetingRsvpState] {
        if isDemo {
            return readDemoSnapshot().rsvpOverrides
        }
        guard let raw = userDefaults.dictionary(forKey: rsvpKey) as? [String: String] else {
            return [:]
        }
        var parsed: [String: MeetingRsvpState] = [:]
        for (itemId, rawState) in raw {
            if let state = MeetingRsvpState(rawValue: rawState) {
                parsed[itemId] = state
            }
        }
        return parsed
    }

    public func setRsvpState(_ state: MeetingRsvpState, for id: String) {
        if isDemo {
            updateDemoSnapshot { $0.rsvpOverrides[id] = state }
            return
        }
        var current = loadRsvpOverrides()
        current[id] = state
        let rawMap = current.mapValues(\.rawValue)
        userDefaults.set(rawMap, forKey: rsvpKey)
    }

    public func clearAll() {
        if isDemo {
            updateDemoSnapshot { $0 = StateSnapshot() }
            return
        }
        userDefaults.removeObject(forKey: dismissedKey)
        userDefaults.removeObject(forKey: rsvpKey)
    }

    private func readDemoSnapshot() -> StateSnapshot {
        useSharedDemoStore
            ? Self.sharedDemoStorage.withLock { $0 }
            : localDemoStorage.withLock { $0 }
    }

    private func updateDemoSnapshot(_ body: @Sendable (inout StateSnapshot) -> Void) {
        if useSharedDemoStore {
            Self.sharedDemoStorage.withLock { body(&$0) }
        } else {
            localDemoStorage.withLock { body(&$0) }
        }
    }
}
