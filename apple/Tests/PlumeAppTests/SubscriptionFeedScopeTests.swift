import PlumeReaderKit
import PlumeReaderUI
import Testing

@Suite
struct SubscriptionFeedScopeTests {
    private let senders = [
        SubscriptionFeedSenderOption(
            normalizedAddr: "digest@cloudweekly.example", displayName: "Cloud Weekly", issueCount: 5, unreadCount: 3
        ),
        SubscriptionFeedSenderOption(
            normalizedAddr: "digest@desk.example", displayName: "The Desk", issueCount: 6, unreadCount: 5
        ),
        SubscriptionFeedSenderOption(
            normalizedAddr: "promo@cloudgear.example", displayName: "CloudGear Shop", issueCount: 1, unreadCount: 0
        )
    ]

    @Test func globalUnreadStaysAtEightAcrossSourceScopes() {
        let all = scope(sender: nil, total: 12, read: 4)
        let weekly = scope(sender: "digest@cloudweekly.example", total: 5, read: 2)
        let shop = scope(sender: "promo@cloudgear.example", total: 1, read: 1)

        #expect([all, weekly, shop].map(\.globalUnreadCount) == [8, 8, 8])
        #expect([all, weekly, shop].map(\.progress.unreadCount) == [8, 3, 0])
        #expect(weekly.sourceName == "Cloud Weekly")
        #expect(shop.sourceName == "CloudGear Shop")
        #expect(shop.progress.isAllCaughtUp)
    }

    @Test func noIssuesIsDifferentFromCaughtUp() {
        let empty = scope(sender: "empty@example.com", total: 0, read: 0)
        #expect(empty.globalUnreadCount == 8)
        #expect(empty.sourceName == "empty@example.com")
        #expect(!empty.progress.isAllCaughtUp)
        #expect(empty.noIssuesTitle(localeCode: "en") == "No Issues from This Source")
        #expect(empty.noIssuesTitle(localeCode: "zh-Hans") == "此来源暂无文章")

        let noSenders = SubscriptionFeedScope(
            senderOptions: [], selectedSenderFilter: nil, progress: .init(totalCount: 0, readCount: 0)
        )
        #expect(noSenders.globalUnreadCount == 0)
        #expect(noSenders.noIssuesTitle(localeCode: "en") == "No Newsletter Issues Yet")
    }

    @Test func caughtUpCopyNamesTheCorrectScopeInBothLanguages() {
        let all = scope(sender: nil, total: 12, read: 12)
        let shop = scope(sender: "promo@cloudgear.example", total: 1, read: 1)

        #expect(all.caughtUpTitle(localeCode: "en") == "All Newsletters Read")
        #expect(all.caughtUpTitle(localeCode: "zh-Hans") == "全部订阅文章已读")
        #expect(shop.caughtUpTitle(localeCode: "en") == "You're caught up on CloudGear Shop")
        #expect(shop.caughtUpTitle(localeCode: "zh-Hans") == "已读完 CloudGear Shop 的文章")
        #expect(Set(SubscriptionFeedL10n.enTable.keys) == Set(SubscriptionFeedL10n.zhHansTable.keys))
    }

    @Test func oneIssueHasNaturalSourceCountsAndProgress() {
        #expect(SubscriptionFeedL10n.formatted(
            "subs_feed.a11y.source_counts", localeCode: "en", Int64(0), Int64(1)
        ) == "0 unread, 1 total")
        #expect(SubscriptionFeedL10n.formatted(
            "subs_feed.a11y.progress", localeCode: "en", Int64(1), Int64(1)
        ) == "1 of 1 read")
    }

    private func scope(sender: String?, total: Int, read: Int) -> SubscriptionFeedScope {
        SubscriptionFeedScope(
            senderOptions: senders, selectedSenderFilter: sender, progress: .init(totalCount: total, readCount: read)
        )
    }
}
