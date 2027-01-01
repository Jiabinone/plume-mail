import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeSentMessage(
    id: String,
    subject: String = "Q1 Partnership Proposal",
    fromAddr: String = "jiabin@studio.example.com",
    to: [EmailAddress] = [EmailAddress(name: "Elena Rostova", address: "elena@partner.dev")],
    dateTs: Int64,
    followUpAtTs: Int64? = nil,
    threadId: String? = nil,
    messageIdHeader: String? = "<sent-1@studio.example.com>"
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "Sent",
        uid: 1,
        messageIdHeader: messageIdHeader,
        threadId: threadId ?? "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: "Jiabin Feng", address: fromAddr),
        to: to,
        dateTs: dateTs,
        snippet: "Sent message test snippet",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        followUpAtTs: followUpAtTs
    )
}

@Test func sentReplyRadarL10nEnAndZhParity() {
    let enKeys = Set(SentReplyRadarL10n.enTable.keys)
    let zhKeys = Set(SentReplyRadarL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = SentReplyRadarL10n.enTable[key]!
        let zhVal = SentReplyRadarL10n.zhHansTable[key]!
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

    #expect(SentReplyRadarL10n.string("sent.radar.shortcut.nav_badge", localeCode: "en") == "↑/↓")
    #expect(SentReplyRadarL10n.string("sent.radar.shortcut.nav_badge", localeCode: "zh-Hans") == "↑/↓")
}

@Test func classifySentStatusBoundaries() {
    let now = Date(timeIntervalSince1970: 1_767_200_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let recent47h = makeSentMessage(id: "recent-47h", dateTs: nowTs - 47 * 3_600)
    #expect(SentReplyRadarEngine.classify(recent47h, threadCount: 1, now: now) == .awaitingRecent)

    let exact48h = makeSentMessage(id: "exact-48h", dateTs: nowTs - 48 * 3_600)
    #expect(SentReplyRadarEngine.classify(exact48h, threadCount: 1, now: now) == .awaitingRecent)

    let overdue49h = makeSentMessage(id: "overdue-49h", dateTs: nowTs - 49 * 3_600)
    #expect(SentReplyRadarEngine.classify(overdue49h, threadCount: 1, now: now) == .awaitingOverdue)

    let customThreshold = SentReplyRadarEngine.classify(
        recent47h,
        threadCount: 1,
        now: now,
        overdueThresholdHours: 24
    )
    #expect(customThreshold == .awaitingOverdue)

    let tracked = makeSentMessage(
        id: "tracked",
        dateTs: nowTs - 96 * 3_600,
        followUpAtTs: nowTs + 86_400
    )
    #expect(SentReplyRadarEngine.classify(tracked, threadCount: 1, now: now) == .tracking)

    let repliedAndTracked = makeSentMessage(
        id: "replied",
        dateTs: nowTs - 96 * 3_600,
        followUpAtTs: nowTs + 86_400
    )
    #expect(SentReplyRadarEngine.classify(repliedAndTracked, threadCount: 2, now: now) == .replied)
}

@Test func summarizeSentMessagesAcrossAllBuckets() {
    let now = Date(timeIntervalSince1970: 1_767_200_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let overdue = makeSentMessage(id: "s-overdue", dateTs: nowTs - 4 * 86_400)
    let recent = makeSentMessage(id: "s-recent", dateTs: nowTs - 6 * 3_600)
    let tracked = makeSentMessage(id: "s-tracked", dateTs: nowTs - 2 * 86_400, followUpAtTs: nowTs + 86_400)
    let replied = makeSentMessage(id: "s-replied", dateTs: nowTs - 2 * 86_400, threadId: "thread-replied")

    let summary = SentReplyRadarEngine.summarize(
        [overdue, recent, tracked, replied],
        threadCounts: ["thread-replied": 2],
        now: now
    )

    #expect(summary == SentReplyRadarSummary(all: 4, awaiting: 2, overdue: 1, tracking: 1, replied: 1))
    #expect(summary.count(for: .all) == 4)
    #expect(summary.count(for: .awaiting) == 2)
    #expect(summary.count(for: .tracking) == 1)
    #expect(summary.count(for: .replied) == 1)
}

@Test func filterAndSortOldestUnansweredAndNewest() {
    let now = Date(timeIntervalSince1970: 1_767_200_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let overdueOldest = makeSentMessage(id: "b-overdue-old", dateTs: nowTs - 5 * 86_400)
    let overdueNewer = makeSentMessage(id: "a-overdue-new", dateTs: nowTs - 3 * 86_400)
    let recentOldest = makeSentMessage(id: "c-recent-old", dateTs: nowTs - 12 * 3_600)
    let recentNewer = makeSentMessage(id: "d-recent-new", dateTs: nowTs - 2 * 3_600)
    let tracked = makeSentMessage(id: "e-tracked", dateTs: nowTs - 4 * 86_400, followUpAtTs: nowTs + 86_400)
    let replied = makeSentMessage(id: "f-replied", dateTs: nowTs - 1 * 86_400, threadId: "thread-replied")

    let input = [replied, recentNewer, tracked, overdueNewer, recentOldest, overdueOldest]
    let counts = ["thread-replied": 2]

    let oldestUnanswered = SentReplyRadarEngine.filterAndSort(
        input,
        filter: .all,
        sort: .oldestUnanswered,
        threadCounts: counts,
        now: now
    )
    #expect(
        oldestUnanswered.map(\.id) == [
            "b-overdue-old",
            "a-overdue-new",
            "c-recent-old",
            "d-recent-new",
            "e-tracked",
            "f-replied",
        ]
    )

    let awaitingOnly = SentReplyRadarEngine.filterAndSort(
        input,
        filter: .awaiting,
        sort: .oldestUnanswered,
        threadCounts: counts,
        now: now
    )
    #expect(awaitingOnly.map(\.id) == ["b-overdue-old", "a-overdue-new", "c-recent-old", "d-recent-new"])

    let trackingOnly = SentReplyRadarEngine.filterAndSort(
        input,
        filter: .tracking,
        sort: .oldestUnanswered,
        threadCounts: counts,
        now: now
    )
    #expect(trackingOnly.map(\.id) == ["e-tracked"])

    let repliedOnly = SentReplyRadarEngine.filterAndSort(
        input,
        filter: .replied,
        sort: .oldestUnanswered,
        threadCounts: counts,
        now: now
    )
    #expect(repliedOnly.map(\.id) == ["f-replied"])

    let newestAll = SentReplyRadarEngine.filterAndSort(
        input,
        filter: .all,
        sort: .newestSent,
        threadCounts: counts,
        now: now
    )
    #expect(
        newestAll.map(\.id) == [
            "d-recent-new",
            "c-recent-old",
            "f-replied",
            "a-overdue-new",
            "e-tracked",
            "b-overdue-old",
        ]
    )
}

@Test func statusBadgeLabelsEnAndZh() {
    let now = Date(timeIntervalSince1970: 1_767_200_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let overdue3d = makeSentMessage(id: "d3", dateTs: nowTs - 3 * 86_400)
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: overdue3d, now: now, localeCode: "en") == "Awaiting · 3d")
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: overdue3d, now: now, localeCode: "zh-Hans") == "等待回复 · 3天")

    let recent6h = makeSentMessage(id: "h6", dateTs: nowTs - 6 * 3_600)
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: recent6h, now: now, localeCode: "en") == "Awaiting · 6h")
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: recent6h, now: now, localeCode: "zh-Hans") == "等待回复 · 6小时")

    let justNow = makeSentMessage(id: "now", dateTs: nowTs - 120)
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: justNow, now: now, localeCode: "en") == "Awaiting · Just now")
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: justNow, now: now, localeCode: "zh-Hans") == "等待回复 · 刚刚")

    let tracked = makeSentMessage(id: "trk", dateTs: nowTs - 86_400, followUpAtTs: nowTs + 86_400)
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: tracked, now: now, localeCode: "en") == "Tracked")
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: tracked, now: now, localeCode: "zh-Hans") == "已跟踪")

    let replied = makeSentMessage(id: "rep", dateTs: nowTs - 86_400)
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: replied, threadCount: 2, now: now, localeCode: "en") == "Replied")
    #expect(SentReplyRadarEngine.statusBadgeLabel(for: replied, threadCount: 2, now: now, localeCode: "zh-Hans") == "已回复")
}

@Test func buildNudgeDraftEnAndZhAndReDeduplication() {
    let now = Date(timeIntervalSince1970: 1_767_200_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let sentWithRe = makeSentMessage(
        id: "work:Sent:221",
        subject: "Re: Re: Enterprise Pilot Quote & SOW",
        to: [
            EmailAddress(name: "Jiabin Feng", address: "jiabin@studio.example.com"),
            EmailAddress(name: "Marcus Chen", address: "marcus.chen@acme-corp.io"),
        ],
        dateTs: nowTs - 4 * 86_400,
        messageIdHeader: "<sent-221@studio.example.com>"
    )

    let ownAddresses: Set<String> = ["jiabin@studio.example.com"]
    let enDraft = SentReplyRadarEngine.buildNudgeDraft(
        for: sentWithRe,
        localeCode: "en",
        now: now,
        ownAddresses: ownAddresses
    )
    #expect(enDraft.subject == "Re: Enterprise Pilot Quote & SOW")
    #expect(!enDraft.subject.hasPrefix("Re: Re:"))
    #expect(enDraft.recipientAddress == "marcus.chen@acme-corp.io")
    #expect(enDraft.inReplyTo == "<sent-221@studio.example.com>")
    #expect(enDraft.body.contains("Marcus"))
    #expect(enDraft.body.contains("Enterprise Pilot Quote & SOW"))
    #expect(enDraft.body.contains("4 days ago"))

    let zhDraft = SentReplyRadarEngine.buildNudgeDraft(
        for: sentWithRe,
        localeCode: "zh-Hans",
        now: now,
        ownAddresses: ownAddresses
    )
    #expect(zhDraft.subject == "Re: Enterprise Pilot Quote & SOW")
    #expect(zhDraft.recipientAddress == "marcus.chen@acme-corp.io")
    #expect(zhDraft.body.contains("Marcus"))
    #expect(zhDraft.body.contains("Enterprise Pilot Quote & SOW"))
    #expect(zhDraft.body.contains("4 天前"))
}

private actor ThreadProbeRecorder {
    private var inFlight: Int = 0
    private(set) var maxInFlight: Int = 0
    private(set) var probedIds: [String] = []

    func enter(_ id: String) {
        probedIds.append(id)
        inFlight += 1
        if inFlight > maxInFlight {
            maxInFlight = inFlight
        }
    }

    func leave() {
        inFlight -= 1
    }
}

@Test func probeThreadCountsDeduplicatesByThreadIdAndBoundsConcurrency() async {
    let nowTs: Int64 = 1_767_200_000
    var messages: [MessageSummary] = [
        makeSentMessage(id: "m-shared-1", dateTs: nowTs - 100, threadId: "th-shared"),
        makeSentMessage(id: "m-shared-2", dateTs: nowTs - 200, threadId: "th-shared"),
        makeSentMessage(id: "m-empty-1", dateTs: nowTs - 300, threadId: ""),
        makeSentMessage(id: "m-empty-2", dateTs: nowTs - 400, threadId: ""),
    ]
    for i in 0..<12 {
        messages.append(
            makeSentMessage(id: "m-uniq-\(i)", dateTs: nowTs - Int64(500 + i), threadId: "th-uniq-\(i)")
        )
    }

    let recorder = ThreadProbeRecorder()
    let counts = await SentReplyRadarEngine.probeThreadCounts(
        for: messages,
        maxConcurrency: 4
    ) { msgId in
        await recorder.enter(msgId)
        try? await Task.sleep(nanoseconds: 10_000_000)
        await recorder.leave()
        return msgId == "m-shared-1" ? 3 : 1
    }

    let probedIds = await recorder.probedIds
    let maxInFlight = await recorder.maxInFlight

    // 1 shared thread + 2 empty-threadId messages + 12 unique threads = 15 probes (not 16)
    #expect(probedIds.count == 15)
    #expect(probedIds.contains("m-shared-1"))
    #expect(!probedIds.contains("m-shared-2"))
    #expect(maxInFlight <= 4)
    #expect(maxInFlight >= 1)

    // Both messages sharing th-shared receive the resolved thread count
    #expect(counts["m-shared-1"] == 3)
    #expect(counts["m-shared-2"] == 3)
    #expect(counts["th-shared"] == 3)
    #expect(counts["m-empty-1"] == 1)
    #expect(counts["m-empty-2"] == 1)
    #expect(counts["m-uniq-0"] == 1)
}
