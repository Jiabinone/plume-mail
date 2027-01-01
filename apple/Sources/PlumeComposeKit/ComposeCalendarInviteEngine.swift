import Foundation
import PlumeModels

/// Pure RFC 5545 iCalendar generator, text/line-folding sanitizer, recipient parser,
/// bilingual body summary formatter, and preferences store for Compose Calendar Invite Studio.
public enum ComposeCalendarInviteEngine: Sendable {
    public static let icsContentType = "text/calendar; charset=utf-8; method=REQUEST"
    public static let defaultFoldMaxOctets = 75

    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let utcTimeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
    private static let replyPrefixRegex = try? NSRegularExpression(
        pattern: #"^(?:re|fwd|fw|回复|转发|答复)(?:\[\d+\])?[:：]\s*"#,
        options: [.caseInsensitive]
    )

    // MARK: - RFC 5545 Generation

    /// Builds a CRLF-delimited, 75-octet-folded RFC 5545 `VCALENDAR` (`METHOD:REQUEST`) payload.
    public static func buildIcs(
        draft: CalendarInviteDraft,
        now: Date = Date(),
        uid: String = UUID().uuidString
    ) throws -> String {
        let trimmedSummary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSummary.isEmpty else {
            throw CalendarInviteValidationError.emptySummary
        }

        let safeUid = sanitizeUid(uid)
        let dtstamp = formatUtcDateTime(now)
        let tz = draft.resolvedTimeZone

        var logicalLines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Plume Mail//Calendar Invite//EN",
            "CALSCALE:GREGORIAN",
            "METHOD:REQUEST",
            "BEGIN:VEVENT",
            "UID:\(safeUid)",
            "DTSTAMP:\(dtstamp)",
            "SEQUENCE:0",
        ]

        if draft.isAllDay {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            let startDay = cal.startOfDay(for: draft.startDate)
            let endDay = cal.date(byAdding: .day, value: 1, to: startDay) ?? startDay.addingTimeInterval(86_400)
            logicalLines.append("DTSTART;VALUE=DATE:\(formatDateOnly(startDay, timeZone: tz))")
            logicalLines.append("DTEND;VALUE=DATE:\(formatDateOnly(endDay, timeZone: tz))")
        } else if isUtcTimeZoneId(draft.timeZoneId) {
            logicalLines.append("DTSTART:\(formatUtcDateTime(draft.startDate))")
            logicalLines.append("DTEND:\(formatUtcDateTime(draft.endDate))")
        } else {
            let rawTzId = draft.timeZoneId.trimmingCharacters(in: .whitespacesAndNewlines)
            let effectiveTzId = TimeZone(identifier: rawTzId) != nil ? rawTzId : tz.identifier
            let safeTzId = sanitizeTzid(effectiveTzId)
            if safeTzId.isEmpty || isUtcTimeZoneId(safeTzId) {
                logicalLines.append("DTSTART:\(formatUtcDateTime(draft.startDate))")
                logicalLines.append("DTEND:\(formatUtcDateTime(draft.endDate))")
            } else {
                logicalLines.append("DTSTART;TZID=\(safeTzId):\(formatLocalDateTime(draft.startDate, timeZone: tz))")
                logicalLines.append("DTEND;TZID=\(safeTzId):\(formatLocalDateTime(draft.endDate, timeZone: tz))")
            }
        }

        logicalLines.append("SUMMARY:\(escapeIcsText(trimmedSummary))")

        let trimmedLocation = draft.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLocation.isEmpty {
            logicalLines.append("LOCATION:\(escapeIcsText(trimmedLocation))")
        }

        if let safeUrl = validatedMeetingUrl(draft.meetingUrl) {
            logicalLines.append("URL:\(sanitizeSingleLine(safeUrl.absoluteString))")
        }

        let trimmedNotes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNotes.isEmpty {
            logicalLines.append("DESCRIPTION:\(escapeIcsText(trimmedNotes))")
        }

        if let orgEmail = cleanValidEmail(draft.organizerEmail) {
            if let orgName = draft.organizerName.map(sanitizeParamValue), !orgName.isEmpty {
                logicalLines.append("ORGANIZER;CN=\"\(orgName)\":mailto:\(orgEmail)")
            } else {
                logicalLines.append("ORGANIZER:mailto:\(orgEmail)")
            }
        }

        var seenAttendees: Set<String> = []
        for attendee in draft.attendees {
            guard let email = cleanValidEmail(attendee.email),
                  seenAttendees.insert(email).inserted else {
                continue
            }
            if let name = attendee.name.map(sanitizeParamValue), !name.isEmpty {
                logicalLines.append(
                    "ATTENDEE;CN=\"\(name)\";RSVP=TRUE;PARTSTAT=NEEDS-ACTION;ROLE=REQ-PARTICIPANT:mailto:\(email)"
                )
            } else {
                logicalLines.append(
                    "ATTENDEE;RSVP=TRUE;PARTSTAT=NEEDS-ACTION;ROLE=REQ-PARTICIPANT:mailto:\(email)"
                )
            }
        }

        if let rrule = draft.recurrence.rruleValue {
            logicalLines.append("RRULE:\(rrule)")
        }

        if let trigger = draft.reminder.triggerValue {
            logicalLines.append("BEGIN:VALARM")
            logicalLines.append("ACTION:DISPLAY")
            logicalLines.append("DESCRIPTION:\(escapeIcsText(trimmedSummary))")
            logicalLines.append("TRIGGER:\(trigger)")
            logicalLines.append("END:VALARM")
        }

        logicalLines.append("END:VEVENT")
        logicalLines.append("END:VCALENDAR")

        let foldedLines = logicalLines.map { foldIcsLine($0, maxOctets: defaultFoldMaxOctets) }
        return foldedLines.joined(separator: "\r\n") + "\r\n"
    }

    // MARK: - Escaping, Sanitization & Folding

    /// Escapes RFC 5545 `TEXT` values (`\`, `;`, `,`, newlines) and strips `\r`, NUL, and control chars.
    public static func escapeIcsText(_ raw: String) -> String {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        var out = ""
        out.reserveCapacity(normalized.count)
        for ch in normalized {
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
                if let first = ch.unicodeScalars.first,
                   ch.unicodeScalars.count == 1,
                   CharacterSet.controlCharacters.contains(first) {
                    continue
                }
                out.append(ch)
            }
        }
        return out
    }

    /// Folds a single RFC 5545 content line at `maxOctets` UTF-8 bytes without splitting UTF-8 code points.
    public static func foldIcsLine(_ line: String, maxOctets: Int = defaultFoldMaxOctets) -> String {
        let sanitized = stripLineBreaksAndControl(line)
        let limit = max(2, maxOctets)
        if sanitized.utf8.count <= limit {
            return sanitized
        }

        var physicalLines: [String] = []
        var current = ""
        var currentBytes = 0
        var isFirstLine = true

        func startContinuation(with scalarText: String, bytes: Int) {
            if !current.isEmpty {
                physicalLines.append(current)
            }
            isFirstLine = false
            current = " " + scalarText
            currentBytes = 1 + bytes
        }

        for ch in sanitized {
            let chunk = String(ch)
            let chunkBytes = chunk.utf8.count
            if currentBytes + chunkBytes <= limit {
                current.append(ch)
                currentBytes += chunkBytes
            } else if 1 + chunkBytes <= limit {
                startContinuation(with: chunk, bytes: chunkBytes)
            } else {
                // Pathological multi-scalar grapheme cluster exceeding line limit: split safely on Unicode scalars.
                for scalar in chunk.unicodeScalars {
                    let scalarStr = String(scalar)
                    let scalarBytes = scalarStr.utf8.count
                    if currentBytes + scalarBytes <= limit && (!isFirstLine || currentBytes > 0) {
                        current.append(scalarStr)
                        currentBytes += scalarBytes
                    } else if currentBytes == 0 && scalarBytes <= limit {
                        current.append(scalarStr)
                        currentBytes += scalarBytes
                    } else {
                        startContinuation(with: scalarStr, bytes: scalarBytes)
                    }
                }
            }
        }

        if !current.isEmpty {
            physicalLines.append(current)
        }
        return physicalLines.joined(separator: "\r\n")
    }

    /// Unfolds RFC 5545 CRLF+SPACE / CRLF+TAB sequences back into logical lines.
    public static func unfoldIcsLines(_ raw: String) -> [String] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var lines: [String] = []
        for line in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix(" ") || line.hasPrefix("\t") {
                let continuation = String(line.dropFirst())
                if !lines.isEmpty {
                    lines[lines.count - 1].append(continuation)
                } else {
                    lines.append(continuation)
                }
            } else if !line.isEmpty {
                lines.append(String(line))
            }
        }
        return lines
    }

    /// Validates that a meeting URL uses `http` or `https` and has a non-empty host.
    public static func validatedMeetingUrl(_ raw: String) -> URL? {
        let cleaned = sanitizeSingleLine(raw)
        guard !cleaned.isEmpty,
              let url = URL(string: cleaned),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return url
    }

    /// Produces a safe `<slug>.ics` filename with zero path traversal or illegal filesystem characters.
    public static func sanitizeFilename(for summary: String) -> String {
        let withoutDots = summary.replacingOccurrences(of: "..", with: "-")
        var slug = ""
        var lastWasDash = false

        for scalar in withoutDots.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                slug.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash {
                slug.append("-")
                lastWasDash = true
            }
        }

        let trimmed = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        let capped = String(trimmed.prefix(64)).trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        let finalStem = capped.isEmpty ? "meeting-invite" : capped
        return "\(finalStem).ics"
    }

    // MARK: - Compose Pre-fill & Attendees

    /// Strips leading `Re:`, `Fwd:`, `Fw:`, `回复:`, `转发:`, `答复:` chains from an email subject.
    public static func stripReplyPrefixes(from subject: String) -> String {
        var current = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        while let regex = replyPrefixRegex {
            let range = NSRange(current.startIndex..<current.endIndex, in: current)
            guard let match = regex.firstMatch(in: current, options: [], range: range),
                  match.range.location == 0,
                  match.range.length > 0,
                  let swiftRange = Range(match.range, in: current) else {
                break
            }
            current = String(current[swiftRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return current
    }

    /// Extracts and case-insensitively deduplicates valid attendees from `To` and `Cc` RFC 5322 headers.
    public static func extractAttendees(fromTo to: String, cc: String) -> [CalendarInviteAttendee] {
        RecipientTimezoneEngine.parseRecipients(to: to, cc: cc, bcc: "")
            .map { CalendarInviteAttendee(email: $0.email, name: $0.displayName) }
    }

    /// Validates a single email address string for quick manual attendee addition.
    public static func normalizedValidEmail(_ raw: String) -> String? {
        cleanValidEmail(raw)
    }

    /// Builds an initial `CalendarInviteDraft` pre-filled from Compose state and preferences (or demo seed).
    public static func prefillDraft(
        subject: String,
        to: String,
        cc: String,
        organizerName: String?,
        organizerEmail: String?,
        preferences: CalendarInvitePreferences,
        isDemoMode: Bool,
        localeCode: String,
        referenceDate: Date = Date()
    ) -> CalendarInviteDraft {
        let strippedTitle = stripReplyPrefixes(from: subject)
        let attendees = extractAttendees(fromTo: to, cc: cc)

        if isDemoMode && strippedTitle.isEmpty && attendees.isEmpty {
            var demo = demoDraft(localeCode: localeCode, referenceDate: referenceDate)
            demo.duration = preferences.defaultDuration
            demo.reminder = preferences.defaultReminder
            if !preferences.defaultTimeZoneId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                demo.timeZoneId = preferences.defaultTimeZoneId
            }
            if let email = cleanValidEmail(organizerEmail) {
                demo.organizerEmail = email
                demo.organizerName = organizerName
            }
            return demo
        }

        return CalendarInviteDraft(
            summary: strippedTitle,
            isAllDay: false,
            startDate: CalendarInviteDraft.defaultStartDate(from: referenceDate),
            duration: preferences.defaultDuration,
            timeZoneId: preferences.defaultTimeZoneId,
            recurrence: .none,
            reminder: preferences.defaultReminder,
            location: "",
            meetingUrl: "",
            notes: "",
            organizerName: organizerName,
            organizerEmail: cleanValidEmail(organizerEmail),
            attendees: attendees
        )
    }

    /// Returns a realistic bilingual sample draft for `--demo` mode.
    public static func demoDraft(localeCode: String, referenceDate: Date = Date()) -> CalendarInviteDraft {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let start = CalendarInviteDraft.defaultStartDate(from: referenceDate)
        if isZh {
            return CalendarInviteDraft(
                summary: "Q2 产品路线图对齐会",
                isAllDay: false,
                startDate: start,
                duration: .min45,
                timeZoneId: "Asia/Shanghai",
                recurrence: .weekly,
                reminder: .min15,
                location: "云端会议室 B / Zoom",
                meetingUrl: "https://meet.plume.example/q2-roadmap",
                notes: "1. 回顾 Q1 核心指标\n2. 确认 Q2 里程碑与负责人\n3. 同步设计评审时间窗",
                organizerName: "陈明",
                organizerEmail: "ming.chen@plume.example",
                attendees: [
                    CalendarInviteAttendee(email: "zhiyao.lin@studio.example", name: "林知遥"),
                    CalendarInviteAttendee(email: "alex.chen@acme-partner.com", name: "Alex Chen"),
                ]
            )
        }
        return CalendarInviteDraft(
            summary: "Q2 Product Roadmap Sync",
            isAllDay: false,
            startDate: start,
            duration: .min45,
            timeZoneId: "America/Los_Angeles",
            recurrence: .weekly,
            reminder: .min15,
            location: "Studio Room B / Video Call",
            meetingUrl: "https://meet.plume.example/q2-roadmap",
            notes: "1. Review Q1 launch metrics\n2. Lock Q2 milestones & owners\n3. Align design review window",
            organizerName: "Ming Chen",
            organizerEmail: "ming.chen@plume.example",
            attendees: [
                CalendarInviteAttendee(email: "alex.chen@acme-partner.com", name: "Alex Chen"),
                CalendarInviteAttendee(email: "sarah.wu@studio.example", name: "Sarah Wu"),
            ]
        )
    }

    // MARK: - Email Body Summary Formatting

    /// Formats a clean bilingual summary block for inserting into Plain Text or Markdown email bodies.
    public static func formatBodySummary(
        draft: CalendarInviteDraft,
        localeCode: String,
        isMarkdown: Bool
    ) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let tz = draft.resolvedTimeZone
        let title = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTitle = title.isEmpty
            ? ComposeCalendarInviteL10n.string("cal_invite.summary.heading", localeCode: localeCode)
            : title

        let whenValue = formattedWhenLine(draft: draft, timeZone: tz, isZh: isZh, localeCode: localeCode)
        var items: [(label: String, value: String)] = [
            (ComposeCalendarInviteL10n.string("cal_invite.summary.when", localeCode: localeCode), whenValue),
        ]

        if draft.recurrence != .none {
            items.append((
                ComposeCalendarInviteL10n.string("cal_invite.summary.repeat", localeCode: localeCode),
                draft.recurrence.localizedLabel(localeCode: localeCode)
            ))
        }

        let location = draft.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !location.isEmpty {
            items.append((
                ComposeCalendarInviteL10n.string("cal_invite.summary.location", localeCode: localeCode),
                location
            ))
        }

        if let safeUrl = validatedMeetingUrl(draft.meetingUrl) {
            items.append((
                ComposeCalendarInviteL10n.string("cal_invite.summary.link", localeCode: localeCode),
                safeUrl.absoluteString
            ))
        }

        if !draft.attendees.isEmpty {
            let names = draft.attendees.map(\.displayLabel).joined(separator: ", ")
            items.append((
                ComposeCalendarInviteL10n.string("cal_invite.summary.attendees", localeCode: localeCode),
                names
            ))
        }

        let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            items.append((
                ComposeCalendarInviteL10n.string("cal_invite.summary.notes", localeCode: localeCode),
                notes.replacingOccurrences(of: "\r\n", with: "\n")
            ))
        }

        let footerHint = ComposeCalendarInviteL10n.string("cal_invite.summary.ics_hint", localeCode: localeCode)
        let colon = isZh ? "：" : ": "

        if isMarkdown {
            var lines: [String] = ["### \(effectiveTitle)"]
            for item in items {
                lines.append("- **\(item.label)\(colon)**\(item.value)")
            }
            lines.append("")
            lines.append("_\(footerHint)_")
            return lines.joined(separator: "\n")
        }

        var lines: [String] = [effectiveTitle]
        for item in items {
            lines.append("• \(item.label)\(colon)\(item.value)")
        }
        lines.append(footerHint)
        return lines.joined(separator: "\n")
    }

    /// Inserts a formatted summary block into an existing email body cleanly.
    public static func insertSummaryBlock(_ block: String, into currentBody: String) -> String {
        let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return currentBody }
        return ReplyTemplateRenderer.insertRendered(trimmed, into: currentBody)
    }

    // MARK: - Private Formatting & Sanitization Helpers

    private static func formattedWhenLine(
        draft: CalendarInviteDraft,
        timeZone: TimeZone,
        isZh: Bool,
        localeCode: String
    ) -> String {
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        if draft.isAllDay {
            let dateFormat = isZh ? "yyyy年M月d日 EEE" : "EEE, MMM d, yyyy"
            let dateStr = PlumeDateFormatterPool.shared.string(
                from: draft.startDate,
                dateFormat: dateFormat,
                locale: locale,
                timeZone: timeZone
            )
            return ComposeCalendarInviteL10n.format("cal_invite.summary.all_day_fmt", localeCode: localeCode, dateStr)
        }

        let dateFormat = isZh ? "yyyy年M月d日 EEE" : "EEE, MMM d, yyyy"
        let dateStr = PlumeDateFormatterPool.shared.string(
            from: draft.startDate,
            dateFormat: dateFormat,
            locale: locale,
            timeZone: timeZone
        )
        let startStr = PlumeDateFormatterPool.shared.string(
            from: draft.startDate,
            dateFormat: "HH:mm",
            locale: posixLocale,
            timeZone: timeZone
        )
        let endStr = PlumeDateFormatterPool.shared.string(
            from: draft.endDate,
            dateFormat: "HH:mm",
            locale: posixLocale,
            timeZone: timeZone
        )
        let tzAbbr = timeZone.abbreviation(for: draft.startDate) ?? timeZone.identifier
        return "\(dateStr) \(startStr)–\(endStr) (\(tzAbbr))"
    }

    private static func formatUtcDateTime(_ date: Date) -> String {
        PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "yyyyMMdd'T'HHmmss'Z'",
            locale: posixLocale,
            timeZone: utcTimeZone
        )
    }

    private static func formatLocalDateTime(_ date: Date, timeZone: TimeZone) -> String {
        PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "yyyyMMdd'T'HHmmss",
            locale: posixLocale,
            timeZone: timeZone
        )
    }

    private static func formatDateOnly(_ date: Date, timeZone: TimeZone) -> String {
        PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "yyyyMMdd",
            locale: posixLocale,
            timeZone: timeZone
        )
    }

    private static func isUtcTimeZoneId(_ id: String) -> Bool {
        let upper = id.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return upper == "UTC" || upper == "GMT" || upper == "ETC/UTC" || upper == "ETC/GMT"
    }

    private static func stripLineBreaksAndControl(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if scalar == "\r" || scalar == "\n" || scalar.value == 0 || CharacterSet.controlCharacters.contains(scalar) {
                continue
            }
            scalars.append(scalar)
        }
        return String(scalars)
    }

    private static func sanitizeSingleLine(_ raw: String) -> String {
        stripLineBreaksAndControl(raw)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sanitizeParamValue(_ raw: String) -> String {
        sanitizeSingleLine(raw).replacingOccurrences(of: "\"", with: "'")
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

    private static func sanitizeUid(_ raw: String) -> String {
        let cleaned = sanitizeSingleLine(raw).replacingOccurrences(of: " ", with: "-")
        return cleaned.isEmpty ? "plume-\(UUID().uuidString)" : cleaned
    }

    private static func cleanValidEmail(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var cleaned = sanitizeSingleLine(raw)
        if cleaned.lowercased().hasPrefix("mailto:") {
            cleaned = String(cleaned.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let lower = cleaned.lowercased()
        guard AccountOnboardingHelper.isValidEmail(lower) else { return nil }
        return lower
    }
}

/// Persists Calendar Invite Studio preferences in `UserDefaults`, completely isolated in `--demo` mode.
public final class ComposeCalendarInvitePreferencesStore: @unchecked Sendable {
    public static let storageKey = "plume.compose.calendarInvite.prefs.v1"

    private let userDefaults: UserDefaults
    private let isDemoMode: Bool
    private let lock = NSLock()
    private var inMemoryDemoPreferences: CalendarInvitePreferences

    public init(
        userDefaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments
    ) {
        self.userDefaults = userDefaults
        self.isDemoMode = isDemoMode || commandLineArguments.contains("--demo")
        self.inMemoryDemoPreferences = CalendarInvitePreferences()
    }

    public func loadPreferences() -> CalendarInvitePreferences {
        if isDemoMode {
            lock.lock()
            defer { lock.unlock() }
            return inMemoryDemoPreferences
        }

        guard let data = userDefaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode(CalendarInvitePreferences.self, from: data) else {
            return CalendarInvitePreferences()
        }
        return decoded
    }

    public func savePreferences(_ preferences: CalendarInvitePreferences) {
        if isDemoMode {
            lock.lock()
            inMemoryDemoPreferences = preferences
            lock.unlock()
            return
        }

        if let data = try? JSONEncoder().encode(preferences) {
            userDefaults.set(data, forKey: Self.storageKey)
        }
    }
}
