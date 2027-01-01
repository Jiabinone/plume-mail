import Foundation
import PlumeModels
import PlumeReaderKit

package enum FeedActionContext {
    package struct BulkRead {
        package let title: String
        package let scope: String
        package let scopeIdentity: String
        package let isDisabled: Bool

        package init(
            items: [SubscriptionFeedItem],
            sourceName: String?,
            sourceAddress: String?,
            isMarking: Bool,
            localeCode: String
        ) {
            // 与批量标读回调使用同一份当前列表，筛选项的统计不参与计数。
            let unreadCount = items.count { !$0.isRead }
            isDisabled = unreadCount == 0 || isMarking
            if isMarking {
                title = SubscriptionFeedL10n.string("subs_feed.action.marking_all_read", localeCode: localeCode)
            } else if unreadCount == 0 {
                title = SubscriptionFeedL10n.string("subs_feed.action.no_unread", localeCode: localeCode)
            } else {
                title = SubscriptionFeedL10n.formatted("subs_feed.action.mark_all_read", localeCode: localeCode, Int64(unreadCount))
            }
            scope = sourceName ?? SubscriptionFeedL10n.string("subs_feed.filter.all_senders", localeCode: localeCode)
            scopeIdentity = FeedActionContext.sourceIdentity(name: scope, address: sourceAddress, localeCode: localeCode)
        }
    }

    package struct Issue {
        package let subject: String
        private let source: String
        private let localeCode: String

        package init(item: SubscriptionFeedItem, localeCode: String) {
            self.localeCode = localeCode
            subject = item.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? L10n.string("common.no_subject", localeCode: localeCode) : item.subject
            source = FeedActionContext.sourceIdentity(name: item.senderName, address: item.senderAddr, localeCode: localeCode)
        }

        package func actionLabel(_ action: String) -> String {
            SubscriptionFeedL10n.formatted("subs_feed.action.issue_target", localeCode: localeCode, action, subject, source)
        }

        package func unsubscribeLabel(_ action: String) -> String {
            SubscriptionFeedL10n.formatted("subs_feed.action.source_target", localeCode: localeCode, action, source)
        }
    }

    private static func sourceIdentity(name: String, address: String?, localeCode: String) -> String {
        guard let address, !address.isEmpty else { return name }
        guard !name.isEmpty, name.caseInsensitiveCompare(address) != .orderedSame else { return address }
        return SubscriptionFeedL10n.formatted("subs_feed.source.identity", localeCode: localeCode, name, address)
    }
}
