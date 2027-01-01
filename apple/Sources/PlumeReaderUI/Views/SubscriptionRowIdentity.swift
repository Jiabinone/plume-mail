import Foundation
import PlumeModels

package struct SubscriptionRowIdentity {
    package let title: String
    package let secondaryAddress: String?
    package let accessibilityLabel: String

    package init(_ sender: SubscriptionSenderSummary) {
        let name = sender.displayName
        let address = sender.senderAddr
        if name.caseInsensitiveCompare(address) == .orderedSame {
            title = address
            secondaryAddress = nil
            accessibilityLabel = address
        } else {
            title = name
            secondaryAddress = address
            accessibilityLabel = "\(name), \(address)"
        }
    }
}

package enum SubscriptionRowSelection {
    case single(isSelected: Bool)
    case bulk(isChecked: Bool)

    package var isSingleSelected: Bool {
        if case let .single(isSelected) = self { return isSelected }
        return false
    }

    package var bulkChecked: Bool? {
        if case let .bulk(isChecked) = self { return isChecked }
        return nil
    }

    package var isHighlighted: Bool { bulkChecked ?? isSingleSelected }
}

package struct SubscriptionFilterCounts {
    private let all: Int
    private let inactive: Int
    private let unsubscribed: Int

    package static func description(for count: Int, localeCode: String) -> String {
        L10n.format(
            count == 1 ? "subscriptions.header.count.one" : "subscriptions.header.count",
            localeCode: localeCode, Int64(count)
        )
    }

    package init(_ senders: [SubscriptionSenderSummary]) {
        all = senders.count
        inactive = senders.count { $0.isInactive && !$0.isUnsubscribed }
        unsubscribed = senders.count { $0.isUnsubscribed }
    }

    package subscript(filter: SubscriptionFilter) -> Int {
        switch filter {
        case .all: all
        case .inactive: inactive
        case .unsubscribed: unsubscribed
        }
    }
}
