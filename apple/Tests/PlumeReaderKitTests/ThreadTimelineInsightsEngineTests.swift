import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Test func threadTimelineL10nEnAndZhParityAndPlaceholdersMatch() {
    let enKeys = Set(ThreadTimelineInsightsL10n.enTable.keys)
    let zhKeys = Set(ThreadTimelineInsightsL10n.zhHansTable.keys)

    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(ThreadTimelineInsightsL10n.allKeys == Array(enKeys).sorted())

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ThreadTimelineInsightsL10n.enTable[key]!
        let zhVal = ThreadTimelineInsightsL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty ZH value for \(key)")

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

    #expect(ThreadTimelineInsightsL10n.string("thread.timeline.filter.all", localeCode: "en") == "All")
    #expect(ThreadTimelineInsightsL10n.string("thread.timeline.filter.all", localeCode: "zh-Hans") == "全部")
    #expect(
        ThreadTimelineInsightsL10n.formatted("thread.timeline.filter.unread_with_count", localeCode: "en", Int64(3))
            == "Unread (3)"
    )
    #expect(
        ThreadTimelineInsightsL10n.formatted("thread.timeline.filter.unread_with_count", localeCode: "zh-Hans", Int64(3))
            == "未读 (3)"
    )
}

private func makeThreadMessage(
    id: String,
    subject: String = "Q2 Roadmap Alignment",
    fromName: String? = nil,
    fromAddr: String,
    dateTs: Int64,
    snippet: String = "Snippet text",
    isRead: Bool = true,
    hasAttachments: Bool = false,
    isVip: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-roadmap",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: [EmailAddress(name: "Team", address: "team@studio.example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: isRead,
        isStarred: false,
        isDraft: false,
        hasAttachments: hasAttachments,
        needsReply: false,
        isVip: isVip
    )
}

@Test func metricsComputesCountsAndDeduplicatesAndSortsParticipants() {
    let messages = [
        makeThreadMessage(
            id: "m3",
            fromName: "Alice Lin",
            fromAddr: "Alice@Studio.Example.com ",
            dateTs: 1_767_200_300,
            snippet: "Latest notes attached",
            isRead: false,
            hasAttachments: true
        ),
        makeThreadMessage(
            id: "m1",
            fromName: nil,
            fromAddr: "alice@studio.example.com",
            dateTs: 1_767_200_100,
            snippet: "Initial proposal",
            isRead: true,
            hasAttachments: true
        ),
        makeThreadMessage(
            id: "m2",
            fromName: "Bob Chen",
            fromAddr: "bob@partner.dev",
            dateTs: 1_767_200_200,
            snippet: "Reviewed API contract",
            isRead: false,
            hasAttachments: false
        ),
        makeThreadMessage(
            id: "m4",
            fromName: "Carol Wu",
            fromAddr: "carol@partner.dev",
            dateTs: 1_767_200_400,
            snippet: "Looks good",
            isRead: true,
            hasAttachments: false
        ),
    ]

    let metrics = ThreadTimelineInsightsEngine.metrics(
        for: messages,
        vipAddresses: ["BOB@PARTNER.DEV"]
    )

    #expect(metrics.totalCount == 4)
    #expect(metrics.unreadCount == 2)
    #expect(metrics.attachmentMessageCount == 2)
    #expect(metrics.earliestDateTs == 1_767_200_100)
    #expect(metrics.latestDateTs == 1_767_200_400)
    #expect(metrics.spanDurationSeconds == 300)

    // Alice has 2 messages (first); Carol & Bob each have 1, Carol is more recent (400 > 200)
    #expect(metrics.participants.map(\.normalizedEmail) == [
        "alice@studio.example.com",
        "carol@partner.dev",
        "bob@partner.dev",
    ])
    #expect(metrics.participants[0].displayName == "Alice Lin")
    #expect(metrics.participants[0].messageCount == 2)
    #expect(metrics.participants[0].unreadCount == 1)
    #expect(metrics.participants[0].latestDateTs == 1_767_200_300)
    #expect(metrics.participants[0].isVip == false)

    #expect(metrics.participants[2].isVip == true)
    #expect(metrics.participants[2].unreadCount == 1)

    let emptyMetrics = ThreadTimelineInsightsEngine.metrics(for: [])
    #expect(emptyMetrics.totalCount == 0)
    #expect(emptyMetrics.unreadCount == 0)
    #expect(emptyMetrics.attachmentMessageCount == 0)
    #expect(emptyMetrics.participants.isEmpty)
    #expect(emptyMetrics.earliestDateTs == nil)
    #expect(emptyMetrics.latestDateTs == nil)
    #expect(emptyMetrics.spanDurationSeconds == 0)
}

@Test func filterSupportsModesParticipantQueryAndCombinedAndLogic() {
    let messages = [
        makeThreadMessage(
            id: "m3",
            subject: "Re: Architecture Review",
            fromName: "Alice Lin",
            fromAddr: "alice@studio.example.com",
            dateTs: 300,
            snippet: "Attached final benchmark PDF",
            isRead: false,
            hasAttachments: true
        ),
        makeThreadMessage(
            id: "m1",
            subject: "Architecture Review",
            fromName: "Alice Lin",
            fromAddr: "alice@studio.example.com",
            dateTs: 100,
            snippet: "Kickoff notes",
            isRead: true,
            hasAttachments: false
        ),
        makeThreadMessage(
            id: "m2",
            subject: "Re: Architecture Review",
            fromName: "Bob Chen",
            fromAddr: "bob@partner.dev",
            dateTs: 200,
            snippet: "Latency budget looks solid",
            isRead: false,
            hasAttachments: false
        ),
        makeThreadMessage(
            id: "m4",
            subject: "Re: Architecture Review - Signoff",
            fromName: "Carol Wu",
            fromAddr: "carol@partner.dev",
            dateTs: 400,
            snippet: "Signed off on spec",
            isRead: true,
            hasAttachments: true
        ),
    ]

    // Default preserves chronological order
    let all = ThreadTimelineInsightsEngine.filter(messages, state: .default)
    #expect(all.map(\.id) == ["m1", "m2", "m3", "m4"])
    #expect(ThreadTimelineFilterState.default.isActive == false)

    // Unread mode
    var unreadState = ThreadTimelineFilterState(mode: .unread)
    #expect(unreadState.isActive == true)
    #expect(ThreadTimelineInsightsEngine.filter(messages, state: unreadState).map(\.id) == ["m2", "m3"])

    // WithAttachments mode
    let attachmentsState = ThreadTimelineFilterState(mode: .withAttachments)
    #expect(ThreadTimelineInsightsEngine.filter(messages, state: attachmentsState).map(\.id) == ["m3", "m4"])

    // Participant filter (case-insensitive + trimmed)
    let participantState = ThreadTimelineFilterState(participantAddress: " ALICE@STUDIO.EXAMPLE.COM ")
    #expect(participantState.isActive == true)
    #expect(ThreadTimelineInsightsEngine.filter(messages, state: participantState).map(\.id) == ["m1", "m3"])

    // Query matching sender name, email, subject, snippet (case-insensitive)
    #expect(
        ThreadTimelineInsightsEngine.filter(
            messages,
            state: ThreadTimelineFilterState(query: "  latency ")
        ).map(\.id) == ["m2"]
    )
    #expect(
        ThreadTimelineInsightsEngine.filter(
            messages,
            state: ThreadTimelineFilterState(query: "SIGNOFF")
        ).map(\.id) == ["m4"]
    )
    #expect(
        ThreadTimelineInsightsEngine.filter(
            messages,
            state: ThreadTimelineFilterState(query: "bob@partner")
        ).map(\.id) == ["m2"]
    )

    // Combined AND logic: unread + participant Alice + query "benchmark"
    let combined = ThreadTimelineFilterState(
        mode: .unread,
        participantAddress: "alice@studio.example.com",
        query: "BENCHMARK"
    )
    #expect(ThreadTimelineInsightsEngine.filter(messages, state: combined).map(\.id) == ["m3"])

    // Reset clears all active filters
    unreadState.query = "latency"
    unreadState.participantAddress = "bob@partner.dev"
    unreadState.reset()
    #expect(unreadState == .default)
    #expect(unreadState.isActive == false)
}

@Test func exportMarkdownDigestFormatsChronologicallyInEnAndZhAndHandlesEmpty() {
    let gmt8 = TimeZone(secondsFromGMT: 8 * 3600)!
    #expect(ThreadTimelineInsightsEngine.exportMarkdownDigest(messages: [], localeCode: "en", timeZone: gmt8) == "")
    #expect(ThreadTimelineInsightsEngine.exportMarkdownDigest(messages: [], localeCode: "zh-Hans", timeZone: gmt8) == "")

    let messages = [
        makeThreadMessage(
            id: "m2",
            subject: "Re: Q2 Launch Checklist",
            fromName: "Bob Chen",
            fromAddr: "bob@partner.dev",
            dateTs: 1_767_200_400,
            snippet: "Uploaded final deck\nand checklist.",
            isRead: false,
            hasAttachments: true
        ),
        makeThreadMessage(
            id: "m1",
            subject: "Q2 Launch Checklist",
            fromName: "Alice Lin",
            fromAddr: "alice@studio.example.com",
            dateTs: 1_767_200_000,
            snippet: "Let's align on launch dates.",
            isRead: true,
            hasAttachments: false
        ),
    ]

    let enDigest = ThreadTimelineInsightsEngine.exportMarkdownDigest(
        messages: messages,
        localeCode: "en",
        timeZone: gmt8
    )
    #expect(enDigest.hasPrefix("# Q2 Launch Checklist\n"))
    #expect(enDigest.contains("Thread Digest"))
    #expect(enDigest.contains("2 messages"))
    #expect(enDigest.contains("2 participants"))
    #expect(enDigest.contains("[Attachment]"))
    #expect(enDigest.contains("Uploaded final deck and checklist."))

    // Alice (m1) must appear before Bob (m2)
    let aliceRange = enDigest.range(of: "Alice Lin")!
    let bobRange = enDigest.range(of: "Bob Chen")!
    #expect(aliceRange.lowerBound < bobRange.lowerBound)

    let zhDigest = ThreadTimelineInsightsEngine.exportMarkdownDigest(
        messages: messages,
        localeCode: "zh-Hans",
        timeZone: gmt8
    )
    #expect(zhDigest.contains("会话纪要"))
    #expect(zhDigest.contains("2 封邮件"))
    #expect(zhDigest.contains("2 位参与者"))
    #expect(zhDigest.contains("[附件]"))
}

@Test func metricsAndDigestHandleMissingNamesAndEmptySubjectsGracefully() {
    let gmt8 = TimeZone(secondsFromGMT: 8 * 3600)!
    let messages = [
        makeThreadMessage(
            id: "m1",
            subject: "   ",
            fromName: "   ",
            fromAddr: "solo@example.com",
            dateTs: 1_767_200_000,
            snippet: "  ",
            isRead: true,
            hasAttachments: false,
            isVip: true
        )
    ]

    let metrics = ThreadTimelineInsightsEngine.metrics(for: messages)
    #expect(metrics.participants.count == 1)
    #expect(metrics.participants[0].displayName == "solo@example.com")
    #expect(metrics.participants[0].isVip == true)

    let enDigest = ThreadTimelineInsightsEngine.exportMarkdownDigest(
        messages: messages,
        localeCode: "en",
        timeZone: gmt8
    )
    #expect(enDigest.hasPrefix("# (No Subject)\n"))
    #expect(enDigest.contains("**solo@example.com**"))
    #expect(!enDigest.contains("(`solo@example.com`)"))
    #expect(!enDigest.hasSuffix(": "))

    let zhDigest = ThreadTimelineInsightsEngine.exportMarkdownDigest(
        messages: messages,
        localeCode: "zh-Hans",
        timeZone: gmt8
    )
    #expect(zhDigest.hasPrefix("# (无主题)\n"))
}



