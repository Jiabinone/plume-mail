import PlumeModels
import PlumeReaderKit

package enum SubscriptionSenderSelection {
    package struct Snapshot: Equatable {
        package let sourceAddresses: [String]
        package let visibleAddresses: [String]
        package let selectedAddress: String?
        package let filter: SubscriptionFilter
        package let query: String
        package let sort: SubscriptionSortOption
        package let mode: SubscriptionHubMode
        package let isMultiSelectMode: Bool
        package let isWaitingForSenders: Bool

        package init(
            sourceAddresses: [String],
            visibleAddresses: [String],
            selectedAddress: String?,
            filter: SubscriptionFilter,
            query: String,
            sort: SubscriptionSortOption,
            mode: SubscriptionHubMode,
            isMultiSelectMode: Bool,
            isWaitingForSenders: Bool
        ) {
            self.sourceAddresses = sourceAddresses
            self.visibleAddresses = visibleAddresses
            self.selectedAddress = selectedAddress
            self.filter = filter
            self.query = query
            self.sort = sort
            self.mode = mode
            self.isMultiSelectMode = isMultiSelectMode
            self.isWaitingForSenders = isWaitingForSenders
        }
    }

    package struct Update {
        package let selectedAddress: String?
        package let revealAddress: String?
    }

    package static func reconcile(from previous: Snapshot?, to current: Snapshot) -> Update {
        guard current.mode == .manage, !current.isWaitingForSenders else {
            return Update(selectedAddress: current.selectedAddress, revealAddress: nil)
        }

        let preferredAddress = preferredAddress(from: previous, to: current)
        let selectedAddress: String? = if let preferredAddress, current.visibleAddresses.contains(preferredAddress) {
            preferredAddress
        } else {
            current.visibleAddresses.first
        }

        let shouldReveal = !current.isMultiSelectMode && (
            previous?.mode != .manage
                || previous?.isMultiSelectMode == true
                || previous?.visibleAddresses.isEmpty == true
                || previous?.filter != current.filter
                || previous?.query != current.query
                || previous?.sort != current.sort
                || selectedAddress != preferredAddress
        )
        return Update(selectedAddress: selectedAddress, revealAddress: shouldReveal ? selectedAddress : nil)
    }

    private static func preferredAddress(from previous: Snapshot?, to current: Snapshot) -> String? {
        // 数据加载会按原始顺序补选；原选择失效时改用界面排序后的第一行。
        if let previous,
           previous.sourceAddresses != current.sourceAddresses,
           current.selectedAddress == current.sourceAddresses.first,
           previous.selectedAddress.map({ !current.sourceAddresses.contains($0) }) ?? true {
            return previous.selectedAddress
        }
        return current.selectedAddress
    }
}
