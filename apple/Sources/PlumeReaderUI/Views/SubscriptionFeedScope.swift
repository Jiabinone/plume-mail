import PlumeAppCore
import PlumeReaderKit

package struct SubscriptionFeedScope {
    private let senderOptions: [SubscriptionFeedSenderOption]
    package let sourceName: String?
    package let progress: SubscriptionFeedProgress

    package var globalUnreadCount: Int {
        // 来源列表包含所有有效来源，阅读进度只统计所选范围。
        senderOptions.reduce(0) { $0 + $1.unreadCount }
    }

    package init(
        senderOptions: [SubscriptionFeedSenderOption],
        selectedSenderFilter: String?,
        progress: SubscriptionFeedProgress
    ) {
        self.senderOptions = senderOptions
        sourceName = selectedSenderFilter.map { address in
            senderOptions.first(where: { $0.normalizedAddr == address })?.displayName ?? address
        }
        self.progress = progress
    }

    package func caughtUpTitle(localeCode: String) -> String {
        if let sourceName {
            return SubscriptionFeedL10n.formatted(
                "subs_feed.empty.source_all_read.title", localeCode: localeCode, sourceName
            )
        }
        return SubscriptionFeedL10n.string("subs_feed.empty.all_read.title", localeCode: localeCode)
    }

    package func noIssuesTitle(localeCode: String) -> String {
        SubscriptionFeedL10n.string(
            sourceName == nil ? "subs_feed.empty.no_issues.title" : "subs_feed.empty.source_no_issues.title",
            localeCode: localeCode
        )
    }
}

extension SubscriptionFeedController {
    var feedScope: SubscriptionFeedScope {
        SubscriptionFeedScope(
            senderOptions: senderOptions,
            selectedSenderFilter: selectedSenderFilter,
            progress: progress
        )
    }
}
