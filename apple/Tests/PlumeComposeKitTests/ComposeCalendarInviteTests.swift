import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("ComposeCalendarInviteTests")
struct ComposeCalendarInviteTests {
    private static func makeInviteTestDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0,
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0)!
    ) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = DateComponents(
            timeZone: timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second
        )
        return cal.date(from: comps)!
    }

    private static func placeholderTokens(in formatString: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"%(?:[0-9]+\$)?(?:lld|@|d|f|s)"#)
        let range = NSRange(formatString.startIndex..<formatString.endIndex, in: formatString)
        return regex.matches(in: formatString, range: range).compactMap {
            Range($0.range, in: formatString).map { String(formatString[$0]) }
        }
    }

    @Test("Escapes backslash, semicolon, comma, and newlines while blocking CRLF header injection")
    func escapesTextAndBlocksCrlfInjection() throws {
        let raw = "Sync\\Plan; Phase 1, Part A\r\nATTENDEE:mailto:evil@attacker.com\nLine 3\0"
        let escaped = ComposeCalendarInviteEngine.escapeIcsText(raw)
        #expect(escaped == "Sync\\\\Plan\\; Phase 1\\, Part A\\nATTENDEE:mailto:evil@attacker.com\\nLine 3")
        #expect(!escaped.contains("\r"))
        #expect(!escaped.contains("\n"))

        let start = Self.makeInviteTestDate(year: 2027, month: 3, day: 10, hour: 9, minute: 0)
        let draft = CalendarInviteDraft(
            summary: "Roadmap\r\nATTENDEE:mailto:injected@evil.com",
            startDate: start,
            duration: .min30,
            timeZoneId: "UTC",
            location: "Room A; Floor 3, HQ\r\nURL:javascript:alert(1)",
            notes: "Line 1\nLine 2; comma, slash\\",
            organizerName: "Bob \"Admin\"\r\nBcc:evil@x.com",
            organizerEmail: "bob@plume.example",
            attendees: [
                CalendarInviteAttendee(email: "alice@plume.example", name: "Alice\r\nRole:Evil"),
            ]
        )

        let ics = try ComposeCalendarInviteEngine.buildIcs(draft: draft, now: start, uid: "inj-test-1")
        let unfolded = ComposeCalendarInviteEngine.unfoldIcsLines(ics)

        let attendeeLines = unfolded.filter { $0.hasPrefix("ATTENDEE") }
        #expect(attendeeLines.count == 1)
        #expect(attendeeLines[0].contains("mailto:alice@plume.example"))
        #expect(!attendeeLines[0].contains("injected@evil.com"))
        #expect(unfolded.contains("SUMMARY:Roadmap\\nATTENDEE:mailto:injected@evil.com"))
        #expect(unfolded.contains("LOCATION:Room A\\; Floor 3\\, HQ\\nURL:javascript:alert(1)"))
        #expect(unfolded.contains("DESCRIPTION:Line 1\\nLine 2\\; comma\\, slash\\\\"))
        #expect(unfolded.contains("ORGANIZER;CN=\"Bob 'Admin'Bcc:evil@x.com\":mailto:bob@plume.example"))
    }

    @Test("Folds long ASCII and CJK lines at <= 75 UTF-8 octets without splitting multi-byte code points")
    func foldsLinesWithin75OctetsSafely() throws {
        let asciiLine = "SUMMARY:" + String(repeating: "AbcDefGhij", count: 15)
        let foldedAscii = ComposeCalendarInviteEngine.foldIcsLine(asciiLine)
        let asciiParts = foldedAscii.components(separatedBy: "\r\n")
        #expect(asciiParts.count >= 2)
        for (idx, part) in asciiParts.enumerated() {
            #expect(part.utf8.count <= 75)
            if idx > 0 {
                #expect(part.hasPrefix(" "))
            }
        }
        #expect(ComposeCalendarInviteEngine.unfoldIcsLines(foldedAscii) == [asciiLine])

        let cjkLine = "DESCRIPTION:" + String(repeating: "产品路线图对齐评审会🚀", count: 12)
        let foldedCjk = ComposeCalendarInviteEngine.foldIcsLine(cjkLine)
        let cjkParts = foldedCjk.components(separatedBy: "\r\n")
        #expect(cjkParts.count >= 3)
        for (idx, part) in cjkParts.enumerated() {
            #expect(part.utf8.count <= 75)
            let data = Data(part.utf8)
            #expect(String(data: data, encoding: .utf8) == part)
            if idx > 0 {
                #expect(part.hasPrefix(" "))
            }
        }
        #expect(ComposeCalendarInviteEngine.unfoldIcsLines(foldedCjk) == [cjkLine])
    }

    @Test("Builds valid UTC, explicit TZID, and exclusive all-day VALUE=DATE events")
    func buildsUtcTzidAndAllDayEvents() throws {
        let now = Self.makeInviteTestDate(year: 2027, month: 1, day: 15, hour: 8, minute: 0)

        let utcStart = Self.makeInviteTestDate(year: 2027, month: 5, day: 20, hour: 14, minute: 30)
        let utcDraft = CalendarInviteDraft(
            summary: "UTC Sync",
            isAllDay: false,
            startDate: utcStart,
            duration: .min45,
            timeZoneId: "UTC",
            recurrence: .none,
            reminder: .none
        )
        let utcIcs = try ComposeCalendarInviteEngine.buildIcs(draft: utcDraft, now: now, uid: "utc-1")
        #expect(utcIcs.hasSuffix("\r\n"))
        let utcLines = ComposeCalendarInviteEngine.unfoldIcsLines(utcIcs)
        #expect(utcLines.contains("BEGIN:VCALENDAR"))
        #expect(utcLines.contains("VERSION:2.0"))
        #expect(utcLines.contains("PRODID:-//Plume Mail//Calendar Invite//EN"))
        #expect(utcLines.contains("CALSCALE:GREGORIAN"))
        #expect(utcLines.contains("METHOD:REQUEST"))
        #expect(utcLines.contains("UID:utc-1"))
        #expect(utcLines.contains("DTSTAMP:20270115T080000Z"))
        #expect(utcLines.contains("DTSTART:20270520T143000Z"))
        #expect(utcLines.contains("DTEND:20270520T151500Z"))
        #expect(utcLines.contains("END:VCALENDAR"))

        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let tzStart = Self.makeInviteTestDate(year: 2027, month: 6, day: 1, hour: 10, minute: 0, timeZone: shanghai)
        let tzDraft = CalendarInviteDraft(
            summary: "Shanghai Review",
            isAllDay: false,
            startDate: tzStart,
            duration: .min90,
            timeZoneId: "Asia/Shanghai",
            recurrence: .none,
            reminder: .none
        )
        let tzIcs = try ComposeCalendarInviteEngine.buildIcs(draft: tzDraft, now: now, uid: "tz-1")
        let tzLines = ComposeCalendarInviteEngine.unfoldIcsLines(tzIcs)
        #expect(tzLines.contains("DTSTART;TZID=Asia/Shanghai:20270601T100000"))
        #expect(tzLines.contains("DTEND;TZID=Asia/Shanghai:20270601T113000"))

        let dec31 = Self.makeInviteTestDate(year: 2027, month: 12, day: 31, hour: 15, minute: 0, timeZone: shanghai)
        let allDayDraft = CalendarInviteDraft(
            summary: "Year End Offsite",
            isAllDay: true,
            startDate: dec31,
            duration: .min60,
            timeZoneId: "Asia/Shanghai",
            recurrence: .none,
            reminder: .none
        )
        let allDayIcs = try ComposeCalendarInviteEngine.buildIcs(draft: allDayDraft, now: now, uid: "allday-1")
        let allDayLines = ComposeCalendarInviteEngine.unfoldIcsLines(allDayIcs)
        #expect(allDayLines.contains("DTSTART;VALUE=DATE:20271231"))
        #expect(allDayLines.contains("DTEND;VALUE=DATE:20280101"))
    }

    @Test("Emits RRULE and VALARM triggers for recurrence and reminder presets")
    func emitsRruleAndValarm() throws {
        let start = Self.makeInviteTestDate(year: 2027, month: 4, day: 1, hour: 10, minute: 0)
        let expectedRules: [(CalendarInviteRecurrence, String?)] = [
            (.none, nil),
            (.daily, "RRULE:FREQ=DAILY"),
            (.weekly, "RRULE:FREQ=WEEKLY"),
            (.biweekly, "RRULE:INTERVAL=2;FREQ=WEEKLY"),
            (.monthly, "RRULE:FREQ=MONTHLY"),
        ]

        for (recurrence, expectedLine) in expectedRules {
            let draft = CalendarInviteDraft(
                summary: "Cadence",
                startDate: start,
                timeZoneId: "UTC",
                recurrence: recurrence,
                reminder: .min15
            )
            let lines = ComposeCalendarInviteEngine.unfoldIcsLines(
                try ComposeCalendarInviteEngine.buildIcs(draft: draft, now: start, uid: "rrule-\(recurrence.rawValue)")
            )
            if let expectedLine {
                #expect(lines.contains(expectedLine))
            } else {
                #expect(!lines.contains(where: { $0.hasPrefix("RRULE:") }))
            }
            #expect(lines.contains("BEGIN:VALARM"))
            #expect(lines.contains("ACTION:DISPLAY"))
            #expect(lines.contains("TRIGGER:-PT15M"))
            #expect(lines.contains("END:VALARM"))
        }

        let noAlarmDraft = CalendarInviteDraft(
            summary: "Silent Event",
            startDate: start,
            timeZoneId: "UTC",
            recurrence: .none,
            reminder: .none
        )
        let noAlarmLines = ComposeCalendarInviteEngine.unfoldIcsLines(
            try ComposeCalendarInviteEngine.buildIcs(draft: noAlarmDraft, now: start, uid: "no-alarm")
        )
        #expect(!noAlarmLines.contains("BEGIN:VALARM"))
        #expect(!noAlarmLines.contains(where: { $0.hasPrefix("TRIGGER:") }))
    }

    @Test("Validates meeting URL schemes and rejects javascript/data/file URLs")
    func validatesMeetingUrlSchemes() throws {
        #expect(ComposeCalendarInviteEngine.validatedMeetingUrl("https://meet.example.com/abc") != nil)
        #expect(ComposeCalendarInviteEngine.validatedMeetingUrl("http://localhost:8080/room") != nil)
        #expect(ComposeCalendarInviteEngine.validatedMeetingUrl("javascript:alert(1)") == nil)
        #expect(ComposeCalendarInviteEngine.validatedMeetingUrl("data:text/html,<script>alert(1)</script>") == nil)
        #expect(ComposeCalendarInviteEngine.validatedMeetingUrl("file:///etc/passwd") == nil)
        #expect(ComposeCalendarInviteEngine.validatedMeetingUrl("https://") == nil)

        let now = Self.makeInviteTestDate(year: 2027, month: 2, day: 1, hour: 9, minute: 0)
        let unsafeDraft = CalendarInviteDraft(
            summary: "Security Review",
            startDate: now,
            timeZoneId: "UTC",
            meetingUrl: "javascript:alert(1)"
        )
        let unsafeLines = ComposeCalendarInviteEngine.unfoldIcsLines(
            try ComposeCalendarInviteEngine.buildIcs(draft: unsafeDraft, now: now, uid: "url-unsafe")
        )
        #expect(!unsafeLines.contains(where: { $0.hasPrefix("URL:") }))

        let safeDraft = CalendarInviteDraft(
            summary: "Security Review",
            startDate: now,
            timeZoneId: "UTC",
            meetingUrl: "https://meet.plume.example/sec-1"
        )
        let safeLines = ComposeCalendarInviteEngine.unfoldIcsLines(
            try ComposeCalendarInviteEngine.buildIcs(draft: safeDraft, now: now, uid: "url-safe")
        )
        #expect(safeLines.contains("URL:https://meet.plume.example/sec-1"))
    }

    @Test("Throws emptySummary when summary is blank")
    func throwsOnEmptySummary() {
        let draft = CalendarInviteDraft(summary: "   \n\t  ")
        #expect(throws: CalendarInviteValidationError.emptySummary) {
            _ = try ComposeCalendarInviteEngine.buildIcs(draft: draft)
        }
    }

    @Test("Extracts and deduplicates RFC 5322 To/Cc attendees and strips reply prefixes")
    func extractsAttendeesAndStripsPrefixes() throws {
        let attendees = ComposeCalendarInviteEngine.extractAttendees(
            fromTo: "\"Alice Lin\" <Alice@Acme.com>, bob@acme.com",
            cc: "ALICE@acme.com, Sarah Wu <sarah@studio.example>, invalid-address"
        )
        #expect(attendees.count == 3)
        #expect(attendees.map(\.email) == ["alice@acme.com", "bob@acme.com", "sarah@studio.example"])
        #expect(attendees[0].name == "Alice Lin")
        #expect(attendees[1].name == nil)
        #expect(attendees[2].name == "Sarah Wu")

        let now = Self.makeInviteTestDate(year: 2027, month: 2, day: 1, hour: 9, minute: 0)
        let draft = CalendarInviteDraft(
            summary: "Design Sync",
            startDate: now,
            timeZoneId: "UTC",
            attendees: [
                CalendarInviteAttendee(email: "Alice@Acme.com", name: "Alice"),
                CalendarInviteAttendee(email: "alice@acme.com", name: "Duplicate"),
            ]
        )
        let lines = ComposeCalendarInviteEngine.unfoldIcsLines(
            try ComposeCalendarInviteEngine.buildIcs(draft: draft, now: now, uid: "dedup-1")
        )
        let attendeeLines = lines.filter { $0.hasPrefix("ATTENDEE") }
        #expect(attendeeLines.count == 1)
        #expect(attendeeLines[0] == "ATTENDEE;CN=\"Alice\";RSVP=TRUE;PARTSTAT=NEEDS-ACTION;ROLE=REQ-PARTICIPANT:mailto:alice@acme.com")

        #expect(ComposeCalendarInviteEngine.stripReplyPrefixes(from: "Re: Fwd: 回复：Q2 Planning") == "Q2 Planning")
        #expect(ComposeCalendarInviteEngine.stripReplyPrefixes(from: "RE[2]: FW: Design Review") == "Design Review")
    }

    @Test("Prefills from compose state and seeds demo draft when compose draft is empty")
    func prefillsFromComposeAndSeedsDemoDraft() {
        let prefs = CalendarInvitePreferences(
            defaultDuration: .min60,
            defaultReminder: .min30,
            defaultTimeZoneId: "Asia/Shanghai"
        )
        let filled = ComposeCalendarInviteEngine.prefillDraft(
            subject: "Re: Fwd: Board Review",
            to: "ceo@acme.com",
            cc: "cfo@acme.com",
            organizerName: "Ming",
            organizerEmail: "ming@plume.example",
            preferences: prefs,
            isDemoMode: true,
            localeCode: "en"
        )
        #expect(filled.summary == "Board Review")
        #expect(filled.duration == .min60)
        #expect(filled.reminder == .min30)
        #expect(filled.timeZoneId == "Asia/Shanghai")
        #expect(filled.attendees.map(\.email) == ["ceo@acme.com", "cfo@acme.com"])
        #expect(filled.organizerEmail == "ming@plume.example")

        let demoSeeded = ComposeCalendarInviteEngine.prefillDraft(
            subject: "",
            to: "",
            cc: "",
            organizerName: "陈明",
            organizerEmail: "ming.chen@plume.example",
            preferences: prefs,
            isDemoMode: true,
            localeCode: "zh-Hans"
        )
        #expect(!demoSeeded.summary.isEmpty)
        #expect(!demoSeeded.attendees.isEmpty)
        #expect(!demoSeeded.meetingUrl.isEmpty)
    }

    @Test("Sanitizes attachment filenames against path traversal and illegal characters")
    func sanitizesFilenames() {
        #expect(ComposeCalendarInviteEngine.sanitizeFilename(for: "Q2 Roadmap Sync!") == "Q2-Roadmap-Sync.ics")
        #expect(ComposeCalendarInviteEngine.sanitizeFilename(for: "../../etc/passwd:evil*?") == "etc-passwd-evil.ics")
        #expect(ComposeCalendarInviteEngine.sanitizeFilename(for: "   ---   ") == "meeting-invite.ics")
        #expect(ComposeCalendarInviteEngine.sanitizeFilename(for: "产品评审会 / Room B") == "产品评审会-Room-B.ics")
        let longName = ComposeCalendarInviteEngine.sanitizeFilename(for: String(repeating: "A", count: 120))
        #expect(longName.hasSuffix(".ics"))
        #expect(longName.count <= 68)
    }

    @Test("Formats bilingual Plain Text and Markdown body summaries and inserts cleanly")
    func formatsBilingualBodySummaries() {
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let start = Self.makeInviteTestDate(year: 2027, month: 5, day: 12, hour: 14, minute: 0, timeZone: shanghai)
        let draft = CalendarInviteDraft(
            summary: "Architecture Sync",
            isAllDay: false,
            startDate: start,
            duration: .min30,
            timeZoneId: "Asia/Shanghai",
            recurrence: .weekly,
            reminder: .min15,
            location: "Room 4B",
            meetingUrl: "https://meet.plume.example/arch",
            notes: "Review API contracts",
            attendees: [CalendarInviteAttendee(email: "alex@acme.com", name: "Alex")]
        )

        let mdEn = ComposeCalendarInviteEngine.formatBodySummary(draft: draft, localeCode: "en", isMarkdown: true)
        #expect(mdEn.contains("### Architecture Sync"))
        #expect(mdEn.contains("- **When: **"))
        #expect(mdEn.contains("14:00–14:30"))
        #expect(mdEn.contains("- **Location: **Room 4B"))
        #expect(mdEn.contains("https://meet.plume.example/arch"))
        #expect(mdEn.contains("_A .ics calendar invite is attached._"))

        let plainZh = ComposeCalendarInviteEngine.formatBodySummary(draft: draft, localeCode: "zh-Hans", isMarkdown: false)
        #expect(plainZh.contains("Architecture Sync"))
        #expect(plainZh.contains("• 时间："))
        #expect(plainZh.contains("• 重复：每周"))
        #expect(plainZh.contains("• 地点：Room 4B"))
        #expect(plainZh.contains("随信附带 .ics 日历邀请文件。"))

        let appended = ComposeCalendarInviteEngine.insertSummaryBlock(mdEn, into: "Hi team,")
        #expect(appended.hasPrefix("Hi team,"))
        #expect(appended.contains("### Architecture Sync"))
    }

    @Test("Preferences store persists in UserDefaults and stays isolated in demo mode")
    func preferencesStorePersistenceAndDemoIsolation() {
        let suiteName = "plume.test.calendarInvite.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let normalStore = ComposeCalendarInvitePreferencesStore(
            userDefaults: defaults,
            isDemoMode: false,
            commandLineArguments: []
        )
        let customPrefs = CalendarInvitePreferences(
            defaultDuration: .min60,
            defaultReminder: .min30,
            defaultTimeZoneId: "Asia/Tokyo"
        )
        normalStore.savePreferences(customPrefs)

        let reloadedStore = ComposeCalendarInvitePreferencesStore(
            userDefaults: defaults,
            isDemoMode: false,
            commandLineArguments: []
        )
        #expect(reloadedStore.loadPreferences() == customPrefs)

        let demoStore = ComposeCalendarInvitePreferencesStore(
            userDefaults: defaults,
            isDemoMode: true,
            commandLineArguments: []
        )
        #expect(demoStore.loadPreferences() == CalendarInvitePreferences())
        let demoEdited = CalendarInvitePreferences(
            defaultDuration: .min90,
            defaultReminder: .hour1,
            defaultTimeZoneId: "UTC"
        )
        demoStore.savePreferences(demoEdited)
        #expect(demoStore.loadPreferences() == demoEdited)
        #expect(reloadedStore.loadPreferences() == customPrefs)
    }

    @Test("ComposeCalendarInviteL10n has 100% EN and ZH-Hans key and placeholder parity")
    func l10nHasExactKeyAndPlaceholderParity() {
        let enKeys = Set(ComposeCalendarInviteL10n.enTable.keys)
        let zhKeys = Set(ComposeCalendarInviteL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let en = ComposeCalendarInviteL10n.enTable[key] ?? ""
            let zh = ComposeCalendarInviteL10n.zhHansTable[key] ?? ""
            #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(Self.placeholderTokens(in: en) == Self.placeholderTokens(in: zh))
        }
    }
}
