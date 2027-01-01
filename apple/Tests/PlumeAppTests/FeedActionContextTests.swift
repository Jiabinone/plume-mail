import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import Testing

@Suite struct FeedActionContextTests {
    @Test func bulkMarkReadNamesTheVisibleScopeAndCountsOnlyUnreadIssues() {
        let weekly = "digest@cloudweekly.example"
        let shop = "promo@cloudgear.example"
        let items = issues(unread: 3, read: 2, address: weekly)
            + issues(unread: 5, read: 0, address: "digest@desk.example")
            + issues(unread: 0, read: 1, address: shop)

        let all = FeedActionContext.BulkRead(
            items: items, sourceName: nil, sourceAddress: nil, isMarking: false, localeCode: "en"
        )
        let source = FeedActionContext.BulkRead(
            items: items.filter { $0.senderAddr == weekly && !$0.isRead },
            sourceName: "Cloud Weekly", sourceAddress: weekly, isMarking: false, localeCode: "en"
        )
        let caughtUp = FeedActionContext.BulkRead(
            items: items.filter { $0.senderAddr == shop },
            sourceName: "CloudGear Shop", sourceAddress: shop, isMarking: false, localeCode: "zh-Hans"
        )

        #expect(all.title == "Mark 8 as Read")
        #expect(all.scope == "All Newsletters")
        #expect(!all.isDisabled)
        #expect(source.title == "Mark 3 as Read")
        #expect(source.scope == "Cloud Weekly")
        #expect(source.scopeIdentity == "Cloud Weekly (digest@cloudweekly.example)")
        #expect(!source.isDisabled)
        #expect(caughtUp.title == "暂无未读")
        #expect(caughtUp.scope == "CloudGear Shop")
        #expect(caughtUp.isDisabled)
    }

    @Test func zeroUnreadDoesNotOfferToMarkZeroMessages() {
        let empty = FeedActionContext.BulkRead(
            items: [], sourceName: nil, sourceAddress: nil, isMarking: false, localeCode: "en"
        )
        #expect(empty.title == "No Unread Issues")
        #expect(empty.isDisabled)
        let active = FeedActionContext.BulkRead(
            items: issues(unread: 1, read: 0, address: "news@example.test"),
            sourceName: nil, sourceAddress: nil, isMarking: false, localeCode: "zh-Hans"
        )
        #expect(active.title == "标为已读 (1)")
        #expect(!active.isDisabled)
    }

    @Test func bulkMarkReadKeepsTheScopeWhileBusy() {
        let busy = FeedActionContext.BulkRead(
            items: issues(unread: 1, read: 0, address: "digest@cloudweekly.example"),
            sourceName: "Cloud Weekly", sourceAddress: "digest@cloudweekly.example", isMarking: true, localeCode: "en"
        )

        #expect(busy.title == "Marking…")
        #expect(busy.scope == "Cloud Weekly")
        #expect(busy.isDisabled)
    }

    @Test func issueAndUnsubscribeActionsDistinguishSameNameSenders() throws {
        let first = try #require(issues(unread: 1, read: 0, address: "digest@cloudweekly.example").first)
        let second = try #require(issues(unread: 1, read: 0, address: "other@cloudweekly.example", subject: "  \n").first)
        let firstContext = FeedActionContext.Issue(item: first, localeCode: "en")
        let secondContext = FeedActionContext.Issue(item: second, localeCode: "zh-Hans")

        #expect(firstContext.actionLabel("Read Full Text") ==
            "Read Full Text: Cloud Weekly #214 — Zero-Downtime SQLite WAL Sharding, Cloud Weekly (digest@cloudweekly.example)")
        #expect(firstContext.unsubscribeLabel("Unsubscribe") ==
            "Unsubscribe: Cloud Weekly (digest@cloudweekly.example)")
        #expect(secondContext.actionLabel("星标") == "星标：（无主题），Cloud Weekly（other@cloudweekly.example）")
        #expect(secondContext.unsubscribeLabel("退订") == "退订：Cloud Weekly（other@cloudweekly.example）")
    }

    private func issues(
        unread: Int,
        read: Int,
        address: String,
        subject: String = "Cloud Weekly #214 — Zero-Downtime SQLite WAL Sharding"
    ) -> [SubscriptionFeedItem] {
        let messages = (0..<(unread + read)).map { index in
            MessageSummary(
                id: "\(address)-\(index)", accountId: "account", folderPath: "INBOX",
                uid: UInt32(index + 1), threadId: "thread-\(index)", subject: subject,
                from: .init(name: "Cloud Weekly", address: address), to: [], dateTs: 1, snippet: "",
                isRead: index >= unread, isStarred: false, isDraft: false, hasAttachments: false, needsReply: false
            )
        }
        return SubscriptionFeedEngine.buildFeed(messages: messages, subscriptions: [])
    }
}
