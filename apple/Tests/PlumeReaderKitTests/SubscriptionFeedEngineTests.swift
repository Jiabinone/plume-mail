import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

private func makeFeedMessage(
    id: String,
    accountId: String = "acct-1",
    folderPath: String = "INBOX",
    subject: String,
    fromName: String? = nil,
    fromAddr: String,
    dateTs: Int64 = 1_760_000_000,
    snippet: String = "Clean editorial newsletter summary.",
    isRead: Bool = false,
    isStarred: Bool = false,
    isDraft: Bool = false,
    isMuted: Bool = false,
    unsubscribeUrl: String? = "https://example.com/unsub",
    unsubscribeOneClick: Bool = true
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: folderPath,
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: [EmailAddress(name: "Reader", address: "reader@example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: isRead,
        isStarred: isStarred,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false,
        category: .newsletters,
        unsubscribeUrl: unsubscribeUrl,
        unsubscribeOneClick: unsubscribeOneClick,
        isMuted: isMuted
    )
}

private func makeSubscription(
    addr: String,
    name: String? = nil,
    accountId: String = "acct-1",
    unsubscribedAtTs: Int64? = nil,
    unsubscribeUrl: String? = "https://example.com/unsub",
    unsubscribeOneClick: Bool = true
) -> SubscriptionSenderSummary {
    SubscriptionSenderSummary(
        senderAddr: addr,
        senderName: name,
        accountId: accountId,
        category: .newsletters,
        totalCount: 8,
        recent30dCount: 4,
        unreadCount: 2,
        readRatePct: 75,
        isInactive: false,
        latestMessageId: "latest-\(addr)",
        latestSubject: "Latest Issue",
        latestDateTs: 1_760_000_500,
        unsubscribeUrl: unsubscribeUrl,
        unsubscribeOneClick: unsubscribeOneClick,
        unsubscribedAtTs: unsubscribedAtTs
    )
}

@Test func feedExcludesUnsubscribedSendersAndDeduplicates() {
    let activeSub = makeSubscription(addr: "digest@swiftweekly.io", name: "Swift Weekly")
    let unsubSub = makeSubscription(
        addr: "spam@noisy.io",
        name: "Noisy Digest",
        unsubscribedAtTs: 1_760_000_100
    )

    let messages = [
        makeFeedMessage(id: "m1", subject: "Swift 6.2 Concurrency", fromAddr: "digest@swiftweekly.io", dateTs: 100),
        makeFeedMessage(id: "m1", subject: "Duplicate Swift 6.2", fromAddr: "digest@swiftweekly.io", dateTs: 100),
        makeFeedMessage(id: "m2", subject: "Should Be Excluded", fromAddr: "SPAM@NOISY.IO", dateTs: 200),
        makeFeedMessage(id: "m3", subject: "Draft Issue", fromAddr: "digest@swiftweekly.io", dateTs: 300, isDraft: true),
        makeFeedMessage(id: "m4", subject: "Muted Issue", fromAddr: "digest@swiftweekly.io", dateTs: 350, isMuted: true),
        makeFeedMessage(id: "m5", folderPath: "Trash", subject: "Deleted Issue", fromAddr: "digest@swiftweekly.io", dateTs: 400),
        makeFeedMessage(id: "m6", subject: "Indie Mac Dev #42", fromName: "Indie Mac", fromAddr: "hello@indiemac.io", dateTs: 150),
    ]

    let feed = SubscriptionFeedEngine.buildFeed(
        messages: messages,
        subscriptions: [activeSub, unsubSub]
    )

    #expect(feed.map(\.id) == ["m6", "m1"])
    #expect(feed.last?.senderName == "Swift Weekly")
}

@Test func feedFilteringAndSortingDeterministic() {
    let messages = [
        makeFeedMessage(id: "a1", subject: "Design Issue", fromName: "Beta Design", fromAddr: "beta@design.io", dateTs: 300, isRead: true),
        makeFeedMessage(id: "a2", subject: "Alpha Old", fromName: "Alpha Tech", fromAddr: "alpha@tech.io", dateTs: 100, isRead: false),
        makeFeedMessage(id: "a3", subject: "Alpha New", fromName: "Alpha Tech", fromAddr: "alpha@tech.io", dateTs: 400, isRead: false),
        makeFeedMessage(id: "a4", subject: "Gamma Unread", fromName: "Gamma AI", fromAddr: "gamma@ai.io", dateTs: 200, isRead: false),
    ]

    let newestUnread = SubscriptionFeedEngine.buildFeed(
        messages: messages,
        subscriptions: [],
        unreadOnly: true,
        sort: .newest
    )
    #expect(newestUnread.map(\.id) == ["a3", "a4", "a2"])

    let bySenderAll = SubscriptionFeedEngine.buildFeed(
        messages: messages,
        subscriptions: [],
        unreadOnly: false,
        sort: .sender
    )
    #expect(bySenderAll.map(\.id) == ["a3", "a2", "a1", "a4"])

    let filteredAlpha = SubscriptionFeedEngine.buildFeed(
        messages: messages,
        subscriptions: [],
        unreadOnly: false,
        senderFilter: "ALPHA@TECH.IO",
        sort: .newest
    )
    #expect(filteredAlpha.map(\.id) == ["a3", "a2"])
}

@Test func readingTimeEstimationSupportsLatinAndCJK() {
    #expect(SubscriptionFeedEngine.estimateReadingMinutes(for: "") == 1)
    #expect(SubscriptionFeedEngine.estimateReadingMinutes(for: "Short dispatch") == 1)

    let latinLong = Array(repeating: "architecture", count: 660).joined(separator: " ")
    #expect(SubscriptionFeedEngine.estimateReadingMinutes(for: latinLong) == 3)

    let cjkLong = String(repeating: "架构演进", count: 300) // 1200 CJK chars -> 1200 / 400 = 3 min
    #expect(SubscriptionFeedEngine.estimateReadingMinutes(for: cjkLong) == 3)

    #expect(SubscriptionFeedEngine.formattedReadingTime(minutes: 3, localeCode: "en") == "3 min read")
    #expect(SubscriptionFeedEngine.formattedReadingTime(minutes: 3, localeCode: "zh-Hans") == "约 3 分钟")
}

@Test func excerptCleanupStripsBoilerplateAndQuotedReplies() {
    let raw = """
    View in browser
    ---
    Today we explore SQLite WAL checkpoints and SwiftUI rendering speed.
    > Quoted previous thread line
    Manage your preferences or unsubscribe anytime.
    点此退订此通讯

    On Mon, Jan 1, Alice wrote:
    Should not appear after reply header.
    """

    let cleanedBody = SubscriptionFeedEngine.cleanBodyText(raw)
    #expect(cleanedBody == "Today we explore SQLite WAL checkpoints and SwiftUI rendering speed.")

    let longParagraph = Array(repeating: "newsletter", count: 80).joined(separator: " ")
    let excerpt = SubscriptionFeedEngine.cleanExcerpt(longParagraph, maxLength: 60)
    #expect(excerpt.count <= 60)
    #expect(excerpt.hasSuffix("…"))

    let html = "<style>.x{color:red}</style><p>First <a href=\"https://example.com\"><strong>insight</strong></a>.</p><p>Unsubscribe here</p><p>Second <em>paragraph</em>.</p>"
    let extracted = SubscriptionFeedEngine.plainTextFromHtml(html)
    #expect(extracted == "First insight.\nSecond paragraph.")
}

@Test func progressAndSenderOptionsCalculation() {
    let emptyProgress = SubscriptionFeedEngine.progress(for: [])
    #expect(emptyProgress.totalCount == 0)
    #expect(emptyProgress.readCount == 0)
    #expect(emptyProgress.unreadCount == 0)
    #expect(emptyProgress.ratio == 0.0)
    #expect(!emptyProgress.isAllCaughtUp)

    let messages = [
        makeFeedMessage(id: "1", subject: "One", fromName: "Alpha", fromAddr: "a@io.com", dateTs: 300, isRead: true),
        makeFeedMessage(id: "2", subject: "Two", fromName: "Alpha", fromAddr: "a@io.com", dateTs: 200, isRead: false),
        makeFeedMessage(id: "3", subject: "Three", fromName: "Beta", fromAddr: "b@io.com", dateTs: 100, isRead: true),
    ]
    let feed = SubscriptionFeedEngine.buildFeed(messages: messages, subscriptions: [])
    let partial = SubscriptionFeedEngine.progress(for: feed)
    #expect(partial.totalCount == 3)
    #expect(partial.readCount == 2)
    #expect(partial.unreadCount == 1)
    #expect(!partial.isAllCaughtUp)
    #expect(abs(partial.ratio - (2.0 / 3.0)) < 0.0001)

    let options = SubscriptionFeedEngine.senderOptions(from: feed)
    #expect(options.count == 2)
    #expect(options.first?.normalizedAddr == "a@io.com")
    #expect(options.first?.unreadCount == 1)
    #expect(options.first?.issueCount == 2)

    let allReadMessages = messages.map { msg -> MessageSummary in
        var copy = msg
        copy.isRead = true
        return copy
    }
    let completed = SubscriptionFeedEngine.progress(
        for: SubscriptionFeedEngine.buildFeed(messages: allReadMessages, subscriptions: [])
    )
    #expect(completed.isAllCaughtUp)
    #expect(completed.ratio == 1.0)
}

@Test func subscriptionFeedL10nParityAndPlaceholders() {
    let enKeys = Set(SubscriptionFeedL10n.enTable.keys)
    let zhKeys = Set(SubscriptionFeedL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(SubscriptionFeedL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = SubscriptionFeedL10n.string(key, localeCode: "en")
        let zh = SubscriptionFeedL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)

        let enPercentCount = en.components(separatedBy: "%lld").count - 1
        let zhPercentCount = zh.components(separatedBy: "%lld").count - 1
        #expect(enPercentCount == zhPercentCount)
    }

    for mode in SubscriptionHubMode.allCases {
        #expect(!mode.localizedTitle(localeCode: "en").isEmpty)
        #expect(!mode.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }

    for sort in SubscriptionFeedSort.allCases {
        #expect(!sort.localizedTitle(localeCode: "en").isEmpty)
        #expect(!sort.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }

    for bodyMode in SubscriptionFeedBodyMode.allCases {
        #expect(!bodyMode.localizedTitle(localeCode: "en").isEmpty)
        #expect(!bodyMode.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    #expect(SubscriptionFeedBodyMode.allCases == [.cleanText, .richHtml])
    #expect(SubscriptionFeedL10n.enTable["subs_feed.body_mode.clean"] != nil)
    #expect(SubscriptionFeedL10n.enTable["subs_feed.body_mode.rich_html"] != nil)
    #expect(SubscriptionFeedL10n.enTable["subs_feed.body_mode.picker_a11y"] != nil)
}

@Test func resolvedRichHtmlPrefersSanitizedAndFiltersBlankOrEmptyTagHtml() {
    #expect(SubscriptionFeedEngine.resolvedRichHtml(sanitizedHtml: nil, rawHtml: nil) == nil)
    #expect(!SubscriptionFeedEngine.hasRichHtmlBody(sanitizedHtml: nil, rawHtml: nil))

    let whitespaceOnly = "   \n\t  "
    let emptyTagsOnly = "<!-- track --><style>body{margin:0}</style><div><p>&nbsp;</p><br/></div>"
    #expect(SubscriptionFeedEngine.resolvedRichHtml(sanitizedHtml: whitespaceOnly, rawHtml: emptyTagsOnly) == nil)
    #expect(!SubscriptionFeedEngine.hasRichHtmlBody(sanitizedHtml: whitespaceOnly, rawHtml: emptyTagsOnly))

    let sanitized = "  <article><h2>Issue #148</h2><p>Hello</p></article>  "
    let raw = "<article><h2>Raw</h2><script>alert(1)</script></article>"
    #expect(
        SubscriptionFeedEngine.resolvedRichHtml(sanitizedHtml: sanitized, rawHtml: raw)
            == "<article><h2>Issue #148</h2><p>Hello</p></article>"
    )
    #expect(SubscriptionFeedEngine.hasRichHtmlBody(sanitizedHtml: sanitized, rawHtml: raw))

    // Falls back to rawHtml when sanitizedHtml is nil or pure empty tags.
    #expect(
        SubscriptionFeedEngine.resolvedRichHtml(sanitizedHtml: emptyTagsOnly, rawHtml: raw)
            == raw
    )
    #expect(SubscriptionFeedEngine.hasRichHtmlBody(sanitizedHtml: nil, rawHtml: raw))
}
