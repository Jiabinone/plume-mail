import Foundation
import Testing
import PlumeModels
import PlumeAppCore

// MARK: - CalendarInvite & CalendarAttendee Decoding Tests

@Test func calendarInviteDecodesSnakeCaseDefensiveDefaultsAndUnknownRsvp() throws {
    let fullJson = """
    {
      "uid": "evt-2026-001@acme.dev",
      "summary": "Q2 设计评审",
      "description": "讨论 Atelier 视觉定稿与动效节奏",
      "location": "上海总部 12F",
      "conference_url": "https://meet.google.com/abc-defg-hij",
      "organizer_name": "林知遥",
      "organizer_email": "lin@acme.dev",
      "attendees": [
        {
          "name": "陈默",
          "email": "chen@acme.dev",
          "status": "accepted",
          "role": "REQ-PARTICIPANT"
        },
        {
          "name": "Mystery",
          "email": "mystery@acme.dev",
          "status": "future_vendor_status"
        }
      ],
      "start_raw": "20260515T140000",
      "end_raw": "20260515T153000",
      "start_ts": 1778824800,
      "end_ts": 1778830200,
      "timezone": "Asia/Shanghai",
      "is_all_day": false,
      "method": "REQUEST",
      "status": "CONFIRMED",
      "rrule": "FREQ=WEEKLY;BYDAY=FR",
      "sequence": 3,
      "raw_ics": "BEGIN:VCALENDAR\\r\\nEND:VCALENDAR"
    }
    """.data(using: .utf8)!

    let decoded = try JSONDecoder().decode(CalendarInvite.self, from: fullJson)
    #expect(decoded.uid == "evt-2026-001@acme.dev")
    #expect(decoded.id == "evt-2026-001@acme.dev|20260515T140000")
    #expect(decoded.summary == "Q2 设计评审")
    #expect(decoded.description == "讨论 Atelier 视觉定稿与动效节奏")
    #expect(decoded.location == "上海总部 12F")
    #expect(decoded.conferenceUrl == "https://meet.google.com/abc-defg-hij")
    #expect(decoded.organizerName == "林知遥")
    #expect(decoded.organizerEmail == "lin@acme.dev")
    #expect(decoded.attendees.count == 2)
    #expect(decoded.attendees[0].status == .accepted)
    #expect(decoded.attendees[0].id == "chen@acme.dev")
    #expect(decoded.attendees[1].status == .unknown)
    #expect(decoded.startRaw == "20260515T140000")
    #expect(decoded.endRaw == "20260515T153000")
    #expect(decoded.startTs == 1_778_824_800)
    #expect(decoded.endTs == 1_778_830_200)
    #expect(decoded.timezone == "Asia/Shanghai")
    #expect(decoded.isAllDay == false)
    #expect(decoded.method == "REQUEST")
    #expect(decoded.status == "CONFIRMED")
    #expect(decoded.rrule == "FREQ=WEEKLY;BYDAY=FR")
    #expect(decoded.sequence == 3)

    // Round-trip verifies snake_case encoding keys
    let encoded = try JSONEncoder().encode(decoded)
    let obj = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    #expect(obj["conference_url"] as? String == "https://meet.google.com/abc-defg-hij")
    #expect(obj["organizer_email"] as? String == "lin@acme.dev")
    #expect(obj["start_raw"] as? String == "20260515T140000")
    #expect(obj["is_all_day"] as? Bool == false)

    // Defensive defaults on minimal JSON
    let minimal = try JSONDecoder().decode(CalendarInvite.self, from: Data("{}".utf8))
    #expect(minimal.uid == "")
    #expect(minimal.summary == "")
    #expect(minimal.attendees.isEmpty)
    #expect(minimal.isAllDay == false)
    #expect(minimal.rawIcs == "")
}

// MARK: - CalendarInviteHelper Security & Formatting Tests

@Test func safeFilenameStripsTraversalAndControlChars() {
    #expect(CalendarInviteHelper.safeFilename(summary: "../etc/passwd") == "etc passwd.ics")
    #expect(CalendarInviteHelper.safeFilename(summary: "Q2: Review / Final\\v2\r\n\0") == "Q2 Review Final v2.ics")
    #expect(CalendarInviteHelper.safeFilename(summary: "   ...   ") == "event.ics")
    #expect(CalendarInviteHelper.safeFilename(summary: "..") == "event.ics")
    #expect(CalendarInviteHelper.safeFilename(summary: "Team Sync.ics") == "Team Sync.ics")

    let longTitle = String(repeating: "A", count: 140)
    let safeLong = CalendarInviteHelper.safeFilename(summary: longTitle)
    #expect(safeLong.hasSuffix(".ics"))
    #expect(safeLong.count <= 84)
}

@Test func safeConferenceURLAllowsOnlyHttpAndHttps() {
    let httpsInvite = CalendarInvite(conferenceUrl: "https://zoom.us/j/123456789")
    #expect(CalendarInviteHelper.safeConferenceURL(from: httpsInvite)?.absoluteString == "https://zoom.us/j/123456789")

    let httpInvite = CalendarInvite(conferenceUrl: "http://meet.internal.example/room1")
    #expect(CalendarInviteHelper.safeConferenceURL(from: httpInvite)?.host == "meet.internal.example")

    for bad in [
        "javascript:alert(1)",
        "data:text/html,<script>alert(1)</script>",
        "file:///etc/passwd",
        "mailto:test@example.com",
        "https://",
        "",
    ] {
        let invite = CalendarInvite(conferenceUrl: bad)
        #expect(CalendarInviteHelper.safeConferenceURL(from: invite) == nil)
    }
}

@Test func dateTilePartsAndFormattedTimeRangeHandleTimedAndAllDayEvents() {
    // 2026-05-15 06:00:00 UTC == 2026-05-15 14:00:00 Asia/Shanghai
    let startTs: Int64 = 1_778_824_800
    let endTs: Int64 = startTs + 5400

    let timedInvite = CalendarInvite(
        uid: "timed-1",
        summary: "Design Sync",
        startRaw: "20260515T140000",
        endRaw: "20260515T153000",
        startTs: startTs,
        endTs: endTs,
        timezone: "Asia/Shanghai",
        isAllDay: false
    )

    let enLocale = Locale(identifier: "en_US")
    let zhLocale = Locale(identifier: "zh_Hans")
    let shanghaiTZ = TimeZone(identifier: "Asia/Shanghai")!

    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = shanghaiTZ
    let tile = CalendarInviteHelper.dateTileParts(for: timedInvite, locale: enLocale, calendar: gregorian)
    #expect(tile.day == "15")
    #expect(!tile.month.isEmpty)

    let formattedTimed = CalendarInviteHelper.formattedTimeRange(
        for: timedInvite,
        locale: enLocale,
        timeZone: shanghaiTZ
    )
    #expect(formattedTimed.contains("–"))
    #expect(formattedTimed.contains("2026"))

    // All-day event: 2026-07-04 00:00:00 UTC -> 2026-07-05 00:00:00 UTC (single day)
    let allDayStart: Int64 = 1_783_123_200
    let allDayInvite = CalendarInvite(
        uid: "allday-1",
        summary: "Holiday",
        startRaw: "20260704",
        endRaw: "20260705",
        startTs: allDayStart,
        endTs: allDayStart + 86_400,
        isAllDay: true
    )

    let allDayEn = CalendarInviteHelper.formattedTimeRange(for: allDayInvite, locale: enLocale)
    #expect(allDayEn.contains("All day"))
    let allDayZh = CalendarInviteHelper.formattedTimeRange(for: allDayInvite, locale: zhLocale)
    #expect(allDayZh.contains("全天"))
}

@Test func recurrenceSummaryKeyMapsStandardFrequencies() {
    #expect(CalendarInviteHelper.recurrenceSummaryKey(for: "FREQ=DAILY;INTERVAL=1") == "daily")
    #expect(CalendarInviteHelper.recurrenceSummaryKey(for: "FREQ=WEEKLY;BYDAY=MO,WE") == "weekly")
    #expect(CalendarInviteHelper.recurrenceSummaryKey(for: "freq=monthly;bymonthday=15") == "monthly")
    #expect(CalendarInviteHelper.recurrenceSummaryKey(for: "FREQ=YEARLY") == "yearly")
    #expect(CalendarInviteHelper.recurrenceSummaryKey(for: "FREQ=HOURLY") == nil)
    #expect(CalendarInviteHelper.recurrenceSummaryKey(for: nil) == nil)
}

@Test func rsvpReplySubjectBodyAndIcsSanitizeCrlfAndLocalize() {
    let invite = CalendarInvite(
        uid: "evt-rsvp-1\r\nX-BAD:1",
        summary: "Sprint Planning\r\nBcc: evil@example.com",
        organizerName: "Alice \"Lead\"",
        organizerEmail: "alice@acme.dev",
        startRaw: "20260515T140000",
        endRaw: "20260515T150000",
        startTs: 1_778_824_800,
        endTs: 1_778_828_400,
        timezone: "Asia/Shanghai",
        isAllDay: false,
        sequence: 2
    )

    let enSubject = CalendarInviteHelper.rsvpReplySubject(for: invite, status: .accepted, localeCode: "en")
    #expect(enSubject == "Accepted: Sprint PlanningBcc: evil@example.com")
    #expect(!enSubject.contains("\r"))
    #expect(!enSubject.contains("\n"))

    let zhSubject = CalendarInviteHelper.rsvpReplySubject(for: invite, status: .declined, localeCode: "zh-Hans")
    #expect(zhSubject.hasPrefix("已谢绝: "))
    #expect(!zhSubject.contains("\n"))

    let enBody = CalendarInviteHelper.rsvpReplyBody(
        for: invite,
        status: .tentative,
        senderName: "Bob",
        localeCode: "en"
    )
    #expect(enBody.contains("tentatively accepted"))
    #expect(enBody.contains("Bob"))

    let zhBody = CalendarInviteHelper.rsvpReplyBody(
        for: invite,
        status: .accepted,
        senderName: "林知遥",
        localeCode: "zh-Hans"
    )
    #expect(zhBody.contains("已接受"))
    #expect(zhBody.contains("林知遥"))

    let ics = CalendarInviteHelper.buildClientRsvpICS(
        invite: invite,
        attendeeEmail: "bob@acme.dev\r\nX-INJECT:yes",
        attendeeName: "Bob \"Dev\"",
        status: .accepted
    )
    #expect(ics.contains("METHOD:REPLY\r\n"))
    #expect(ics.contains("UID:evt-rsvp-1X-BAD:1\r\n"))
    #expect(ics.contains("DTSTART;TZID=\"Asia/Shanghai\":20260515T140000\r\n"))
    #expect(ics.contains("ATTENDEE;CN=\"Bob 'Dev'\";PARTSTAT=ACCEPTED:mailto:bob@acme.devX-INJECT:yes\r\n"))
    #expect(ics.contains("SEQUENCE:2\r\n"))
    #expect(ics.hasSuffix("\r\n"))

    let stripped = ics.replacingOccurrences(of: "\r\n", with: "")
    #expect(!stripped.contains("\r"))
    #expect(!stripped.contains("\n"))
}

@Test func safeConferenceURLRejectsUserinfoSpoofing() {
    for spoofed in [
        "https://zoom.us@evil.example/j/123",
        "https://user:pass@meet.google.com/abc-defg-hij",
        "http://teams.microsoft.com@attacker.test/meet",
    ] {
        let invite = CalendarInvite(conferenceUrl: spoofed)
        #expect(CalendarInviteHelper.safeConferenceURL(from: invite) == nil)
    }
}

@Test func dateResolutionFallsBackToStartRawAndEndRawWithSystemAndWindowsTimeZones() {
    let enLocale = Locale(identifier: "en_US")

    // IANA timezone not hardcoded on Rust side: America/Toronto, with startTs/endTs == nil
    let torontoInvite = CalendarInvite(
        uid: "toronto-1",
        summary: "Toronto Sync",
        startRaw: "20260515T093000",
        endRaw: "20260515T103000",
        startTs: nil,
        endTs: nil,
        timezone: "America/Toronto",
        isAllDay: false
    )
    let torontoTile = CalendarInviteHelper.dateTileParts(for: torontoInvite, locale: enLocale)
    #expect(torontoTile.day == "15")
    #expect(torontoTile.month != "--")
    let torontoRange = CalendarInviteHelper.formattedTimeRange(for: torontoInvite, locale: enLocale)
    #expect(torontoRange.contains("–"))
    #expect(torontoRange.contains("2026"))
    #expect(!torontoRange.contains("20260515T093000"))

    // Windows TZID mapping: Pacific Standard Time -> America/Los_Angeles
    let windowsInvite = CalendarInvite(
        uid: "win-1",
        summary: "Pacific Review",
        startRaw: "20260620T100000",
        endRaw: "20260620T110000",
        startTs: nil,
        endTs: nil,
        timezone: "Pacific Standard Time",
        isAllDay: false
    )
    let windowsTile = CalendarInviteHelper.dateTileParts(for: windowsInvite, locale: enLocale)
    #expect(windowsTile.day == "20")
    let windowsRange = CalendarInviteHelper.formattedTimeRange(for: windowsInvite, locale: enLocale)
    #expect(windowsRange.contains("–"))
    #expect(windowsRange.contains("2026"))

    // Floating timestamp (no Z, no timezone) falls back to TimeZone.current
    let floatingInvite = CalendarInvite(
        uid: "float-1",
        summary: "Floating Standup",
        startRaw: "20260812T080000",
        endRaw: "20260812T083000",
        startTs: nil,
        endTs: nil,
        timezone: nil,
        isAllDay: false
    )
    let floatingTile = CalendarInviteHelper.dateTileParts(for: floatingInvite, locale: enLocale)
    #expect(floatingTile.day == "12")
    let floatingRange = CalendarInviteHelper.formattedTimeRange(for: floatingInvite, locale: enLocale)
    #expect(floatingRange.contains("–"))
    #expect(floatingRange.contains("2026"))
}

@Test func buildClientRsvpICSQuotesAndSanitizesTzid() {
    let invite = CalendarInvite(
        uid: "evt-tzid-1",
        summary: "TZID Test",
        startRaw: "20260515T140000",
        endRaw: "20260515T150000",
        timezone: "America/Toronto\";X-INJECT:1\r\n\0",
        isAllDay: false
    )
    let ics = CalendarInviteHelper.buildClientRsvpICS(
        invite: invite,
        attendeeEmail: "bob@acme.dev",
        attendeeName: nil,
        status: .accepted
    )
    #expect(ics.contains("DTSTART;TZID=\"America/TorontoX-INJECT1\":20260515T140000\r\n"))
    #expect(ics.contains("DTEND;TZID=\"America/TorontoX-INJECT1\":20260515T150000\r\n"))
}

@Test func singleSafeEmailRejectsSmugglingAndNormalizesMailto() {
    #expect(CalendarInviteHelper.singleSafeEmail("alice@acme.dev") == "alice@acme.dev")
    #expect(CalendarInviteHelper.singleSafeEmail("mailto:alice@acme.dev") == "alice@acme.dev")
    #expect(CalendarInviteHelper.singleSafeEmail("  MAILTO:alice@acme.dev  ") == "alice@acme.dev")

    for bad in [
        nil,
        "",
        "   ",
        "alice@acme.dev, bob@evil.com",
        "alice@acme.dev;bob@evil.com",
        "mailto:alice@acme.dev?bcc=evil@attacker.com",
        "alice @acme.dev",
        "<alice@acme.dev>",
        "alice@acme.dev\r\nBcc: evil@attacker.com",
        "alice@acme.dev\0",
        "@acme.dev",
        "alice@",
        "not-an-email",
        "a@b@c.com",
    ] as [String?] {
        #expect(CalendarInviteHelper.singleSafeEmail(bad) == nil)
    }
}

@Test func calendarInviteIdDistinguishesRecurringExceptionsWithSameUid() {
    let first = CalendarInvite(uid: "recurring-series@acme.dev", summary: "Weekly Sync", startRaw: "20260515T140000Z")
    let second = CalendarInvite(uid: "recurring-series@acme.dev", summary: "Weekly Sync", startRaw: "20260522T140000Z")
    #expect(first.id != second.id)
    #expect(first.id == "recurring-series@acme.dev|20260515T140000Z")
    #expect(second.id == "recurring-series@acme.dev|20260522T140000Z")
}
