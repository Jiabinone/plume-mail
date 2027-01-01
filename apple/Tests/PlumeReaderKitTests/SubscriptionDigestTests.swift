import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

private func makeDigestMessage(
    id: String,
    accountId: String = "acct-1",
    folderPath: String = "INBOX",
    subject: String,
    fromName: String? = nil,
    fromAddr: String,
    dateTs: Int64,
    snippet: String = "Clean editorial newsletter summary.",
    isRead: Bool = false,
    isDraft: Bool = false,
    isMuted: Bool = false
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
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false,
        category: .newsletters,
        unsubscribeUrl: "https://example.com/unsub",
        unsubscribeOneClick: true,
        isMuted: isMuted
    )
}

private func makeDigestSubscription(
    addr: String,
    name: String? = nil,
    accountId: String = "acct-1",
    unreadCount: UInt64 = 1,
    latestMessageId: String = "latest-msg",
    latestSubject: String = "Latest Issue",
    latestDateTs: Int64,
    unsubscribedAtTs: Int64? = nil
) -> SubscriptionSenderSummary {
    SubscriptionSenderSummary(
        senderAddr: addr,
        senderName: name,
        accountId: accountId,
        category: .newsletters,
        totalCount: 6,
        recent30dCount: 3,
        unreadCount: unreadCount,
        readRatePct: 60,
        isInactive: false,
        latestMessageId: latestMessageId,
        latestSubject: latestSubject,
        latestDateTs: latestDateTs,
        unsubscribeUrl: "https://example.com/unsub",
        unsubscribeOneClick: true,
        unsubscribedAtTs: unsubscribedAtTs
    )
}

@Test func digestL10nParityAndPlaceholders() {
    let enKeys = Set(SubscriptionDigestL10n.enTable.keys)
    let zhKeys = Set(SubscriptionDigestL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(SubscriptionDigestL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = SubscriptionDigestL10n.string(key, localeCode: "en")
        let zh = SubscriptionDigestL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)

        let enLld = en.components(separatedBy: "%lld").count - 1
        let zhLld = zh.components(separatedBy: "%lld").count - 1
        #expect(enLld == zhLld)

        let enStr = en.components(separatedBy: "%@").count - 1
        let zhStr = zh.components(separatedBy: "%@").count - 1
        #expect(enStr == zhStr)
    }

    for window in DigestIssueWindow.allCases {
        #expect(!window.localizedTitle(localeCode: "en").isEmpty)
        #expect(!window.localizedTitle(localeCode: "zh-Hans").isEmpty)
        #expect(!window.localizedIssueTitle(localeCode: "en").isEmpty)
        #expect(!window.localizedIssueTitle(localeCode: "zh-Hans").isEmpty)
    }

    for groupBy in DigestIssueGroupBy.allCases {
        #expect(!groupBy.localizedTitle(localeCode: "en").isEmpty)
        #expect(!groupBy.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }

    for bucket in DigestTopicBucket.allCases {
        #expect(!bucket.localizedTitle(localeCode: "en").isEmpty)
        #expect(!bucket.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}

@Test func digestTimeWindowAndUnreadFilteringWithFallback() {
    let now = Date(timeIntervalSince1970: 1_760_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let activeSub = makeDigestSubscription(
        addr: "swift@weekly.dev",
        name: "Swift Weekly",
        unreadCount: 1,
        latestMessageId: "sub-fallback-1",
        latestSubject: "Swift 6.2 Structured Concurrency Deep Dive",
        latestDateTs: nowTs - 3_600 // 1h ago, missing from messages array
    )
    let unsubSub = makeDigestSubscription(
        addr: "noisy@spam.io",
        name: "Noisy Spam",
        unreadCount: 2,
        latestMessageId: "unsub-msg",
        latestSubject: "Should be excluded",
        latestDateTs: nowTs - 1_800,
        unsubscribedAtTs: nowTs - 900
    )

    let messages = [
        makeDigestMessage(
            id: "m-day-unread",
            subject: "Rust 2027 Compiler Benchmark",
            fromName: "Systems Digest",
            fromAddr: "systems@rust.dev",
            dateTs: nowTs - 12 * 3_600,
            isRead: false
        ),
        makeDigestMessage(
            id: "m-day-read",
            subject: "Design Systems Tokens Update",
            fromName: "Atelier Design",
            fromAddr: "hello@design.io",
            dateTs: nowTs - 6 * 3_600,
            isRead: true
        ),
        makeDigestMessage(
            id: "m-week-unread",
            subject: "Series B AI Infra Funding Report",
            fromName: "Venture Memo",
            fromAddr: "memo@vc.com",
            dateTs: nowTs - 4 * 86_400,
            isRead: false
        ),
        makeDigestMessage(
            id: "m-month-unread",
            subject: "Fed Rate Decision & Bond Yields",
            fromName: "Macro Wire",
            fromAddr: "wire@macro.fm",
            dateTs: nowTs - 15 * 86_400,
            isRead: false
        ),
        makeDigestMessage(
            id: "m-stale",
            subject: "Ancient Newsletter",
            fromName: "Old Source",
            fromAddr: "old@archive.org",
            dateTs: nowTs - 45 * 86_400,
            isRead: false
        ),
        makeDigestMessage(
            id: "unsub-excluded",
            subject: "Unsubscribed Sender Message",
            fromName: "Noisy Spam",
            fromAddr: "NOISY@SPAM.IO",
            dateTs: nowTs - 600,
            isRead: false
        ),
    ]

    let dayUnread = SubscriptionDigestEngine.compileIssue(
        messages: messages,
        subscriptions: [activeSub, unsubSub],
        window: .day,
        groupBy: .topic,
        unreadOnly: true,
        now: now,
        localeCode: "en"
    )
    let dayIds = Set(dayUnread.sections.flatMap(\.articles).map(\.messageId))
    #expect(dayIds == Set(["m-day-unread", "sub-fallback-1"]))
    #expect(dayUnread.totalArticles == 2)
    #expect(dayUnread.totalUnread == 2)

    let weekAll = SubscriptionDigestEngine.compileIssue(
        messages: messages,
        subscriptions: [activeSub, unsubSub],
        window: .week,
        groupBy: .topic,
        unreadOnly: false,
        now: now,
        localeCode: "en"
    )
    let weekIds = Set(weekAll.sections.flatMap(\.articles).map(\.messageId))
    #expect(weekIds == Set(["m-day-unread", "m-day-read", "m-week-unread", "sub-fallback-1"]))
    #expect(weekAll.totalArticles == 4)
    #expect(weekAll.totalUnread == 3)

    let monthAll = SubscriptionDigestEngine.compileIssue(
        messages: messages,
        subscriptions: [activeSub, unsubSub],
        window: .month,
        groupBy: .sender,
        unreadOnly: false,
        now: now,
        localeCode: "zh-Hans"
    )
    let monthIds = Set(monthAll.sections.flatMap(\.articles).map(\.messageId))
    #expect(monthIds == Set(["m-day-unread", "m-day-read", "m-week-unread", "m-month-unread", "sub-fallback-1"]))
    #expect(monthAll.totalArticles == 5)
}

@Test func digestSanitizationStripsHtmlBoilerplateAndTrackingParams() {
    let cleanUrl = SubscriptionDigestEngine.stripTrackingParameters(
        from: "https://example.com/posts/swift-6?utm_source=substack&utm_medium=email&mc_eid=abc123&ref=newsletter&id=42"
    )
    #expect(cleanUrl == "https://example.com/posts/swift-6?id=42")

    let strippedAllParams = SubscriptionDigestEngine.stripTrackingParameters(
        from: "https://news.ycombinator.com/item?utm_campaign=weekly&ref=digest"
    )
    #expect(strippedAllParams == "https://news.ycombinator.com/item")

    let rawHtml = """
    <div class="header">View in browser</div>
    <p>Apple released Swift 6.2 with <strong>40% faster</strong> incremental builds on macOS.</p>
    <p>Read the full benchmark at https://swift.org/blog/6-2?utm_source=digest&amp;mc_eid=999&amp;page=2</p>
    <p>Manage your preferences or unsubscribe anytime. Privacy Policy.</p>
    <p>点此退订此通讯 · 在浏览器中查看</p>
    """

    let sanitized = SubscriptionDigestEngine.sanitizeText(rawHtml)
    #expect(!sanitized.contains("<p>"))
    #expect(!sanitized.contains("View in browser"))
    #expect(!sanitized.contains("unsubscribe"))
    #expect(!sanitized.contains("点此退订"))
    #expect(!sanitized.contains("utm_source"))
    #expect(!sanitized.contains("mc_eid"))
    #expect(sanitized.contains("https://swift.org/blog/6-2?page=2"))
    #expect(sanitized.contains("Apple released Swift 6.2 with 40% faster incremental builds on macOS."))
}

@Test func digestReadingTimeUses320CjkAnd220LatinRates() {
    #expect(SubscriptionDigestEngine.estimateReadingMinutes(for: "") == 1)
    #expect(SubscriptionDigestEngine.estimateReadingMinutes(for: "Brief note.") == 1)

    let zh640 = String(repeating: "订阅合刊", count: 160) // 640 CJK chars / 320 = 2 min
    #expect(SubscriptionDigestEngine.estimateReadingMinutes(for: zh640) == 2)

    let en440 = Array(repeating: "architecture", count: 440).joined(separator: " ") // 440 / 220 = 2 min
    #expect(SubscriptionDigestEngine.estimateReadingMinutes(for: en440) == 2)

    let mixed = zh640 + " " + en440 // 2 + 2 = 4 min
    #expect(SubscriptionDigestEngine.estimateReadingMinutes(for: mixed) == 4)
}

@Test func digestGroupingConservesTotalsAcrossSenderAndTopic() {
    let now = Date(timeIntervalSince1970: 1_760_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let messages = [
        makeDigestMessage(
            id: "g1",
            subject: "Kubernetes 1.33 Released with 25% Lower Latency",
            fromName: "Cloud Weekly",
            fromAddr: "cloud@k8s.io",
            dateTs: nowTs - 1_000,
            isRead: false
        ),
        makeDigestMessage(
            id: "g2",
            subject: "Figma Typography & Variable Fonts Guide",
            fromName: "Design Notes",
            fromAddr: "notes@figma.io",
            dateTs: nowTs - 2_000,
            isRead: true
        ),
        makeDigestMessage(
            id: "g3",
            subject: "Rust Async Ergonomics Update",
            fromName: "Cloud Weekly",
            fromAddr: "cloud@k8s.io",
            dateTs: nowTs - 3_000,
            isRead: false
        ),
        makeDigestMessage(
            id: "g4",
            subject: "Q3 Macro Treasury Yields & Fed Outlook",
            fromName: "Macro Wire",
            fromAddr: "wire@macro.fm",
            dateTs: nowTs - 4_000,
            isRead: false
        ),
    ]

    let bySender = SubscriptionDigestEngine.compileIssue(
        messages: messages,
        subscriptions: [],
        window: .week,
        groupBy: .sender,
        unreadOnly: false,
        now: now,
        localeCode: "en"
    )
    let byTopic = SubscriptionDigestEngine.compileIssue(
        messages: messages,
        subscriptions: [],
        window: .week,
        groupBy: .topic,
        unreadOnly: false,
        now: now,
        localeCode: "en"
    )

    #expect(bySender.sections.count == 3)
    #expect(byTopic.sections.count == 3)

    for issue in [bySender, byTopic] {
        #expect(issue.totalArticles == 4)
        #expect(issue.totalUnread == 3)
        #expect(issue.totalArticles == issue.sections.reduce(0) { $0 + $1.articles.count })
        #expect(issue.totalUnread == issue.sections.reduce(0) { $0 + $1.unreadCount })
        #expect(issue.totalReadingMinutes == issue.sections.reduce(0) { $0 + $1.totalMinutes })
        for section in issue.sections {
            #expect(section.unreadCount == section.articles.filter(\.isUnread).count)
            #expect(section.totalMinutes == section.articles.reduce(0) { $0 + $1.readingMinutes })
        }
    }
}

@Test func digestMarkdownAndHtmlExportsAreTrackingFreeAndXssSafe() {
    let now = Date(timeIntervalSince1970: 1_760_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let xssMsg = makeDigestMessage(
        id: "msg/100?raw=1",
        accountId: "acct-1",
        subject: "Alert <script>alert('xss')</script> & \"Quotes\"",
        fromName: "<img src=x onerror=alert(1)>Sender",
        fromAddr: "evil@example.com",
        dateTs: nowTs - 1_200,
        snippet: "Launch raised $12M with 35% growth. <script>steal()</script>",
        isRead: false
    )

    let issue = SubscriptionDigestEngine.compileIssue(
        messages: [xssMsg],
        subscriptions: [],
        window: .week,
        groupBy: .topic,
        unreadOnly: false,
        now: now,
        localeCode: "en"
    )

    let markdown = SubscriptionDigestEngine.renderMarkdown(issue: issue, localeCode: "en")
    #expect(markdown.contains("plume://message/"))
    #expect(markdown.contains("## "))
    #expect(markdown.contains(SubscriptionDigestL10n.string("subs_digest.doc.toc_heading", localeCode: "en")))

    let html = SubscriptionDigestEngine.renderPrintableHTML(issue: issue, localeCode: "en")
    #expect(html.contains("<!DOCTYPE html>"))
    #expect(!html.lowercased().contains("<script"))
    #expect(!html.lowercased().contains("<img"))
    #expect(!html.lowercased().contains("https://"))
    #expect(!html.lowercased().contains("http://"))
    #expect(html.contains("&lt;img src=x onerror=alert(1)&gt;"))
    #expect(html.contains("&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;"))
    #expect(html.contains("&amp; &quot;Quotes&quot;"))
    #expect(html.contains("plume://message/"))

    let attrMsg = makeDigestMessage(
        id: "id\" onclick=\"alert(1)",
        accountId: "acct\" onmouseover=\"alert(2)",
        subject: "Attr Escape Check",
        fromName: "Security",
        fromAddr: "sec@example.com",
        dateTs: nowTs - 600,
        snippet: "Security note."
    )
    let attrIssue = SubscriptionDigestEngine.compileIssue(messages: [attrMsg], subscriptions: [], now: now, localeCode: "en")
    let attrHtml = SubscriptionDigestEngine.renderPrintableHTML(issue: attrIssue, localeCode: "en")
    #expect(!attrHtml.contains("onclick=\""))
    #expect(!attrHtml.contains("onmouseover=\""))
}

@Test func digestDemoFixturesProduceRichBilingualIssue() {
    let now = Date(timeIntervalSince1970: 1_760_000_000)
    for locale in ["en", "zh-Hans"] {
        let fixtures = SubscriptionDigestEngine.demoIssueFixtures(now: now, localeCode: locale)
        #expect(fixtures.messages.count >= 6)
        #expect(fixtures.subscriptions.count >= 5)

        let weekIssue = SubscriptionDigestEngine.compileIssue(
            messages: fixtures.messages,
            subscriptions: fixtures.subscriptions,
            bodyTextById: fixtures.bodyTextById,
            window: .week,
            groupBy: .topic,
            unreadOnly: false,
            now: now,
            localeCode: locale
        )
        #expect(weekIssue.totalArticles >= 5)
        #expect(weekIssue.totalUnread >= 3)
        #expect(weekIssue.sections.count >= 3)
        #expect(weekIssue.totalReadingMinutes >= weekIssue.totalArticles)

        let dayIssue = SubscriptionDigestEngine.compileIssue(
            messages: fixtures.messages,
            subscriptions: fixtures.subscriptions,
            bodyTextById: fixtures.bodyTextById,
            window: .day,
            groupBy: .sender,
            unreadOnly: false,
            now: now,
            localeCode: locale
        )
        #expect(dayIssue.totalArticles >= 2)
        #expect(dayIssue.totalArticles < weekIssue.totalArticles)
    }
}
