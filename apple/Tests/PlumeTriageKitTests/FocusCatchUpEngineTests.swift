import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeSampleMessage(
    id: String,
    fromName: String? = nil,
    fromAddress: String,
    subject: String,
    dateTs: Int64 = 1_767_100_000,
    isRead: Bool = false,
    isStarred: Bool = false,
    needsReply: Bool = false,
    isVip: Bool = false,
    category: MailCategory = .primary
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acct-1",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Me", address: "me@plume.app")],
        dateTs: dateTs,
        snippet: "Preview snippet for \(subject)",
        isRead: isRead,
        isStarred: isStarred,
        isDraft: false,
        hasAttachments: false,
        needsReply: needsReply,
        category: category,
        isVip: isVip
    )
}

@Test func focusCatchUpClassifiesPriorityTiersAndSortsDeterministically() {
    let base = Date(timeIntervalSince1970: 1_767_100_000)

    let vipMsg = makeSampleMessage(
        id: "msg-vip-flag",
        fromName: "Elena Vance",
        fromAddress: "elena@partner.io",
        subject: "Board deck review",
        isVip: true
    )
    let vipListMsg = makeSampleMessage(
        id: "msg-vip-list",
        fromName: "Marcus Chen",
        fromAddress: "Marcus.Chen@Acme.com",
        subject: "Contract redlines"
    )
    let replyMsg = makeSampleMessage(
        id: "msg-reply",
        fromName: "Priya Patel",
        fromAddress: "priya@team.dev",
        subject: "Can you confirm release window?",
        needsReply: true
    )
    let starredMsg = makeSampleMessage(
        id: "msg-starred",
        fromName: "Alex Rivera",
        fromAddress: "alex@design.co",
        subject: "Q1 roadmap notes",
        isStarred: true
    )
    let regularMsg = makeSampleMessage(
        id: "msg-regular",
        fromName: "Acme Billing",
        fromAddress: "billing@acme.com",
        subject: "December invoice ready",
        category: .updates
    )

    // Intentionally supply records out of order + one unmatched held record
    let records = [
        HeldNotificationRecord(id: "msg-regular", senderName: "Acme Billing", subject: "December invoice ready", receivedAt: base.addingTimeInterval(-60)),
        HeldNotificationRecord(id: "msg-unmatched", senderName: "GitHub", subject: "CI passed", receivedAt: base.addingTimeInterval(-30)),
        HeldNotificationRecord(id: "msg-reply", senderName: "Priya Patel", subject: "Can you confirm release window?", receivedAt: base.addingTimeInterval(-300)),
        HeldNotificationRecord(id: "msg-vip-flag", senderName: "Elena Vance", subject: "Board deck review", receivedAt: base.addingTimeInterval(-120)),
        HeldNotificationRecord(id: "msg-vip-list", senderName: "Marcus Chen", subject: "Contract redlines", receivedAt: base.addingTimeInterval(-180)),
        HeldNotificationRecord(id: "msg-starred", senderName: "Alex Rivera", subject: "Q1 roadmap notes", receivedAt: base.addingTimeInterval(-120)),
    ]

    let classified = FocusCatchUpEngine.classify(
        records: records,
        messages: [vipMsg, vipListMsg, replyMsg, starredMsg, regularMsg],
        vipAddresses: [" marcus.chen@acme.com "]
    )

    #expect(classified.count == 6)

    // Priority items come before Regular items; within each tier newest receivedAt first, id ascending tie-break
    let priorityIds = classified.filter { $0.tier == .priority }.map(\.id)
    let regularIds = classified.filter { $0.tier == .regular }.map(\.id)
    #expect(priorityIds == ["msg-starred", "msg-vip-flag", "msg-vip-list", "msg-reply"])
    #expect(regularIds == ["msg-unmatched", "msg-regular"])
    #expect(classified.map(\.id) == priorityIds + regularIds)

    // Check individual signal flags
    let byId = Dictionary(uniqueKeysWithValues: classified.map { ($0.id, $0) })
    #expect(byId["msg-vip-flag"]?.isVip == true)
    #expect(byId["msg-vip-list"]?.isVip == true)
    #expect(byId["msg-reply"]?.needsReply == true)
    #expect(byId["msg-starred"]?.isStarred == true)
    #expect(byId["msg-regular"]?.matchedSummary?.id == "msg-regular")
    #expect(byId["msg-unmatched"]?.matchedSummary == nil)
    #expect(byId["msg-unmatched"]?.tier == .regular)
}

@Test func focusCatchUpFilterSummarizeAndBatchTargetsProtectPriorityItems() {
    let base = Date(timeIntervalSince1970: 1_767_100_000)
    let messages = [
        makeSampleMessage(id: "p1", fromAddress: "vip@co.com", subject: "Urgent", isVip: true),
        makeSampleMessage(id: "p2", fromAddress: "lead@co.com", subject: "Reply needed", needsReply: true),
        makeSampleMessage(id: "r1", fromAddress: "news@digest.io", subject: "Weekly issue", category: .newsletters),
        makeSampleMessage(id: "r2", fromAddress: "alerts@cloud.io", subject: "Build succeeded", category: .updates),
    ]
    let records = [
        HeldNotificationRecord(id: "p1", senderName: "VIP", subject: "Urgent", receivedAt: base.addingTimeInterval(-100)),
        HeldNotificationRecord(id: "p2", senderName: "Lead", subject: "Reply needed", receivedAt: base.addingTimeInterval(-200)),
        HeldNotificationRecord(id: "r1", senderName: "Digest", subject: "Weekly issue", receivedAt: base.addingTimeInterval(-50)),
        HeldNotificationRecord(id: "r2", senderName: "Cloud", subject: "Build succeeded", receivedAt: base.addingTimeInterval(-80)),
    ]

    let items = FocusCatchUpEngine.classify(records: records, messages: messages)
    let summary = FocusCatchUpEngine.summarize(items)

    #expect(summary.totalCount == 4)
    #expect(summary.priorityCount == 2)
    #expect(summary.regularCount == 2)
    #expect(summary.isEmpty == false)
    #expect(summary.count(for: .all) == 4)
    #expect(summary.count(for: .priority) == 2)
    #expect(summary.count(for: .regular) == 2)

    #expect(FocusCatchUpEngine.filter(items, by: .all).map(\.id) == ["p1", "p2", "r1", "r2"])
    #expect(FocusCatchUpEngine.filter(items, by: .priority).map(\.id) == ["p1", "p2"])
    #expect(FocusCatchUpEngine.filter(items, by: .regular).map(\.id) == ["r1", "r2"])

    // Mark All Read targets respect active filter
    #expect(FocusCatchUpEngine.markAllReadTargets(in: items, filter: .all).map(\.id) == ["p1", "p2", "r1", "r2"])
    #expect(FocusCatchUpEngine.markAllReadTargets(in: items, filter: .priority).map(\.id) == ["p1", "p2"])
    #expect(FocusCatchUpEngine.markAllReadTargets(in: items, filter: .regular).map(\.id) == ["r1", "r2"])

    // Archive Regular never touches priority items
    let archiveTargets = FocusCatchUpEngine.archiveRegularTargets(in: items)
    #expect(archiveTargets.map(\.id) == ["r1", "r2"])
    #expect(archiveTargets.allSatisfy { $0.tier == .regular })

    // Empty case
    let emptySummary = FocusCatchUpEngine.summarize([])
    #expect(emptySummary.isEmpty == true)
    #expect(emptySummary.totalCount == 0)
    #expect(FocusCatchUpEngine.archiveRegularTargets(in: []).isEmpty)
}

@Test func focusCatchUpDemoSeedingBindsToMessagesAndHandlesEmptyGracefully() {
    let now = Date(timeIntervalSince1970: 1_767_200_000)

    // With rich demo messages spanning VIP, needsReply, and regular updates
    let demoMessages = [
        makeSampleMessage(id: "gmail:INBOX:101", fromName: "Sarah Lin", fromAddress: "sarah@board.co", subject: "Q4 Investor Update", isVip: true),
        makeSampleMessage(id: "gmail:INBOX:102", fromName: "David Kim", fromAddress: "david@eng.co", subject: "API Contract Sign-off", needsReply: true),
        makeSampleMessage(id: "gmail:INBOX:103", fromName: "Product Weekly", fromAddress: "weekly@product.io", subject: "Issue #142: Design systems", category: .newsletters),
        makeSampleMessage(id: "gmail:INBOX:110", fromName: "Acme Billing", fromAddress: "billing@acme.com", subject: "December invoice receipt", category: .updates),
        makeSampleMessage(id: "gmail:INBOX:111", fromName: "Promo Store", fromAddress: "deals@promo.io", subject: "Winter sale", category: .promotions),
    ]

    let seededFromMessages = FocusCatchUpEngine.demoHeldNotifications(
        messages: demoMessages,
        now: now,
        localeCode: "en"
    )
    #expect(seededFromMessages.count == 4)
    #expect(Set(seededFromMessages.map(\.id)).count == 4)
    #expect(seededFromMessages.contains(where: { $0.id == "gmail:INBOX:101" }))
    #expect(seededFromMessages.contains(where: { $0.id == "gmail:INBOX:102" }))

    let classifiedSeeded = FocusCatchUpEngine.classify(records: seededFromMessages, messages: demoMessages)
    let seededSummary = FocusCatchUpEngine.summarize(classifiedSeeded)
    #expect(seededSummary.priorityCount == 2)
    #expect(seededSummary.regularCount == 2)

    // With empty messages, gracefully seeds 4 distinct bilingual fallback records
    let fallbackEn = FocusCatchUpEngine.demoHeldNotifications(messages: [], now: now, localeCode: "en")
    let fallbackZh = FocusCatchUpEngine.demoHeldNotifications(messages: [], now: now, localeCode: "zh-Hans")
    #expect(fallbackEn.count == 4)
    #expect(fallbackZh.count == 4)
    #expect(Set(fallbackEn.map(\.id)).count == 4)
    #expect(fallbackEn[0].subject != fallbackZh[0].subject)
}

@Test func focusCatchUpL10nHasCompleteEnZhKeyAndFormatSpecifierParity() throws {
    let en = FocusCatchUpL10n.en
    let zh = FocusCatchUpL10n.zhHans

    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(zh.keys))

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in en.keys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

        let enMatches = placeholderRegex.numberOfMatches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.numberOfMatches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches == zhMatches, "Placeholder count mismatch for \(key)")
    }

    #expect(FocusCatchUpL10n.string("catchup.filter.all", localeCode: "en") == "All")
    #expect(FocusCatchUpL10n.string("catchup.filter.all", localeCode: "zh-CN") == "全部")
    #expect(FocusCatchUpL10n.format("catchup.summary.held_and_priority", localeCode: "en", Int64(4), Int64(2)) == "4 held · 2 priority")
    #expect(FocusCatchUpL10n.format("catchup.summary.held_and_priority", localeCode: "zh-Hans", Int64(4), Int64(2)) == "暂存 4 条 · 2 条优先")
}
