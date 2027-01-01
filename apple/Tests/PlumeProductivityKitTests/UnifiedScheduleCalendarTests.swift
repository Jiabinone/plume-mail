import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func unifiedScheduleL10nParityAndPlaceholders() {
    let enKeys = Set(UnifiedScheduleCalendarL10n.enTable.keys)
    let zhKeys = Set(UnifiedScheduleCalendarL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(UnifiedScheduleCalendarL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = UnifiedScheduleCalendarL10n.string(key, localeCode: "en")
        let zh = UnifiedScheduleCalendarL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)

        let enIntCount = en.components(separatedBy: "%lld").count - 1
        let zhIntCount = zh.components(separatedBy: "%lld").count - 1
        #expect(enIntCount == zhIntCount)

        let enStrCount = en.components(separatedBy: "%@").count - 1
        let zhStrCount = zh.components(separatedBy: "%@").count - 1
        #expect(enStrCount == zhStrCount)
    }

    for kind in UnifiedScheduleKind.allCases {
        #expect(!kind.localizedTitle(localeCode: "en").isEmpty)
        #expect(!kind.localizedTitle(localeCode: "zh-Hans").isEmpty)
        #expect(!kind.systemImage.isEmpty)
    }

    for mode in UnifiedScheduleViewMode.allCases {
        #expect(!mode.localizedTitle(localeCode: "en").isEmpty)
        #expect(!mode.localizedTitle(localeCode: "zh-Hans").isEmpty)
        #expect(!mode.systemImage.isEmpty)
    }

    for tier in UnifiedScheduleDensityTier.allCases {
        #expect(!tier.localizedTitle(localeCode: "en").isEmpty)
        #expect(!tier.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }

    for section in UnifiedScheduleAgendaSection.allCases {
        #expect(!section.localizedTitle(localeCode: "en").isEmpty)
        #expect(!section.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}

@Test func unifiedScheduleDensityTierThresholds() {
    #expect(UnifiedScheduleDensityTier.from(eventCount: 0) == .free)
    #expect(UnifiedScheduleDensityTier.from(eventCount: 1) == .light)
    #expect(UnifiedScheduleDensityTier.from(eventCount: 3) == .light)
    #expect(UnifiedScheduleDensityTier.from(eventCount: 4) == .busy)
    #expect(UnifiedScheduleDensityTier.from(eventCount: 6) == .busy)
    #expect(UnifiedScheduleDensityTier.from(eventCount: 7) == .heavy)
    #expect(UnifiedScheduleDensityTier.from(eventCount: 12) == .heavy)
}

private func utcCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
    cal.firstWeekday = 2 // Monday
    return cal
}

private func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    var comps = DateComponents()
    comps.calendar = utcCalendar()
    comps.timeZone = TimeZone(secondsFromGMT: 0)
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    return comps.date!
}

@Test func recurringExpansionCoversAllSixCadencesAndBounds() {
    let start = utcDate(2026, 1, 26, 0, 0) // Monday 2026-01-26
    let end = utcDate(2026, 4, 5, 23, 59)

    let daily = RecurringSchedule(
        id: "r-daily", accountId: "work", title: "Daily Standup",
        cadence: .daily, hour: 9, minute: 0, tzOffsetMinutes: 0, enabled: true
    )
    let dailyOcc = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: daily, rangeStart: start, rangeEnd: utcDate(2026, 1, 30, 23, 59)
    )
    #expect(dailyOcc.count == 5)
    #expect(dailyOcc.first == Int64(utcDate(2026, 1, 26, 9, 0).timeIntervalSince1970))

    let weekdays = RecurringSchedule(
        id: "r-weekdays", accountId: "work", title: "Weekday Digest",
        cadence: .weekdays, hour: 8, minute: 30, tzOffsetMinutes: 0, enabled: true
    )
    // Mon Jan 26 .. Sun Feb 1 -> 5 weekdays (Mon-Fri)
    let weekdayOcc = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: weekdays, rangeStart: start, rangeEnd: utcDate(2026, 2, 1, 23, 59)
    )
    #expect(weekdayOcc.count == 5)

    let weekly = RecurringSchedule(
        id: "r-weekly", accountId: "work", title: "Wednesday Sync",
        cadence: .weekly, hour: 10, minute: 0, tzOffsetMinutes: 0, weekday: 3, enabled: true
    )
    let weeklyOcc = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: weekly, rangeStart: start, rangeEnd: utcDate(2026, 2, 15, 23, 59)
    )
    // Jan 28, Feb 4, Feb 11
    #expect(weeklyOcc.count == 3)
    #expect(weeklyOcc[0] == Int64(utcDate(2026, 1, 28, 10, 0).timeIntervalSince1970))

    let biweekly = RecurringSchedule(
        id: "r-biweekly", accountId: "work", title: "Biweekly Sprint",
        cadence: .biweekly, hour: 14, minute: 0, tzOffsetMinutes: 0, weekday: 1, enabled: true,
        nextRunTs: Int64(utcDate(2026, 2, 2, 14, 0).timeIntervalSince1970)
    )
    let biweeklyOcc = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: biweekly, rangeStart: start, rangeEnd: utcDate(2026, 3, 5, 23, 59)
    )
    // Anchored at nextRunTs Feb 2 -> Feb 2, Feb 16, Mar 2
    #expect(biweeklyOcc == [
        Int64(utcDate(2026, 2, 2, 14, 0).timeIntervalSince1970),
        Int64(utcDate(2026, 2, 16, 14, 0).timeIntervalSince1970),
        Int64(utcDate(2026, 3, 2, 14, 0).timeIntervalSince1970),
    ])

    let monthly31 = RecurringSchedule(
        id: "r-monthly", accountId: "work", title: "Month-ish Billing",
        cadence: .monthly, hour: 12, minute: 0, tzOffsetMinutes: 0, dayOfMonth: 31, enabled: true
    )
    let monthlyOcc = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: monthly31, rangeStart: start, rangeEnd: end
    )
    // Jan 31, Feb 28 (2026 non-leap), Mar 31
    #expect(monthlyOcc == [
        Int64(utcDate(2026, 1, 31, 12, 0).timeIntervalSince1970),
        Int64(utcDate(2026, 2, 28, 12, 0).timeIntervalSince1970),
        Int64(utcDate(2026, 3, 31, 12, 0).timeIntervalSince1970),
    ])

    let eom = RecurringSchedule(
        id: "r-eom", accountId: "work", title: "EOM Close",
        cadence: .lastDayOfMonth, hour: 18, minute: 0, tzOffsetMinutes: 0, enabled: true
    )
    let eomOcc = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: eom, rangeStart: start, rangeEnd: end
    )
    #expect(eomOcc == [
        Int64(utcDate(2026, 1, 31, 18, 0).timeIntervalSince1970),
        Int64(utcDate(2026, 2, 28, 18, 0).timeIntervalSince1970),
        Int64(utcDate(2026, 3, 31, 18, 0).timeIntervalSince1970),
    ])

    // Disabled schedule produces no occurrences
    var disabled = daily
    disabled.enabled = false
    #expect(UnifiedScheduleCalendarEngine.expandRecurringOccurrences(schedule: disabled, rangeStart: start, rangeEnd: end).isEmpty)

    // endAtTs truncates occurrences
    var bounded = daily
    bounded.endAtTs = Int64(utcDate(2026, 1, 27, 23, 59).timeIntervalSince1970)
    #expect(UnifiedScheduleCalendarEngine.expandRecurringOccurrences(schedule: bounded, rangeStart: start, rangeEnd: end).count == 2)

    // Safe cap at 64 instances even over a 365-day window
    let yearEnd = utcDate(2027, 1, 26, 23, 59)
    let capped = UnifiedScheduleCalendarEngine.expandRecurringOccurrences(
        schedule: daily, rangeStart: start, rangeEnd: yearEnd, maxInstances: 200
    )
    #expect(capped.count == 64)
}

@Test func aggregatesFiveSourcesDeduplicatesAndDetectsOverdueAndConflicts() {
    let cal = utcCalendar()
    let now = utcDate(2026, 3, 10, 12, 0)
    let nowTs = Int64(now.timeIntervalSince1970)
    let rangeStart = utcDate(2026, 3, 9, 0, 0)
    let rangeEnd = utcDate(2026, 3, 16, 23, 59)

    let meeting1 = MeetingAgendaItem(
        id: "mtg-1",
        sourceMessageId: "msg-mtg-1",
        accountId: "work",
        title: "Design Review",
        organizer: "Alice",
        startDate: utcDate(2026, 3, 10, 14, 0),
        endDate: utcDate(2026, 3, 10, 15, 0),
        platform: .zoom,
        verifiedJoinUrl: URL(string: "https://zoom.us/j/1234567890"),
        rsvpState: .accepted
    )
    let meeting2 = MeetingAgendaItem(
        id: "mtg-2",
        sourceMessageId: "msg-mtg-2",
        accountId: "personal",
        title: "Partner Sync",
        organizer: "Bob",
        startDate: utcDate(2026, 3, 10, 14, 30),
        endDate: utcDate(2026, 3, 10, 15, 30),
        platform: .googleMeet,
        verifiedJoinUrl: URL(string: "https://meet.google.com/abc-defg-hij"),
        rsvpState: .pending
    )
    let dismissedMeeting = MeetingAgendaItem(
        id: "mtg-dismissed",
        sourceMessageId: "msg-mtg-3",
        accountId: "work",
        title: "Hidden Meeting",
        startDate: utcDate(2026, 3, 10, 14, 30),
        endDate: utcDate(2026, 3, 10, 15, 30),
        isDismissed: true
    )

    let scheduledOutbox = OutboxItem(
        id: "outbox-1",
        idempotencyKey: "idem-1",
        accountId: "work",
        subject: "Q2 Proposal Deck",
        to: [EmailAddress(name: "Carol", address: "carol@partner.com")],
        status: .scheduled,
        undoUntilTs: nil,
        sendAtTs: Int64(utcDate(2026, 3, 11, 9, 0).timeIntervalSince1970),
        attempts: 0,
        lastError: nil,
        createdAtTs: nowTs - 600,
        updatedAtTs: nowTs - 600
    )
    let sentOutbox = OutboxItem(
        id: "outbox-sent",
        idempotencyKey: "idem-2",
        accountId: "work",
        subject: "Already Sent",
        to: [EmailAddress(name: nil, address: "x@y.com")],
        status: .sent,
        undoUntilTs: nil,
        sendAtTs: nowTs - 3600,
        attempts: 1,
        lastError: nil,
        createdAtTs: nowTs - 7200,
        updatedAtTs: nowTs - 3600
    )

    let recurring = RecurringSchedule(
        id: "rec-weekly",
        accountId: "work",
        title: "Weekly Ops Report",
        to: [EmailAddress(name: "Ops", address: "ops@company.com")],
        subject: "Weekly Ops Status",
        cadence: .weekly,
        hour: 16,
        minute: 0,
        tzOffsetMinutes: 0,
        weekday: 3, // Wednesday 2026-03-11
        enabled: true
    )

    let snoozedMsg = MessageSummary(
        id: "msg-snooze",
        accountId: "personal",
        folderPath: "INBOX",
        uid: 10,
        threadId: "t-snooze",
        subject: "Hotel Booking Confirmation",
        from: EmailAddress(name: "Travel Desk", address: "travel@hotel.example"),
        to: [EmailAddress(name: nil, address: "me@example.com")],
        dateTs: nowTs - 86_400,
        snippet: "Check-in tomorrow",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        snoozeUntilTs: Int64(utcDate(2026, 3, 10, 17, 0).timeIntervalSince1970)
    )
    let overdueFollowUpMsg = MessageSummary(
        id: "msg-followup",
        accountId: "work",
        folderPath: "Sent",
        uid: 11,
        threadId: "t-followup",
        subject: "Contract Signature Follow-Up",
        from: EmailAddress(name: "Legal", address: "legal@vendor.com"),
        to: [EmailAddress(name: nil, address: "me@company.com")],
        dateTs: nowTs - 172_800,
        snippet: "Please countersign",
        isRead: true,
        isStarred: true,
        isDraft: false,
        hasAttachments: false,
        needsReply: true,
        followUpAtTs: Int64(utcDate(2026, 3, 9, 15, 0).timeIntervalSince1970)
    )

    let events = UnifiedScheduleCalendarEngine.buildEvents(
        meetings: [meeting1, meeting2, dismissedMeeting],
        outboxItems: [scheduledOutbox, scheduledOutbox, sentOutbox],
        recurringSchedules: [recurring],
        messages: [snoozedMsg, overdueFollowUpMsg, snoozedMsg],
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        now: now,
        localeCode: "en",
        calendar: cal
    )

    // 2 meetings + 1 scheduled + 1 recurring (2026-03-11) + 1 snooze + 1 followUp = 6 unique events
    #expect(events.count == 6)
    let kinds = Set(events.map(\.kind))
    #expect(kinds == Set(UnifiedScheduleKind.allCases))

    let conflicts = events.filter(\.isConflict)
    #expect(conflicts.count == 2)

    let overdue = events.filter(\.isOverdue)
    #expect(overdue.map(\.messageId) == ["msg-followup"])

    // Sorted chronologically
    for i in 1..<events.count {
        #expect(events[i - 1].timestampTs <= events[i].timestampTs)
    }
}

@Test func buildsMonthGridWeekDaysFiltersAgendaAndMarkdownExport() {
    let cal = utcCalendar()
    let now = utcDate(2026, 3, 10, 12, 0) // Tuesday March 10, 2026

    let e1 = UnifiedScheduleEvent(
        id: "ev-overdue",
        kind: .followUpDue,
        title: "Overdue Vendor Reply",
        subtitle: "vendor@acme.com",
        timestampTs: Int64(utcDate(2026, 3, 9, 10, 0).timeIntervalSince1970),
        accountId: "work",
        messageId: "msg-101",
        isOverdue: true
    )
    let e2 = UnifiedScheduleEvent(
        id: "ev-today-mtg",
        kind: .meeting,
        title: "Architecture Sync",
        subtitle: "Zoom",
        timestampTs: Int64(utcDate(2026, 3, 10, 15, 0).timeIntervalSince1970),
        endTimestampTs: Int64(utcDate(2026, 3, 10, 16, 0).timeIntervalSince1970),
        accountId: "work",
        messageId: "work:INBOX:207",
        joinUrl: "https://zoom.us/j/987654321",
        isConflict: true
    )
    let e3 = UnifiedScheduleEvent(
        id: "ev-tomorrow-sched",
        kind: .scheduledSend,
        title: "Send Board Notes",
        subtitle: "board@company.com",
        timestampTs: Int64(utcDate(2026, 3, 11, 9, 0).timeIntervalSince1970),
        accountId: "work",
        outboxId: "out-99"
    )

    let all = [e1, e2, e3]

    // Month grid always has 7x6 = 42 cells
    let monthCells = UnifiedScheduleCalendarEngine.buildMonthGrid(
        monthAnchor: now, events: all, now: now, calendar: cal
    )
    #expect(monthCells.count == 42)
    #expect(monthCells.filter(\.isToday).count == 1)
    #expect(monthCells.first(where: \.isToday)?.dayNumber == 10)

    // Week view has 7 days
    let weekDays = UnifiedScheduleCalendarEngine.buildWeekDays(
        anchorDate: now, events: all, calendar: cal
    )
    #expect(weekDays.count == 7)
    #expect(weekDays.reduce(0) { $0 + $1.totalCount } == 3)

    // Stats & filters
    let stats = UnifiedScheduleCalendarEngine.summarizeStats(events: all, now: now, calendar: cal)
    #expect(stats.totalCount == 3)
    #expect(stats.todayCount == 1)
    #expect(stats.overdueCount == 1)
    #expect(stats.conflictCount == 1)

    let attention = UnifiedScheduleCalendarEngine.filter(
        events: all, kinds: Set(UnifiedScheduleKind.allCases), query: "", attentionOnly: true, localeCode: "en"
    )
    #expect(attention.map(\.id) == ["ev-overdue", "ev-today-mtg"])

    let search = UnifiedScheduleCalendarEngine.filter(
        events: all, kinds: [.scheduledSend], query: "board", attentionOnly: false, localeCode: "en"
    )
    #expect(search.map(\.id) == ["ev-tomorrow-sched"])

    // Agenda grouping
    let grouped = UnifiedScheduleCalendarEngine.groupForAgenda(events: all, now: now, calendar: cal)
    #expect(grouped.map(\.section) == [.overdue, .today, .tomorrow])

    // Markdown export contains plume://message/<id> deep links
    let md = UnifiedScheduleCalendarEngine.exportMarkdown(
        events: all,
        title: "Schedule Report",
        localeCode: "en",
        timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt
    )
    #expect(md.contains("plume://message/msg-101"))
    #expect(md.contains("plume://message/work%3AINBOX%3A207"))
    #expect(md.contains("Architecture Sync"))

    // URL validation
    #expect(UnifiedScheduleCalendarEngine.validateJoinURL("https://zoom.us/j/123") != nil)
    #expect(UnifiedScheduleCalendarEngine.validateJoinURL("http://meet.internal/room") != nil)
    #expect(UnifiedScheduleCalendarEngine.validateJoinURL("javascript:alert(1)") == nil)
    #expect(UnifiedScheduleCalendarEngine.validateJoinURL("https://zoom.us@evil.com/j/1") == nil)
    #expect(UnifiedScheduleCalendarEngine.validateJoinURL("https://xn--80ak6aa92e.com/") == nil)

    // Demo events
    let demo = UnifiedScheduleCalendarEngine.demoEvents(now: now, calendar: cal, localeCode: "zh-Hans")
    #expect(demo.count >= 12)
    #expect(Set(demo.map(\.kind)) == Set(UnifiedScheduleKind.allCases))
    #expect(demo.contains { $0.isOverdue })
    #expect(demo.contains { $0.isConflict })
}
