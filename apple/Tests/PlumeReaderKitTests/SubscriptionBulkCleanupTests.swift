import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

private func makeSender(
    addr: String,
    name: String? = nil,
    accountId: String = "acct-1",
    totalCount: UInt64 = 10,
    recent30dCount: UInt64 = 3,
    unreadCount: UInt64 = 2,
    readRatePct: UInt8 = 50,
    isInactive: Bool = false,
    latestSubject: String = "Weekly Update",
    latestDateTs: Int64 = 1_760_000_000,
    unsubscribeUrl: String? = nil,
    unsubscribeMailto: String? = nil,
    unsubscribeOneClick: Bool = false,
    unsubscribedAtTs: Int64? = nil
) -> SubscriptionSenderSummary {
    SubscriptionSenderSummary(
        senderAddr: addr,
        senderName: name,
        accountId: accountId,
        category: .newsletters,
        totalCount: totalCount,
        recent30dCount: recent30dCount,
        unreadCount: unreadCount,
        readRatePct: readRatePct,
        isInactive: isInactive,
        latestMessageId: "msg-\(addr)",
        latestSubject: latestSubject,
        latestDateTs: latestDateTs,
        unsubscribeUrl: unsubscribeUrl,
        unsubscribeMailto: unsubscribeMailto,
        unsubscribeOneClick: unsubscribeOneClick,
        unsubscribedAtTs: unsubscribedAtTs
    )
}

@Test func subscriptionEngagementTierClassification() {
    let unsub = makeSender(
        addr: "unsub@example.com",
        recent30dCount: 12,
        readRatePct: 0,
        isInactive: true,
        unsubscribedAtTs: 1_760_000_100
    )
    #expect(SubscriptionHubFilterEngine.engagementTier(for: unsub) == .unsubscribed)

    let inactiveNoisy = makeSender(
        addr: "inactive@example.com",
        recent30dCount: 2,
        readRatePct: 15,
        isInactive: true
    )
    #expect(SubscriptionHubFilterEngine.engagementTier(for: inactiveNoisy) == .noisy)

    let highVolumeLowReadNoisy = makeSender(
        addr: "blast@example.com",
        recent30dCount: 4,
        readRatePct: 19,
        isInactive: false
    )
    #expect(SubscriptionHubFilterEngine.engagementTier(for: highVolumeLowReadNoisy) == .noisy)

    let moderate = makeSender(
        addr: "mid@example.com",
        recent30dCount: 3,
        readRatePct: 59,
        isInactive: false
    )
    #expect(SubscriptionHubFilterEngine.engagementTier(for: moderate) == .moderate)

    let engaged = makeSender(
        addr: "fav@example.com",
        recent30dCount: 6,
        readRatePct: 60,
        isInactive: false
    )
    #expect(SubscriptionHubFilterEngine.engagementTier(for: engaged) == .engaged)
}

@Test func subscriptionSortOptionsProduceDeterministicOrderings() {
    let alpha = makeSender(
        addr: "alpha@news.io",
        name: "Alpha Digest",
        totalCount: 15,
        recent30dCount: 3,
        unreadCount: 1,
        readRatePct: 85,
        latestDateTs: 1_760_000_300
    )
    let beta = makeSender(
        addr: "beta@deals.io",
        name: "Beta Deals",
        totalCount: 40,
        recent30dCount: 14,
        unreadCount: 12,
        readRatePct: 5,
        isInactive: true,
        latestDateTs: 1_760_000_100
    )
    let gamma = makeSender(
        addr: "gamma@tech.io",
        name: "Gamma Weekly",
        totalCount: 20,
        recent30dCount: 14,
        unreadCount: 7,
        readRatePct: 40,
        latestDateTs: 1_760_000_200
    )
    let delta = makeSender(
        addr: "delta@design.io",
        name: "Delta Journal",
        totalCount: 8,
        recent30dCount: 1,
        unreadCount: 0,
        readRatePct: 5,
        latestDateTs: 1_760_000_400
    )

    let input = [beta, alpha, delta, gamma]

    let byRecent = SubscriptionHubFilterEngine.filterAndSort(
        input, filter: .all, query: "", sort: .recent
    )
    #expect(byRecent.map(\.senderAddr) == [
        "delta@design.io", "alpha@news.io", "gamma@tech.io", "beta@deals.io",
    ])

    // volumeDesc: recent30dCount desc, tie-break by totalCount desc (beta 40 > gamma 20)
    let byVolume = SubscriptionHubFilterEngine.filterAndSort(
        input, filter: .all, query: "", sort: .volumeDesc
    )
    #expect(byVolume.map(\.senderAddr) == [
        "beta@deals.io", "gamma@tech.io", "alpha@news.io", "delta@design.io",
    ])

    // lowestReadRate: readRatePct asc, tie-break by totalCount desc (beta 40 > delta 8)
    let byLowestRead = SubscriptionHubFilterEngine.filterAndSort(
        input, filter: .all, query: "", sort: .lowestReadRate
    )
    #expect(byLowestRead.map(\.senderAddr) == [
        "beta@deals.io", "delta@design.io", "gamma@tech.io", "alpha@news.io",
    ])

    let byUnread = SubscriptionHubFilterEngine.filterAndSort(
        input, filter: .all, query: "", sort: .unreadDesc
    )
    #expect(byUnread.map(\.senderAddr) == [
        "beta@deals.io", "gamma@tech.io", "alpha@news.io", "delta@design.io",
    ])

    let byName = SubscriptionHubFilterEngine.filterAndSort(
        input, filter: .all, query: "", sort: .nameAsc
    )
    #expect(byName.map(\.senderAddr) == [
        "alpha@news.io", "beta@deals.io", "delta@design.io", "gamma@tech.io",
    ])
}

@Test func subscriptionSearchSupportsMultiTokenCaseInsensitiveAndCjkQueries() {
    let s1 = makeSender(
        addr: "digest@designweekly.io",
        name: "Design Weekly",
        latestSubject: "Issue #148: Spatial UI Patterns"
    )
    let s2 = makeSender(
        addr: "promo@shopnow.cn",
        name: "云端精选促销",
        latestSubject: "本周限时五折专享活动"
    )
    let s3 = makeSender(
        addr: "alerts@cloudweekly.example",
        name: "Cloud Weekly",
        isInactive: true,
        latestSubject: "Kubernetes 1.32 Release Notes"
    )
    let all = [s1, s2, s3]

    // Case-insensitive across sender name + subject tokens
    let r1 = SubscriptionHubFilterEngine.filterAndSort(
        all, filter: .all, query: "  DESIGN   spatial ", sort: .recent
    )
    #expect(r1.map(\.senderAddr) == ["digest@designweekly.io"])

    // Address token match
    let r2 = SubscriptionHubFilterEngine.filterAndSort(
        all, filter: .all, query: "cloudweekly.example kubernetes", sort: .recent
    )
    #expect(r2.map(\.senderAddr) == ["alerts@cloudweekly.example"])

    // Chinese query matching displayName + subject
    let r3 = SubscriptionHubFilterEngine.filterAndSort(
        all, filter: .all, query: "云端 五折", sort: .recent
    )
    #expect(r3.map(\.senderAddr) == ["promo@shopnow.cn"])

    // Combined with .inactive filter
    let r4 = SubscriptionHubFilterEngine.filterAndSort(
        all, filter: .inactive, query: "weekly", sort: .recent
    )
    #expect(r4.map(\.senderAddr) == ["alerts@cloudweekly.example"])
}

@Test func inactiveSelectableAddressesAndBulkStats() {
    let active = makeSender(
        addr: "active@example.com",
        totalCount: 5,
        unreadCount: 1,
        isInactive: false,
        unsubscribeOneClick: true
    )
    let inactiveOneClick = makeSender(
        addr: "noisy1@example.com",
        totalCount: 12,
        unreadCount: 10,
        isInactive: true,
        unsubscribeUrl: "https://example.com/unsub",
        unsubscribeOneClick: true
    )
    let inactiveManual = makeSender(
        addr: "noisy2@example.com",
        totalCount: 8,
        unreadCount: 8,
        isInactive: true,
        unsubscribeUrl: "https://example.com/prefs",
        unsubscribeOneClick: false
    )
    let alreadyUnsub = makeSender(
        addr: "gone@example.com",
        totalCount: 20,
        unreadCount: 15,
        isInactive: true,
        unsubscribeOneClick: true,
        unsubscribedAtTs: 1_760_000_000
    )

    let senders = [active, inactiveOneClick, inactiveManual, alreadyUnsub]
    let inactiveSelectable = SubscriptionHubFilterEngine.inactiveSelectableAddresses(in: senders)
    #expect(inactiveSelectable == Set(["noisy1@example.com", "noisy2@example.com"]))

    let stats = SubscriptionHubFilterEngine.selectionStats(
        for: senders,
        selectedAddresses: Set(["noisy1@example.com", "noisy2@example.com", "gone@example.com"])
    )
    #expect(stats == SubscriptionBulkSelectionStats(
        selectedCount: 3,
        totalMessageCount: 40,
        unreadMessageCount: 33,
        oneClickUnsubscribeCount: 1
    ))
}

@Test func autoArchiveRuleDeduplicationAndCreation() {
    let sender = makeSender(
        addr: "Promo@Brand.IO",
        name: "Brand Promo",
        accountId: "acct-work"
    )
    let existingOther = MailRule(
        id: "r1",
        name: "Other",
        conditions: [RuleCondition(field: .from, op: .contains, value: "someone@else.io")],
        actions: [RuleAction(kind: .archive)]
    )
    let existingSameNoArchive = MailRule(
        id: "r2",
        name: "Star Only",
        conditions: [RuleCondition(field: .from, op: .contains, value: "promo@brand.io")],
        actions: [RuleAction(kind: .star)]
    )
    #expect(
        SubscriptionHubFilterEngine.existingAutoArchiveRule(
            for: sender.senderAddr,
            in: [existingOther, existingSameNoArchive]
        ) == nil
    )

    let draft = SubscriptionHubFilterEngine.makeAutoArchiveRule(
        for: sender,
        priority: 120,
        localeCode: "en"
    )
    #expect(draft.enabled)
    #expect(draft.accountId == "acct-work")
    #expect(draft.matchMode == .all)
    #expect(draft.priority == 120)
    #expect(draft.conditions == [RuleCondition(field: .from, op: .contains, value: "promo@brand.io")])
    #expect(draft.actions == [RuleAction(kind: .archive), RuleAction(kind: .markRead)])

    let matched = SubscriptionHubFilterEngine.existingAutoArchiveRule(
        for: sender.senderAddr,
        in: [existingOther, draft]
    )
    #expect(matched != nil)
}

@Test func subscriptionBulkCleanupL10nKeysParityAndTitles() {
    let enKeys = Set(SubscriptionBulkCleanupL10n.enTable.keys)
    let zhKeys = Set(SubscriptionBulkCleanupL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(SubscriptionBulkCleanupL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = SubscriptionBulkCleanupL10n.string(key, localeCode: "en")
        let zh = SubscriptionBulkCleanupL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)
    }

    for sort in SubscriptionSortOption.allCases {
        #expect(!sort.localizedTitle(localeCode: "en").isEmpty)
        #expect(!sort.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }

    for tier in [
        SubscriptionEngagementTier.unsubscribed,
        .noisy,
        .moderate,
        .engaged,
    ] {
        #expect(!tier.localizedTitle(localeCode: "en").isEmpty)
        #expect(!tier.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}
