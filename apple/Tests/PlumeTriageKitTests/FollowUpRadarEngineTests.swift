import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeFollowUpMessage(
    id: String,
    folderPath: String = "INBOX",
    subject: String = "Q1 Architecture Proposal",
    fromName: String? = "Elena Rostova",
    fromAddr: String = "elena@partner.dev",
    to: [EmailAddress] = [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
    dateTs: Int64,
    followUpAtTs: Int64?,
    messageIdHeader: String? = "<msg-1@partner.dev>"
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: folderPath,
        uid: 1,
        messageIdHeader: messageIdHeader,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: to,
        dateTs: dateTs,
        snippet: "Follow-up test snippet",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        followUpAtTs: followUpAtTs
    )
}

private func fixedCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
    return cal
}

private func makeDate(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0, second: Int = 0, calendar: Calendar) -> Date {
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

@Test func followUpL10nEnAndZhParity() {
    let enKeys = Set(FollowUpRadarL10n.enTable.keys)
    let zhKeys = Set(FollowUpRadarL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = FollowUpRadarL10n.enTable[key]!
        let zhVal = FollowUpRadarL10n.zhHansTable[key]!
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

    #expect(FollowUpRadarL10n.string("followup.radar.shortcut.nav_badge", localeCode: "en") == "↑/↓")
    #expect(FollowUpRadarL10n.string("followup.radar.shortcut.nav_badge", localeCode: "zh-Hans") == "↑/↓")
    #expect(FollowUpRadarL10n.string("followup.radar.select_hint", localeCode: "en").contains("↑/↓"))
    #expect(FollowUpRadarL10n.string("followup.radar.select_hint", localeCode: "zh-Hans").contains("↑/↓"))
}

@Test func classifyUrgencyRespectsDayAndMidnightBoundaries() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 23, minute: 50, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    #expect(FollowUpRadarEngine.classify(followUpAtTs: nowTs - 60, now: now, calendar: cal) == .overdue)
    #expect(FollowUpRadarEngine.classify(followUpAtTs: nowTs, now: now, calendar: cal) == .overdue)

    let sameDayLater = makeDate(year: 2026, month: 12, day: 31, hour: 23, minute: 59, calendar: cal)
    #expect(
        FollowUpRadarEngine.classify(
            followUpAtTs: Int64(sameDayLater.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .dueToday
    )

    let nextDayEarly = makeDate(year: 2027, month: 1, day: 1, hour: 0, minute: 5, calendar: cal)
    #expect(
        FollowUpRadarEngine.classify(
            followUpAtTs: Int64(nextDayEarly.timeIntervalSince1970),
            now: now,
            calendar: cal
        ) == .upcoming
    )
}

@Test func summarizeCountsOnlyActiveFollowUps() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let messages = [
        makeFollowUpMessage(id: "over-1", dateTs: nowTs - 200_000, followUpAtTs: nowTs - 2 * 86_400),
        makeFollowUpMessage(id: "over-2", dateTs: nowTs - 100_000, followUpAtTs: nowTs - 1_800),
        makeFollowUpMessage(id: "today-1", dateTs: nowTs - 3_600, followUpAtTs: nowTs + 3 * 3_600),
        makeFollowUpMessage(id: "up-1", dateTs: nowTs - 1_000, followUpAtTs: nowTs + 2 * 86_400),
        makeFollowUpMessage(id: "none-1", dateTs: nowTs - 500, followUpAtTs: nil),
    ]

    let summary = FollowUpRadarEngine.summarize(messages, now: now, calendar: cal)
    #expect(summary == FollowUpRadarSummary(total: 4, overdue: 2, dueToday: 1, upcoming: 1))
    #expect(summary.count(for: .all) == 4)
    #expect(summary.count(for: .overdue) == 2)
    #expect(summary.count(for: .dueToday) == 1)
    #expect(summary.count(for: .upcoming) == 1)
}

@Test func filterAndSortUrgencyFirstAndNewestWithDeterministicTieBreak() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let oldestOverdue = makeFollowUpMessage(id: "b", dateTs: nowTs - 5_000, followUpAtTs: nowTs - 2 * 86_400)
    let tieOlderDate = makeFollowUpMessage(id: "z", dateTs: nowTs - 9_000, followUpAtTs: nowTs - 3_600)
    let tieNewerDate = makeFollowUpMessage(id: "a", dateTs: nowTs - 2_000, followUpAtTs: nowTs - 3_600)
    let dueToday = makeFollowUpMessage(id: "c", dateTs: nowTs - 1_000, followUpAtTs: nowTs + 3 * 3_600)
    let upcoming = makeFollowUpMessage(id: "d", dateTs: nowTs - 500, followUpAtTs: nowTs + 86_400)
    let noFollowUp = makeFollowUpMessage(id: "e", dateTs: nowTs - 100, followUpAtTs: nil)

    let input = [upcoming, tieOlderDate, noFollowUp, oldestOverdue, dueToday, tieNewerDate]

    let urgentAll = FollowUpRadarEngine.filterAndSort(input, filter: .all, sort: .mostUrgent, now: now, calendar: cal)
    #expect(urgentAll.map(\.id) == ["b", "a", "z", "c", "d"])

    let overdueOnly = FollowUpRadarEngine.filterAndSort(input, filter: .overdue, sort: .mostUrgent, now: now, calendar: cal)
    #expect(overdueOnly.map(\.id) == ["b", "a", "z"])

    let newestAll = FollowUpRadarEngine.filterAndSort(input, filter: .all, sort: .newest, now: now, calendar: cal)
    #expect(newestAll.map(\.id) == ["d", "c", "a", "b", "z"])
}

@Test func relativeUrgencyLabelsEnAndZh() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    #expect(
        FollowUpRadarEngine.relativeUrgencyLabel(
            followUpAtTs: nowTs - 2 * 86_400,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Overdue 2d"
    )
    #expect(
        FollowUpRadarEngine.relativeUrgencyLabel(
            followUpAtTs: nowTs - 2 * 86_400,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "已逾期 2 天"
    )

    #expect(
        FollowUpRadarEngine.relativeUrgencyLabel(
            followUpAtTs: nowTs + 3 * 3_600,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "Due in 3h"
    )
    #expect(
        FollowUpRadarEngine.relativeUrgencyLabel(
            followUpAtTs: nowTs + 3 * 3_600,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "3 小时后到期"
    )

    #expect(
        FollowUpRadarEngine.relativeUrgencyLabel(
            followUpAtTs: nowTs + 2 * 86_400,
            now: now,
            localeCode: "en",
            calendar: cal
        ) == "In 2d"
    )
    #expect(
        FollowUpRadarEngine.relativeUrgencyLabel(
            followUpAtTs: nowTs + 2 * 86_400,
            now: now,
            localeCode: "zh-Hans",
            calendar: cal
        ) == "2 天后"
    )
}

@Test func buildNudgeDraftHandlesTonesReDeduplicationAndSentMessages() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let inboxMsg = makeFollowUpMessage(
        id: "work:INBOX:212",
        folderPath: "INBOX",
        subject: "Re: Staff Rust Systems Engineer",
        fromName: "Elena Rostova",
        fromAddr: "elena.rostova@horizon-talent.io",
        dateTs: nowTs - 3 * 86_400,
        followUpAtTs: nowTs - 2 * 86_400,
        messageIdHeader: "<elena-212@horizon-talent.io>"
    )

    var enBodies: Set<String> = []
    var zhBodies: Set<String> = []
    for tone in FollowUpNudgeTone.allCases {
        let enDraft = FollowUpRadarEngine.buildNudgeDraft(for: inboxMsg, tone: tone, localeCode: "en", now: now)
        #expect(enDraft.subject == "Re: Staff Rust Systems Engineer")
        #expect(!enDraft.subject.hasPrefix("Re: Re:"))
        #expect(enDraft.recipientAddress == "elena.rostova@horizon-talent.io")
        #expect(enDraft.inReplyTo == "<elena-212@horizon-talent.io>")
        #expect(enDraft.body.contains("Elena"))
        #expect(enDraft.body.contains("Staff Rust Systems Engineer"))
        enBodies.insert(enDraft.body)

        let zhDraft = FollowUpRadarEngine.buildNudgeDraft(for: inboxMsg, tone: tone, localeCode: "zh-Hans", now: now)
        #expect(zhDraft.subject == "Re: Staff Rust Systems Engineer")
        #expect(zhDraft.body.contains("Elena"))
        #expect(zhDraft.body.contains("Staff Rust Systems Engineer"))
        zhBodies.insert(zhDraft.body)
    }
    #expect(enBodies.count == FollowUpNudgeTone.allCases.count)
    #expect(zhBodies.count == FollowUpNudgeTone.allCases.count)

    let sentMsg = makeFollowUpMessage(
        id: "work:Sent:204",
        folderPath: "Sent",
        subject: "API Contract Proposal",
        fromName: "Jiabin Feng",
        fromAddr: "jiabin@studio.example.com",
        to: [EmailAddress(name: "David", address: "david@partner.dev")],
        dateTs: nowTs - 2 * 86_400,
        followUpAtTs: nowTs + 86_400,
        messageIdHeader: "<followup-204@studio.example.com>"
    )
    let sentDraft = FollowUpRadarEngine.buildNudgeDraft(for: sentMsg, tone: .gentle, localeCode: "en", now: now)
    #expect(sentDraft.subject == "Re: API Contract Proposal")
    #expect(sentDraft.recipientAddress == "david@partner.dev")
    #expect(sentDraft.body.contains("David"))
    #expect(!sentDraft.body.contains("Hi Jiabin"))
}

@Test func extendedFollowUpTimestampNormalizesToNineAm() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 17, minute: 42, second: 15, calendar: cal)

    let plus2dTs = FollowUpRadarEngine.extendedFollowUpTimestamp(from: now, addDays: 2, calendar: cal)
    let plus2dDate = Date(timeIntervalSince1970: TimeInterval(plus2dTs))
    let comps2d = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: plus2dDate)
    #expect(comps2d.year == 2027)
    #expect(comps2d.month == 1)
    #expect(comps2d.day == 2)
    #expect(comps2d.hour == 9)
    #expect(comps2d.minute == 0)
    #expect(comps2d.second == 0)

    let plus7dTs = FollowUpRadarEngine.extendedFollowUpTimestamp(from: now, addDays: 7, calendar: cal)
    let plus7dDate = Date(timeIntervalSince1970: TimeInterval(plus7dTs))
    let comps7d = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: plus7dDate)
    #expect(comps7d.year == 2027)
    #expect(comps7d.month == 1)
    #expect(comps7d.day == 7)
    #expect(comps7d.hour == 9)
    #expect(comps7d.minute == 0)
    #expect(comps7d.second == 0)
}

@Test func preferredInitialSelectionPrioritizesMostUrgentOverdueThenDueTodayThenUpcoming() {
    let cal = fixedCalendar()
    let now = makeDate(year: 2026, month: 12, day: 31, hour: 10, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    #expect(FollowUpRadarEngine.preferredInitialSelection(in: [], nowTs: nowTs, calendar: cal) == nil)

    let noFollowUp = makeFollowUpMessage(id: "none", dateTs: nowTs - 10, followUpAtTs: nil)
    #expect(FollowUpRadarEngine.preferredInitialSelection(in: [noFollowUp], nowTs: nowTs, calendar: cal) == nil)

    let upcomingSoon = makeFollowUpMessage(id: "up-soon", dateTs: nowTs - 50, followUpAtTs: nowTs + 86_400)
    let upcomingLater = makeFollowUpMessage(id: "up-later", dateTs: nowTs - 20, followUpAtTs: nowTs + 2 * 86_400)
    let dueTodayLater = makeFollowUpMessage(id: "today-later", dateTs: nowTs - 30, followUpAtTs: nowTs + 5 * 3_600)
    let dueTodayEarlier = makeFollowUpMessage(id: "today-earlier", dateTs: nowTs - 40, followUpAtTs: nowTs + 2 * 3_600)
    let overdueRecent = makeFollowUpMessage(id: "over-recent", dateTs: nowTs - 100, followUpAtTs: nowTs - 3_600)
    let overdueOldest = makeFollowUpMessage(id: "over-oldest", dateTs: nowTs - 200, followUpAtTs: nowTs - 2 * 86_400)

    // Even when dueToday/upcoming appear first in input order (e.g. date_ts DESC from store),
    // preferredInitialSelection must pick the earliest overdue item.
    let mixed = [noFollowUp, dueTodayEarlier, upcomingSoon, overdueRecent, overdueOldest, dueTodayLater, upcomingLater]
    #expect(FollowUpRadarEngine.preferredInitialSelection(in: mixed, nowTs: nowTs, calendar: cal)?.id == "over-oldest")

    // Without overdue items, pick earliest dueToday.
    let withoutOverdue = [noFollowUp, upcomingSoon, dueTodayLater, dueTodayEarlier]
    #expect(FollowUpRadarEngine.preferredInitialSelection(in: withoutOverdue, nowTs: nowTs, calendar: cal)?.id == "today-earlier")

    // Without overdue or dueToday items, pick earliest upcoming.
    let onlyUpcoming = [noFollowUp, upcomingLater, upcomingSoon]
    #expect(FollowUpRadarEngine.preferredInitialSelection(in: onlyUpcoming, nowTs: nowTs, calendar: cal)?.id == "up-soon")

    // Deterministic tie-break when two items share the exact same followUpAtTs.
    let tieOlder = makeFollowUpMessage(id: "z-old", dateTs: nowTs - 9_000, followUpAtTs: nowTs - 7_200)
    let tieNewer = makeFollowUpMessage(id: "a-new", dateTs: nowTs - 2_000, followUpAtTs: nowTs - 7_200)
    #expect(FollowUpRadarEngine.preferredInitialSelection(in: [tieOlder, tieNewer], nowTs: nowTs, calendar: cal)?.id == "a-new")
}
