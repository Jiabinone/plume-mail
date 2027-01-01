import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeCandidate(
    senderAddress: String,
    displayName: String = "",
    domain: String? = nil,
    messageCount: UInt64 = 1,
    latestSubject: String = "",
    latestSnippet: String = "",
    latestReceivedAt: Int64 = 1_767_100_000
) -> ScreenerCandidate {
    let resolvedDomain = domain ?? (senderAddress.split(separator: "@").last.map(String.init) ?? "")
    return ScreenerCandidate(
        senderAddress: senderAddress,
        displayName: displayName,
        domain: resolvedDomain,
        messageCount: messageCount,
        latestMessageId: "acct:INBOX:\(senderAddress)",
        latestSubject: latestSubject,
        latestSnippet: latestSnippet,
        latestReceivedAt: latestReceivedAt
    )
}

@Test func intentClassificationAcrossSenderPatternsAndSubjects() {
    let billing = makeCandidate(
        senderAddress: "billing@acme.io",
        displayName: "Acme Billing",
        latestSubject: "Your October Invoice",
        latestSnippet: "Amount due $49.00"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: billing) == .receiptBilling)

    let shippingOrder = makeCandidate(
        senderAddress: "shipping_notification@orders.apple.com",
        displayName: "Apple Store",
        latestSubject: "Your shipment is on the way",
        latestSnippet: "Order W123456789"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: shippingOrder) == .receiptBilling)

    let newsletter = makeCandidate(
        senderAddress: "digest@designweekly.io",
        displayName: "Design Weekly",
        latestSubject: "Issue #148: Spatial UI",
        latestSnippet: "Click here to unsubscribe"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: newsletter) == .newsletterBulk)

    let marketingPromo = makeCandidate(
        senderAddress: "offers@marketing.navicat.com.cn",
        displayName: "Navicat",
        latestSubject: "Limited Time 30% Off",
        latestSnippet: "Upgrade your database workspace"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: marketingPromo) == .newsletterBulk)

    let automatedNoReply = makeCandidate(
        senderAddress: "no-reply@github.com",
        displayName: "GitHub",
        latestSubject: "[GitHub] Security alert",
        latestSnippet: "A new SSH key was added"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: automatedNoReply) == .automatedNoReply)

    let automatedUpdates = makeCandidate(
        senderAddress: "updates@acme.io",
        displayName: "Acme Platform",
        latestSubject: "Workspace status update",
        latestSnippet: "Deployment completed"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: automatedUpdates) == .automatedNoReply)

    let personalHuman = makeCandidate(
        senderAddress: "marcus.vance@pipelineboost.io",
        displayName: "Marcus Vance",
        latestSubject: "Quick question about Q4 architecture",
        latestSnippet: "Are you free for a 15-min coffee chat?"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: personalHuman) == .personal)

    // Guard against false substring match on personal names like "bill@"
    let personalBill = makeCandidate(
        senderAddress: "bill.adams@acme.io",
        displayName: "Bill Adams",
        latestSubject: "Lunch tomorrow?",
        latestSnippet: "Let's catch up at noon"
    )
    #expect(ScreenerBatchEngine.classifyIntent(for: personalBill) == .personal)
}

@Test func domainGroupingMergesCorporateDomainsAndIsolatesConsumerDomains() {
    let acmeBilling = makeCandidate(
        senderAddress: "billing@ACME.io",
        displayName: "Acme Billing",
        domain: "ACME.io",
        messageCount: 3,
        latestSubject: "Invoice #101",
        latestReceivedAt: 1_767_100_200
    )
    let acmeUpdates = makeCandidate(
        senderAddress: "updates@acme.io",
        displayName: "Acme Updates",
        domain: "acme.io",
        messageCount: 2,
        latestSubject: "Weekly Release",
        latestReceivedAt: 1_767_100_300
    )
    let betaOne = makeCandidate(
        senderAddress: "noreply@beta.dev",
        displayName: "Beta Bot",
        domain: "beta.dev",
        messageCount: 5,
        latestSubject: "Build succeeded"
    )
    let betaTwo = makeCandidate(
        senderAddress: "digest@beta.dev",
        displayName: "Beta Digest",
        domain: "beta.dev",
        messageCount: 4,
        latestSubject: "Issue #5"
    )
    let gmail1 = makeCandidate(
        senderAddress: "alice.wu@gmail.com",
        displayName: "Alice Wu",
        domain: "gmail.com",
        messageCount: 6,
        latestSubject: "Coffee?"
    )
    let gmail2 = makeCandidate(
        senderAddress: "bob.lee@gmail.com",
        displayName: "Bob Lee",
        domain: "gmail.com",
        messageCount: 1,
        latestSubject: "Docs link"
    )
    let qq1 = makeCandidate(
        senderAddress: "chen@qq.com",
        displayName: "Chen",
        domain: "qq.com",
        messageCount: 2,
        latestSubject: "Hi"
    )
    let netease1 = makeCandidate(
        senderAddress: "wang@163.com",
        displayName: "Wang",
        domain: "163.com",
        messageCount: 1,
        latestSubject: "Hello"
    )
    let icloud1 = makeCandidate(
        senderAddress: "pat@icloud.com",
        displayName: "Pat",
        domain: "icloud.com",
        messageCount: 1,
        latestSubject: "Photos"
    )
    let outlook1 = makeCandidate(
        senderAddress: "sam@outlook.com",
        displayName: "Sam",
        domain: "outlook.com",
        messageCount: 1,
        latestSubject: "Meeting"
    )

    let groups = ScreenerBatchEngine.groupByDomain(candidates: [
        gmail1, acmeBilling, betaOne, qq1, acmeUpdates, gmail2, betaTwo, netease1, icloud1, outlook1,
    ])

    // Multi-sender corporate domains come first, ordered by candidate count desc (tie=2),
    // then totalMessageCount desc (beta.dev=9 > acme.io=5).
    #expect(groups.count == 8)
    #expect(groups[0].id == "beta.dev")
    #expect(groups[0].domain == "beta.dev")
    #expect(groups[0].isConsumerDomain == false)
    #expect(groups[0].candidates.count == 2)
    #expect(groups[0].totalMessageCount == 9)

    #expect(groups[1].id == "acme.io")
    #expect(groups[1].domain == "acme.io")
    #expect(groups[1].isConsumerDomain == false)
    #expect(groups[1].candidates.count == 2)
    #expect(groups[1].totalMessageCount == 5)
    #expect(groups[1].candidates.map(\.senderAddress) == ["updates@acme.io", "billing@ACME.io"])

    // Consumer domains must NEVER be merged together into one group.
    let consumerGroups = groups.filter(\.isConsumerDomain)
    #expect(consumerGroups.count == 6)
    #expect(consumerGroups.allSatisfy { $0.candidates.count == 1 })
    #expect(consumerGroups.allSatisfy { $0.id.hasPrefix("personal:") })
    #expect(Set(consumerGroups.map(\.id)).contains("personal:alice.wu@gmail.com"))
    #expect(Set(consumerGroups.map(\.id)).contains("personal:bob.lee@gmail.com"))
}

@Test func searchAndFilterCombinationsAndBulkFeedSelection() {
    let acmeUpdates = makeCandidate(
        senderAddress: "updates@acme.io",
        displayName: "Acme Updates",
        domain: "acme.io",
        latestSubject: "Changelog v2.1"
    )
    let acmeHuman = makeCandidate(
        senderAddress: "sarah@acme.io",
        displayName: "Sarah Lin",
        domain: "acme.io",
        latestSubject: "Partnership intro"
    )
    let newsletter = makeCandidate(
        senderAddress: "digest@designweekly.io",
        displayName: "Design Weekly",
        domain: "designweekly.io",
        latestSubject: "Issue #42"
    )
    let receipt = makeCandidate(
        senderAddress: "billing@cloudops.io",
        displayName: "CloudOps",
        domain: "cloudops.io",
        latestSubject: "Monthly Invoice"
    )
    let gmailFriend = makeCandidate(
        senderAddress: "alex@gmail.com",
        displayName: "Alex Chen",
        domain: "gmail.com",
        latestSubject: "Weekend hike?"
    )

    let all = [acmeUpdates, acmeHuman, newsletter, receipt, gmailFriend]

    // .all
    #expect(ScreenerBatchEngine.filter(candidates: all, filter: .all, searchQuery: "").count == 5)

    // .multiSenderDomains excludes single-sender domains & consumer domains
    let multi = ScreenerBatchEngine.filter(candidates: all, filter: .multiSenderDomains, searchQuery: "")
    #expect(multi.map(\.senderAddress) == ["updates@acme.io", "sarah@acme.io"])

    // .multiSenderDomains combined with searchQuery still knows acme.io is multi-sender
    let multiSearch = ScreenerBatchEngine.filter(candidates: all, filter: .multiSenderDomains, searchQuery: "sarah")
    #expect(multiSearch.map(\.senderAddress) == ["sarah@acme.io"])

    // .bulkOrAutomated includes newsletterBulk + automatedNoReply, excludes receiptBilling & personal
    let bulk = ScreenerBatchEngine.filter(candidates: all, filter: .bulkOrAutomated, searchQuery: "")
    #expect(bulk.map(\.senderAddress) == ["updates@acme.io", "digest@designweekly.io"])

    // .personal includes only personal senders
    let personal = ScreenerBatchEngine.filter(candidates: all, filter: .personal, searchQuery: "")
    #expect(personal.map(\.senderAddress) == ["sarah@acme.io", "alex@gmail.com"])

    // bulkFeedCandidates matches .newsletterBulk and .automatedNoReply
    let bulkFeed = ScreenerBatchEngine.bulkFeedCandidates(from: all)
    #expect(bulkFeed.map(\.senderAddress) == ["updates@acme.io", "digest@designweekly.io"])

    // Reviewed decisions search
    let decisions = [
        ScreenerDecisionRecord(
            senderAddress: "billing@stripe.com",
            displayName: "Stripe Billing",
            decision: .approvedPrimary,
            decidedAt: 1_767_000_000
        ),
        ScreenerDecisionRecord(
            senderAddress: "deals@flashpromo.example",
            displayName: "FlashPromo",
            decision: .screenedOut,
            decidedAt: 1_767_000_100
        ),
    ]
    let filteredDecisions = ScreenerBatchEngine.filterDecisions(decisions, searchQuery: "stripe")
    #expect(filteredDecisions.map(\.senderAddress) == ["billing@stripe.com"])
}

@Test func screenerBatchL10nEnAndZhParity() {
    let enKeys = Set(ScreenerBatchL10n.enTable.keys)
    let zhKeys = Set(ScreenerBatchL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(ScreenerBatchL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ScreenerBatchL10n.enTable[key]!
        let zhVal = ScreenerBatchL10n.zhHansTable[key]!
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

    for intent in ScreenerSenderIntent.allCases {
        #expect(!intent.localizedTitle(localeCode: "en").isEmpty)
        #expect(!intent.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for filter in ScreenerPendingFilter.allCases {
        #expect(!filter.localizedTitle(localeCode: "en").isEmpty)
        #expect(!filter.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for mode in ScreenerViewMode.allCases {
        #expect(!mode.localizedTitle(localeCode: "en").isEmpty)
        #expect(!mode.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}
