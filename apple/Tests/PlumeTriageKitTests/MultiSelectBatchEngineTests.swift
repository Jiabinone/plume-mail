import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeBatchMessage(
    id: String,
    accountId: String = "work",
    subject: String = "Weekly Roadmap",
    fromName: String? = "Alice Chen",
    fromAddress: String = "alice@example.com",
    dateTs: Int64 = 1_767_171_600,
    snippet: String = "Here is the updated plan for Q1.",
    isRead: Bool = false,
    isStarred: Bool = false,
    hasAttachments: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: "INBOX",
        uid: 1,
        messageIdHeader: "<\(id)@example.com>",
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: isRead,
        isStarred: isStarred,
        isDraft: false,
        hasAttachments: hasAttachments,
        needsReply: false
    )
}

private func fixedCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
    return cal
}

private func makeDate(
    year: Int,
    month: Int,
    day: Int,
    hour: Int,
    minute: Int = 0,
    second: Int = 0,
    calendar: Calendar
) -> Date {
    var comps = DateComponents()
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    comps.second = second
    comps.timeZone = calendar.timeZone
    return calendar.date(from: comps)!
}

@Test func multiSelectBatchL10nEnAndZhParity() throws {
    let enKeys = Set(MultiSelectBatchL10n.enTable.keys)
    let zhKeys = Set(MultiSelectBatchL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = MultiSelectBatchL10n.enTable[key]!
        let zhVal = MultiSelectBatchL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    #expect(MultiSelectBatchL10n.string("batch.workbench.quick.only_unread", localeCode: "en") == "Only Unread")
    #expect(MultiSelectBatchL10n.string("batch.workbench.quick.only_unread", localeCode: "zh-Hans") == "仅保留未读")
    #expect(MultiSelectBatchL10n.string("nonexistent.key", localeCode: "en") == "nonexistent.key")
}

@Test func summarizeEmptySelectionReturnsEmptySummary() {
    let summary = MultiSelectBatchEngine.summarize([])
    #expect(summary == .empty)
    #expect(summary.totalCount == 0)
    #expect(summary.unreadCount == 0)
    #expect(summary.starredCount == 0)
    #expect(summary.attachmentCount == 0)
    #expect(summary.earliestDateTs == nil)
    #expect(summary.latestDateTs == nil)
    #expect(summary.distinctAccountCount == 0)
    #expect(summary.topSenders.isEmpty)
}

@Test func summarizeComputesCountsSpanAndSortedTopSenders() {
    let messages = [
        makeBatchMessage(
            id: "m1",
            accountId: "work",
            fromName: nil,
            fromAddress: "  ALICE@Example.com ",
            dateTs: 1_767_100_000,
            isRead: false,
            isStarred: true,
            hasAttachments: true
        ),
        makeBatchMessage(
            id: "m2",
            accountId: "work",
            fromName: "Alice Chen",
            fromAddress: "alice@example.com",
            dateTs: 1_767_120_000,
            isRead: true,
            isStarred: false,
            hasAttachments: false
        ),
        makeBatchMessage(
            id: "m3",
            accountId: "personal",
            fromName: "Bob Li",
            fromAddress: "bob@studio.dev",
            dateTs: 1_767_150_000,
            isRead: false,
            isStarred: true,
            hasAttachments: true
        ),
        makeBatchMessage(
            id: "m4",
            accountId: "work",
            fromName: "Bob Li",
            fromAddress: "bob@studio.dev",
            dateTs: 1_767_110_000,
            isRead: false,
            isStarred: false,
            hasAttachments: false
        ),
        makeBatchMessage(
            id: "m5",
            accountId: "personal",
            fromName: "Carol Wu",
            fromAddress: "carol@design.io",
            dateTs: 1_767_160_000,
            isRead: true,
            isStarred: false,
            hasAttachments: false
        ),
    ]

    let summary = MultiSelectBatchEngine.summarize(messages, maxTopSenders: 2)
    #expect(summary.totalCount == 5)
    #expect(summary.unreadCount == 3)
    #expect(summary.starredCount == 2)
    #expect(summary.attachmentCount == 2)
    #expect(summary.earliestDateTs == 1_767_100_000)
    #expect(summary.latestDateTs == 1_767_160_000)
    #expect(summary.distinctAccountCount == 2)
    #expect(summary.topSenders.count == 2)

    // Alice and Bob both have count 2; Alice sorts before Bob alphabetically.
    #expect(summary.topSenders[0].normalizedAddress == "alice@example.com")
    #expect(summary.topSenders[0].displayName == "Alice Chen")
    #expect(summary.topSenders[0].count == 2)
    #expect(summary.topSenders[0].unreadCount == 1)

    #expect(summary.topSenders[1].normalizedAddress == "bob@studio.dev")
    #expect(summary.topSenders[1].displayName == "Bob Li")
    #expect(summary.topSenders[1].count == 2)
    #expect(summary.topSenders[1].unreadCount == 2)
}

@Test func selectionRefinementHelpersFilterDeterministically() {
    let messages = [
        makeBatchMessage(id: "m1", fromAddress: "Alice@Example.com", isRead: false, isStarred: false),
        makeBatchMessage(id: "m2", fromAddress: "bob@studio.dev", isRead: true, isStarred: true),
        makeBatchMessage(id: "m3", fromAddress: "alice@example.com", isRead: false, isStarred: true),
    ]

    let onlyAlice = MultiSelectBatchEngine.filteringBySender("  alice@example.com ", in: messages)
    #expect(onlyAlice.map(\.id) == ["m1", "m3"])

    let withoutAlice = MultiSelectBatchEngine.excludingSender("ALICE@EXAMPLE.COM", in: messages)
    #expect(withoutAlice.map(\.id) == ["m2"])

    let unread = MultiSelectBatchEngine.filteringUnread(in: messages)
    #expect(unread.map(\.id) == ["m1", "m3"])

    let starred = MultiSelectBatchEngine.filteringStarred(in: messages)
    #expect(starred.map(\.id) == ["m2", "m3"])
}

@Test func snoozeDatePresetsComputeExpectedTimestamps() {
    let cal = fixedCalendar()

    // Thursday, Dec 31, 2026 at 10:15 -> +3h = 13:15 -> rounds to 13:00
    let morning = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 15, calendar: cal)
    let laterMorning = MultiSelectBatchEngine.snoozeDate(for: .laterToday, now: morning, calendar: cal)
    #expect(laterMorning == makeDate(year: 2026, month: 12, day: 31, hour: 13, minute: 0, calendar: cal))

    // Late night Dec 31, 2026 at 22:45 -> +3h = Jan 1 01:45 -> rounds to Jan 1 02:00
    let lateNight = makeDate(year: 2026, month: 12, day: 31, hour: 22, minute: 45, calendar: cal)
    let laterNight = MultiSelectBatchEngine.snoozeDate(for: .laterToday, now: lateNight, calendar: cal)
    #expect(laterNight == makeDate(year: 2027, month: 1, day: 1, hour: 2, minute: 0, calendar: cal))

    // Tomorrow morning -> Jan 1, 2027 09:00
    let tomorrow = MultiSelectBatchEngine.snoozeDate(for: .tomorrowMorning, now: morning, calendar: cal)
    #expect(tomorrow == makeDate(year: 2027, month: 1, day: 1, hour: 9, minute: 0, calendar: cal))

    // Next Monday from Thursday Dec 31, 2026 -> Monday Jan 4, 2027 09:00
    let nextMonFromThu = MultiSelectBatchEngine.snoozeDate(for: .nextMonday, now: morning, calendar: cal)
    #expect(nextMonFromThu == makeDate(year: 2027, month: 1, day: 4, hour: 9, minute: 0, calendar: cal))

    // Next Monday when today IS Monday Jan 4, 2027 -> Monday Jan 11, 2027 09:00
    let monday = makeDate(year: 2027, month: 1, day: 4, hour: 8, minute: 0, calendar: cal)
    let nextMonFromMon = MultiSelectBatchEngine.snoozeDate(for: .nextMonday, now: monday, calendar: cal)
    #expect(nextMonFromMon == makeDate(year: 2027, month: 1, day: 11, hour: 9, minute: 0, calendar: cal))
}

@Test func buildMarkdownDigestFormatsEnglishAndChineseWithDeepLinks() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 14, minute: 30, calendar: cal)
    let messages = [
        makeBatchMessage(
            id: "work:INBOX:207",
            subject: "Q1 Budget Sign-off",
            fromName: "Elena Rostova",
            fromAddress: "elena@partner.dev",
            dateTs: Int64(makeDate(year: 2026, month: 12, day: 31, hour: 11, minute: 0, calendar: cal).timeIntervalSince1970),
            snippet: "Please review\nthe attached\tnumbers.",
            isRead: false,
            isStarred: true,
            hasAttachments: true
        ),
        makeBatchMessage(
            id: "msg-42",
            subject: "",
            fromName: nil,
            fromAddress: "alerts@vendor.io",
            dateTs: Int64(makeDate(year: 2026, month: 12, day: 31, hour: 9, minute: 15, calendar: cal).timeIntervalSince1970),
            snippet: "",
            isRead: true,
            isStarred: false,
            hasAttachments: false
        ),
    ]

    let en = MultiSelectBatchEngine.buildMarkdownDigest(
        messages: messages,
        localeCode: "en",
        now: now,
        calendar: cal
    )
    #expect(en.contains("# Email Selection Digest (2)"))
    #expect(en.contains("**Elena Rostova**"))
    #expect(en.contains("Q1 Budget Sign-off"))
    #expect(en.contains("> Please review the attached numbers."))
    #expect(en.contains("[Open in Plume](plume://message/work%3AINBOX%3A207)"))
    #expect(en.contains("**alerts@vendor.io**"))
    #expect(en.contains("(No Subject)"))
    #expect(en.contains("[Open in Plume](plume://message/msg-42)"))

    let zh = MultiSelectBatchEngine.buildMarkdownDigest(
        messages: messages,
        localeCode: "zh-Hans",
        now: now,
        calendar: cal
    )
    #expect(zh.contains("# 邮件选区摘要（共 2 封）"))
    #expect(zh.contains("（无主题）"))
    #expect(zh.contains("[在 Plume 中打开](plume://message/work%3AINBOX%3A207)"))

    let emptyZh = MultiSelectBatchEngine.buildMarkdownDigest(
        messages: [],
        localeCode: "zh-Hans",
        now: now,
        calendar: cal
    )
    #expect(emptyZh == "当前未选择邮件。")
}
