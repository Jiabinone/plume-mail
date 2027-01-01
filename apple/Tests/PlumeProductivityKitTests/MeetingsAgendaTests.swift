import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

private func makeMeetingTestMessage(
    id: String,
    accountId: String = "acct-work",
    folderPath: String = "INBOX",
    subject: String,
    fromName: String? = nil,
    fromAddress: String = "organizer@example.com",
    dateTs: Int64 = 1_760_000_000,
    snippet: String = "",
    isDraft: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: folderPath,
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: false,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false,
        category: .primary
    )
}

@Test func rejectsUnsafeOrNonConferencingJoinURLs() {
    #expect(MeetingURLValidator.validate("https://zoom.us/j/98765432100") != nil)
    #expect(MeetingURLValidator.validate("https://us06web.zoom.us/j/98765432100?pwd=abc") != nil)
    #expect(MeetingURLValidator.validate("https://meet.google.com/abc-defg-hij") != nil)
    #expect(MeetingURLValidator.validate("https://teams.microsoft.com/l/meetup-join/19%3ameeting") != nil)
    #expect(MeetingURLValidator.validate("https://company.webex.com/meet/alice") != nil)
    #expect(MeetingURLValidator.validate("https://meeting.tencent.com/dm/abc123") != nil)
    #expect(MeetingURLValidator.validate("https://vc.feishu.cn/j/884129300") != nil)
    #expect(MeetingURLValidator.validate("https://meeting.dingtalk.com/j/123456") != nil)

    // Anti-phishing rejections
    #expect(MeetingURLValidator.validate("http://zoom.us/j/98765432100") == nil)
    #expect(MeetingURLValidator.validate("javascript:alert(1)") == nil)
    #expect(MeetingURLValidator.validate("https://zoom.us@evil-phish.example/j/123") == nil)
    #expect(MeetingURLValidator.validate("https://user:pass@zoom.us/j/123") == nil)
    #expect(MeetingURLValidator.validate("https://xn--zoom-99a.us/j/123") == nil)
    #expect(MeetingURLValidator.validate("https://evil-zoom.example.com/j/123") == nil)
    #expect(MeetingURLValidator.validate("") == nil)
    #expect(MeetingURLValidator.validate(nil) == nil)
}

@Test func aggregatesIcsInvitesAndTextMeetingsWithDeduplication() {
    let now = Date(timeIntervalSince1970: 1_760_000_000)
    let startTs = Int64(now.addingTimeInterval(3_600).timeIntervalSince1970)
    let endTs = startTs + 3_600

    let icsInvite = CalendarInvite(
        uid: "arch-review-uid-1",
        summary: "Q1 Architecture Review",
        description: "Meeting ID: 987 6543 2100\nPasscode: 202601\nJoin: https://zoom.us/j/98765432100",
        location: "Shanghai 5F / Zoom",
        conferenceUrl: "https://zoom.us/j/98765432100",
        organizerName: "Lin Zhiyao",
        organizerEmail: "lin@studio.example.com",
        attendees: [
            CalendarAttendee(name: "Jiabin", email: "jiabin@example.com", status: .needsAction)
        ],
        startRaw: "20251009T120000Z",
        endRaw: "20251009T130000Z",
        startTs: startTs,
        endTs: endTs,
        timezone: "Asia/Shanghai"
    )

    let msgIcs1 = makeMeetingTestMessage(
        id: "m-ics-1",
        accountId: "acct-work",
        subject: "Invitation: Q1 Architecture Review",
        fromName: "Lin Zhiyao",
        fromAddress: "lin@studio.example.com",
        dateTs: Int64(now.timeIntervalSince1970) - 300,
        snippet: "Zoom: https://zoom.us/j/98765432100"
    )
    let msgIcs2 = makeMeetingTestMessage(
        id: "m-ics-2",
        accountId: "acct-personal",
        subject: "Fwd: Q1 Architecture Review",
        fromName: "Lin Zhiyao",
        fromAddress: "lin@studio.example.com",
        dateTs: Int64(now.timeIntervalSince1970) - 100,
        snippet: "Updated invite"
    )
    let msgTextTencent = makeMeetingTestMessage(
        id: "m-text-tencent",
        accountId: "acct-personal",
        subject: "腾讯会议邀请：设计走查",
        fromName: "王晨",
        fromAddress: "chen@partner.cn",
        dateTs: Int64(now.timeIntervalSince1970) - 200,
        snippet: "会议号：318-902-441 入会密码：8821 链接：https://meeting.tencent.com/dm/XyZ9988"
    )
    let msgDraft = makeMeetingTestMessage(
        id: "m-draft",
        subject: "Draft Zoom",
        dateTs: Int64(now.timeIntervalSince1970),
        snippet: "https://zoom.us/j/111222333",
        isDraft: true
    )
    let msgTrash = makeMeetingTestMessage(
        id: "m-trash",
        folderPath: "Trash",
        subject: "Deleted Meet",
        dateTs: Int64(now.timeIntervalSince1970),
        snippet: "https://meet.google.com/abc-defg-hij"
    )

    let details: [String: MessageDetail] = [
        "m-ics-1": MessageDetail(
            summary: msgIcs1,
            cc: [],
            textBody: "Join https://zoom.us/j/98765432100",
            calendarInvites: [icsInvite]
        ),
        "m-ics-2": MessageDetail(
            summary: msgIcs2,
            cc: [],
            textBody: "Updated invite",
            calendarInvites: [icsInvite]
        ),
    ]

    let items = MeetingsAgendaEngine.buildAgenda(
        from: [msgIcs1, msgIcs2, msgTextTencent, msgDraft, msgTrash],
        details: details,
        now: now
    )

    #expect(items.count == 2)
    let icsItem = items.first { $0.hasIcsInvite }
    #expect(icsItem?.title == "Q1 Architecture Review")
    #expect(icsItem?.platform == .zoom)
    #expect(icsItem?.verifiedJoinUrl?.absoluteString == "https://zoom.us/j/98765432100")
    #expect(icsItem?.rsvpState == .pending)

    let textItem = items.first { !$0.hasIcsInvite }
    #expect(textItem?.platform == .tencentMeeting)
    #expect(textItem?.meetingCode == "318-902-441")
    #expect(textItem?.passcode == "8821")
    #expect(textItem?.verifiedJoinUrl?.absoluteString == "https://meeting.tencent.com/dm/XyZ9988")
}

@Test func detectsCrossInviteAndExternalScheduleOverlaps() {
    let base = Date(timeIntervalSince1970: 1_760_000_000)
    let itemA = MeetingAgendaItem(
        id: "m-a",
        sourceMessageId: "msg-a",
        accountId: "acct-work",
        title: "Architecture Sync",
        startDate: base.addingTimeInterval(3_600),
        endDate: base.addingTimeInterval(7_200),
        rsvpState: .accepted
    )
    let itemB = MeetingAgendaItem(
        id: "m-b",
        sourceMessageId: "msg-b",
        accountId: "acct-personal",
        title: "Design Critique",
        startDate: base.addingTimeInterval(5_400),
        endDate: base.addingTimeInterval(9_000),
        rsvpState: .pending
    )
    let itemC = MeetingAgendaItem(
        id: "m-c",
        sourceMessageId: "msg-c",
        accountId: "acct-work",
        title: "Evening Catchup",
        startDate: base.addingTimeInterval(9_000), // adjacent, not overlapping
        endDate: base.addingTimeInterval(10_800),
        rsvpState: .accepted
    )
    let externalBusy = CalendarDayEventSlot(
        id: "ek-1",
        title: "1:1 with CTO",
        startDate: base.addingTimeInterval(9_300),
        endDate: base.addingTimeInterval(10_200),
        isAllDay: false,
        calendarName: "Work",
        isBusy: true
    )

    let evaluated = MeetingsAgendaEngine.detectConflicts(
        items: [itemA, itemB, itemC],
        externalDayEvents: [externalBusy]
    )

    #expect(evaluated[0].conflictingTitles == ["Design Critique"])
    #expect(evaluated[1].conflictingTitles == ["Architecture Sync"])
    #expect(evaluated[2].conflictingTitles == ["1:1 with CTO"])
}

@Test func classifiesBucketsAndSummarizesCorrectly() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    let now = Date(timeIntervalSince1970: 1_760_004_000) // 2025-10-09 ~10:00 UTC

    let pendingToday = MeetingAgendaItem(
        id: "pending-today",
        sourceMessageId: "m1",
        accountId: "work",
        title: "Pending Today",
        startDate: now.addingTimeInterval(3_600),
        endDate: now.addingTimeInterval(7_200),
        rsvpState: .pending,
        conflictingTitles: ["Accepted Today"]
    )
    let acceptedToday = MeetingAgendaItem(
        id: "accepted-today",
        sourceMessageId: "m2",
        accountId: "work",
        title: "Accepted Today",
        startDate: now.addingTimeInterval(5_400),
        endDate: now.addingTimeInterval(7_200),
        rsvpState: .accepted,
        conflictingTitles: ["Pending Today"]
    )
    let upcomingItem = MeetingAgendaItem(
        id: "upcoming-item",
        sourceMessageId: "m3",
        accountId: "personal",
        title: "Next Week Roadmap",
        startDate: now.addingTimeInterval(86_400 * 2),
        endDate: now.addingTimeInterval(86_400 * 2 + 3_600),
        rsvpState: .accepted
    )
    let pastItem = MeetingAgendaItem(
        id: "past-item",
        sourceMessageId: "m4",
        accountId: "work",
        title: "Yesterday Retro",
        startDate: now.addingTimeInterval(-86_400),
        endDate: now.addingTimeInterval(-82_800),
        rsvpState: .accepted
    )
    let hiddenItem = MeetingAgendaItem(
        id: "hidden-item",
        sourceMessageId: "m5",
        accountId: "work",
        title: "Dismissed Call",
        startDate: now.addingTimeInterval(3_600),
        endDate: now.addingTimeInterval(5_400),
        rsvpState: .pending,
        isDismissed: true
    )

    let all = [pendingToday, acceptedToday, upcomingItem, pastItem, hiddenItem]
    let summary = MeetingsAgendaEngine.summarize(items: all, now: now, calendar: cal)

    #expect(summary.totalActive == 4)
    #expect(summary.hiddenCount == 1)
    #expect(summary.pendingRsvpCount == 1)
    #expect(summary.todayCount == 2)
    #expect(summary.conflictCount == 2)
    #expect(summary.upcomingCount == 1)
    #expect(summary.pastCount == 1)

    let needsRsvp = MeetingsAgendaEngine.filter(
        items: all,
        bucket: .needsRsvp,
        query: "",
        now: now,
        calendar: cal
    )
    #expect(needsRsvp.map(\.id) == ["pending-today"])

    let today = MeetingsAgendaEngine.filter(
        items: all,
        bucket: .today,
        query: "",
        now: now,
        calendar: cal
    )
    #expect(today.map(\.id) == ["pending-today", "accepted-today"])

    let searchByAccount = MeetingsAgendaEngine.filter(
        items: all,
        bucket: .all,
        query: "personal",
        now: now,
        calendar: cal
    )
    #expect(searchByAccount.map(\.id) == ["upcoming-item"])
}

@Test func stateStorePersistsAndIsolatesDemoMode() throws {
    let suite = "plume.tests.meetings.state.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let liveStore = MeetingsAgendaStateStore(isDemo: false, defaults: defaults)
    liveStore.dismiss("ics:evt-1|100")
    liveStore.setRsvpState(.accepted, for: "ics:evt-2|200")

    let reloaded = MeetingsAgendaStateStore(isDemo: false, defaults: defaults)
    #expect(reloaded.loadDismissedIds() == ["ics:evt-1|100"])
    #expect(reloaded.loadRsvpOverrides() == ["ics:evt-2|200": .accepted])

    let demoStore = MeetingsAgendaStateStore(
        isDemo: true,
        defaults: defaults,
        useSharedDemoStore: false
    )
    demoStore.dismiss("demo-meeting-1")
    demoStore.setRsvpState(.declined, for: "demo-meeting-2")
    #expect(demoStore.loadDismissedIds() == ["demo-meeting-1"])
    #expect(demoStore.loadRsvpOverrides() == ["demo-meeting-2": .declined])
    #expect(reloaded.loadDismissedIds() == ["ics:evt-1|100"])
    #expect(reloaded.loadRsvpOverrides() == ["ics:evt-2|200": .accepted])
}

@Test func demoShowcaseAndIcsExportProduceValidContent() {
    let now = Date(timeIntervalSince1970: 1_760_004_000)
    let enDemo = MeetingsAgendaEngine.demoShowcaseItems(now: now, localeCode: "en")
    let zhDemo = MeetingsAgendaEngine.demoShowcaseItems(now: now, localeCode: "zh-Hans")
    #expect(enDemo.count >= 4)
    #expect(zhDemo.count >= 4)
    #expect(enDemo.contains { $0.rsvpState == .pending })
    #expect(enDemo.contains { $0.hasConflict })
    #expect(enDemo.contains { $0.passcode != nil })

    if let first = enDemo.first {
        let ics = MeetingICSGenerator.generateICS(for: first)
        #expect(ics.contains("BEGIN:VCALENDAR"))
        #expect(ics.contains("BEGIN:VEVENT"))
        #expect(ics.contains("END:VEVENT"))
        #expect(ics.contains("END:VCALENDAR"))
    }
}

@Test func cancelledOrDeclinedMeetingsDoNotTriggerConflicts() {
    let base = Date(timeIntervalSince1970: 1_760_000_000)
    let active = MeetingAgendaItem(
        id: "active-1",
        sourceMessageId: "m1",
        accountId: "work",
        title: "Sprint Planning",
        startDate: base.addingTimeInterval(3_600),
        endDate: base.addingTimeInterval(7_200),
        rsvpState: .accepted
    )
    let cancelled = MeetingAgendaItem(
        id: "cancelled-1",
        sourceMessageId: "m2",
        accountId: "work",
        title: "Cancelled Sync",
        startDate: base.addingTimeInterval(3_600),
        endDate: base.addingTimeInterval(5_400),
        rsvpState: .cancelled
    )
    let declined = MeetingAgendaItem(
        id: "declined-1",
        sourceMessageId: "m3",
        accountId: "work",
        title: "Declined Sync",
        startDate: base.addingTimeInterval(4_000),
        endDate: base.addingTimeInterval(6_000),
        rsvpState: .declined
    )

    let evaluated = MeetingsAgendaEngine.detectConflicts(items: [active, cancelled, declined])
    #expect(evaluated.allSatisfy { !$0.hasConflict })
}

@Test func extractsExplicitIsoDateTimeAndRejectsPhishingOnlyTextMessage() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    let now = Date(timeIntervalSince1970: 1_760_000_000)

    let validFeishu = makeMeetingTestMessage(
        id: "m-feishu-iso",
        subject: "飞书架构沟通",
        fromName: "张敏",
        fromAddress: "min@studio.cn",
        dateTs: 1_760_000_000,
        snippet: "时间：2025-10-10 14:30-15:30 会议链接：https://vc.feishu.cn/j/884129300 入会密码：7788"
    )
    let phishOnly = makeMeetingTestMessage(
        id: "m-phish-only",
        subject: "Urgent Zoom Call",
        fromName: "Spoofer",
        fromAddress: "alert@evil.example",
        dateTs: 1_760_000_000,
        snippet: "Join immediately: https://zoom.us@evil-phish.example/j/999888777"
    )

    let items = MeetingsAgendaEngine.buildAgenda(
        from: [validFeishu, phishOnly],
        now: now,
        calendar: cal
    )
    #expect(items.count == 1)
    #expect(items[0].platform == .feishu)
    #expect(items[0].meetingCode == "884129300")
    #expect(items[0].passcode == "7788")
    #expect(items[0].startDate != nil)
    #expect(items[0].endDate != nil)
    #expect(items[0].endDate!.timeIntervalSince(items[0].startDate!) == 3_600)
}

@Test func mergeDemoShowcaseRespectsOverridesAndDeduplicatesRealInvites() {
    let now = Date(timeIntervalSince1970: 1_760_004_000)
    let realItem = MeetingAgendaItem(
        id: "ics:real-q1|1760007600",
        sourceMessageId: "work:INBOX:207",
        accountId: "work",
        title: "Q1 Architecture Review",
        startDate: now.addingTimeInterval(3_600),
        endDate: now.addingTimeInterval(7_200),
        platform: .zoom,
        verifiedJoinUrl: MeetingURLValidator.validate("https://zoom.us/j/98765432100"),
        rsvpState: .pending,
        hasIcsInvite: true
    )

    let merged = MeetingsAgendaEngine.mergeDemoShowcase(
        extracted: [realItem],
        now: now,
        localeCode: "en",
        rsvpOverrides: ["ics:real-q1|1760007600": .accepted],
        dismissedIds: ["demo-meeting-today-feishu"]
    )

    let realMerged = merged.first { $0.id == "ics:real-q1|1760007600" }
    #expect(realMerged?.rsvpState == .accepted)
    // Duplicate showcase title "Q1 Architecture Review" should not be added alongside realItem
    #expect(merged.filter { $0.title == "Q1 Architecture Review" }.count == 1)
    let hidden = merged.first { $0.id == "demo-meeting-today-feishu" }
    #expect(hidden?.isDismissed == true)
}

@Test func meetingsAgendaL10nParityAndPlaceholders() {
    let enKeys = Set(MeetingsAgendaL10n.enTable.keys)
    let zhKeys = Set(MeetingsAgendaL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(MeetingsAgendaL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = MeetingsAgendaL10n.string(key, localeCode: "en")
        let zh = MeetingsAgendaL10n.string(key, localeCode: "zh-Hans")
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

    for bucket in MeetingAgendaBucket.allCases {
        #expect(!bucket.localizedTitle(localeCode: "en").isEmpty)
        #expect(!bucket.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for state in MeetingRsvpState.allCases {
        #expect(!state.localizedTitle(localeCode: "en").isEmpty)
        #expect(!state.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for platform in MeetingPlatform.allCases {
        #expect(!platform.displayName(localeCode: "en").isEmpty)
        #expect(!platform.displayName(localeCode: "zh-Hans").isEmpty)
    }
}
