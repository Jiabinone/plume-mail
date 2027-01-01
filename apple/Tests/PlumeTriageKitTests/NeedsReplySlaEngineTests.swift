import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeNeedsReplyMessage(
    id: String,
    fromAddr: String = "sender@partner.dev",
    fromName: String? = "Partner",
    dateTs: Int64,
    isVip: Bool = false,
    needsReply: Bool = true
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        messageIdHeader: "<\(id)@partner.dev>",
        threadId: "thread-\(id)",
        subject: "Subject \(id)",
        from: EmailAddress(name: fromName, address: fromAddr),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: dateTs,
        snippet: "Pending reply snippet",
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: needsReply,
        isVip: isVip
    )
}

@Test func needsReplySlaL10nEnAndZhParity() {
    let enKeys = Set(NeedsReplySlaL10n.enTable.keys)
    let zhKeys = Set(NeedsReplySlaL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = NeedsReplySlaL10n.enTable[key]!
        let zhVal = NeedsReplySlaL10n.zhHansTable[key]!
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

    #expect(NeedsReplySlaL10n.string("needs_reply.sla.bucket.all", localeCode: "en") == "All")
    #expect(NeedsReplySlaL10n.string("needs_reply.sla.bucket.all", localeCode: "zh-Hans") == "全部")
}

@Test func isOverdueEnforcesStrict24HourBoundary() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let exactly24h = makeNeedsReplyMessage(id: "exact-24h", dateTs: nowTs - 86_400)
    let justOver24h = makeNeedsReplyMessage(id: "over-24h", dateTs: nowTs - 86_401)
    let recent = makeNeedsReplyMessage(id: "recent", dateTs: nowTs - 3_600)
    let futureSkew = makeNeedsReplyMessage(id: "future", dateTs: nowTs + 60)

    #expect(!NeedsReplySlaEngine.isOverdue(exactly24h, now: now))
    #expect(NeedsReplySlaEngine.isOverdue(justOver24h, now: now))
    #expect(!NeedsReplySlaEngine.isOverdue(recent, now: now))
    #expect(!NeedsReplySlaEngine.isOverdue(futureSkew, now: now))
}

@Test func summarizeAndBucketCountWithCaseInsensitiveVipMatching() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let vipOverdue = makeNeedsReplyMessage(
        id: "vip-over",
        fromAddr: "ZhiYao.Lin@Studio.Example.com",
        dateTs: nowTs - 52 * 3_600
    )
    let nonVipOverdue = makeNeedsReplyMessage(
        id: "over",
        fromAddr: "david@partner.dev",
        dateTs: nowTs - 28 * 3_600
    )
    let staleNonVip = makeNeedsReplyMessage(
        id: "stale",
        fromAddr: "legal@vendor.io",
        dateTs: nowTs - 9 * 86_400
    )
    let vipFlaggedToday = makeNeedsReplyMessage(
        id: "vip-today",
        fromAddr: "flag@vip.dev",
        dateTs: nowTs - 2 * 3_600,
        isVip: true
    )

    let messages = [vipOverdue, nonVipOverdue, staleNonVip, vipFlaggedToday]
    let vipSet: Set<String> = ["  zhiyao.lin@studio.example.com "]

    let summary = NeedsReplySlaEngine.summarize(messages, vipAddresses: vipSet, now: now)
    #expect(summary.totalCount == 4)
    #expect(summary.overdueCount == 3)
    #expect(summary.vipCount == 2)
    #expect(summary.todayCount == 1)
    #expect(summary.staleOver7DaysCount == 1)
    #expect(summary.maxWaitSeconds == TimeInterval(9 * 86_400))

    #expect(NeedsReplySlaEngine.bucketCount(.all, in: summary) == 4)
    #expect(NeedsReplySlaEngine.bucketCount(.overdue24h, in: summary) == 3)
    #expect(NeedsReplySlaEngine.bucketCount(.vip, in: summary) == 2)
    #expect(NeedsReplySlaEngine.bucketCount(.today, in: summary) == 1)

    let emptySummary = NeedsReplySlaEngine.summarize([], vipAddresses: vipSet, now: now)
    #expect(emptySummary == .zero)
}

@Test func filterAndSortLongestWaitingVsNewestWithDeterministicTieBreak() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let stale = makeNeedsReplyMessage(id: "stale", fromAddr: "old@vendor.io", dateTs: nowTs - 9 * 86_400)
    let vipOverdue = makeNeedsReplyMessage(id: "vip", fromAddr: "ALEX.CHEN@GMAIL.COM", dateTs: nowTs - 52 * 3_600)
    let tieA = makeNeedsReplyMessage(id: "a-tie", fromAddr: "a@partner.dev", dateTs: nowTs - 28 * 3_600)
    let tieB = makeNeedsReplyMessage(id: "b-tie", fromAddr: "b@partner.dev", dateTs: nowTs - 28 * 3_600)
    let today = makeNeedsReplyMessage(id: "today", fromAddr: "fresh@design.co", dateTs: nowTs - 2 * 3_600)

    let input = [today, tieB, stale, vipOverdue, tieA]
    let vips: Set<String> = ["alex.chen@gmail.com"]

    let fifoAll = NeedsReplySlaEngine.filterAndSort(
        input,
        vipAddresses: vips,
        filter: .all,
        sort: .longestWaiting,
        now: now
    )
    #expect(fifoAll.map(\.id) == ["stale", "vip", "a-tie", "b-tie", "today"])

    let newestAll = NeedsReplySlaEngine.filterAndSort(
        input,
        vipAddresses: vips,
        filter: .all,
        sort: .newestFirst,
        now: now
    )
    #expect(newestAll.map(\.id) == ["today", "a-tie", "b-tie", "vip", "stale"])

    let overdueOnly = NeedsReplySlaEngine.filterAndSort(
        input,
        vipAddresses: vips,
        filter: .overdue24h,
        sort: .longestWaiting,
        now: now
    )
    #expect(overdueOnly.map(\.id) == ["stale", "vip", "a-tie", "b-tie"])

    let vipOnly = NeedsReplySlaEngine.filterAndSort(
        input,
        vipAddresses: vips,
        filter: .vip,
        sort: .longestWaiting,
        now: now
    )
    #expect(vipOnly.map(\.id) == ["vip"])

    let todayOnly = NeedsReplySlaEngine.filterAndSort(
        input,
        vipAddresses: vips,
        filter: .today,
        sort: .newestFirst,
        now: now
    )
    #expect(todayOnly.map(\.id) == ["today"])
}

@Test func staleMessagesRespectsDayThresholdBoundary() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let exactly7d = makeNeedsReplyMessage(id: "exact-7d", dateTs: nowTs - 7 * 86_400)
    let over7d = makeNeedsReplyMessage(id: "over-7d", dateTs: nowTs - 7 * 86_400 - 1)
    let nineDays = makeNeedsReplyMessage(id: "nine-d", dateTs: nowTs - 9 * 86_400)
    let recent = makeNeedsReplyMessage(id: "recent", dateTs: nowTs - 3_600)

    let stale7 = NeedsReplySlaEngine.staleMessages(
        [recent, exactly7d, over7d, nineDays],
        olderThanDays: 7,
        now: now
    )
    #expect(stale7.map(\.id) == ["over-7d", "nine-d"])

    let stale8 = NeedsReplySlaEngine.staleMessages(
        [recent, exactly7d, over7d, nineDays],
        olderThanDays: 8,
        now: now
    )
    #expect(stale8.map(\.id) == ["nine-d"])
}

@Test func formatWaitAgeFormatsDaysHoursMinutesInEnAndZh() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs - 2 * 86_400, now: now, localeCode: "en") == "2d")
    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs - 2 * 86_400, now: now, localeCode: "zh-Hans") == "2天")

    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs - 18 * 3_600, now: now, localeCode: "en") == "18h")
    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs - 18 * 3_600, now: now, localeCode: "zh-Hans") == "18小时")

    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs - 45 * 60, now: now, localeCode: "en") == "45m")
    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs - 45 * 60, now: now, localeCode: "zh-Hans") == "45分钟")

    // Future/clock-skew timestamps clamp cleanly to 1m
    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs + 30, now: now, localeCode: "en") == "1m")
    #expect(NeedsReplySlaEngine.formatWaitAge(dateTs: nowTs + 30, now: now, localeCode: "zh-Hans") == "1分钟")
}
