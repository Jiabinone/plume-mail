import Foundation
import PlumeTriageKit

/// Stable account ordering and overflow partition for the sidebar rollup.
package struct SidebarAccountPresentation: Sendable, Equatable {
    package let orderedItems: [AccountUnreadRollupItem]
    package let visibleItems: [AccountUnreadRollupItem]
    package let overflowItems: [AccountUnreadRollupItem]

    package static func make(
        items: [AccountUnreadRollupItem],
        selectedAccountId: String?,
        selectedFolderPath: String?,
        maximumVisibleCount: Int
    ) -> SidebarAccountPresentation {
        var seenAccountIds = Set<String>()
        let uniqueItems = items.filter { seenAccountIds.insert($0.accountId).inserted }
        let selectedIndex = uniqueItems.firstIndex { item in
            isInboxSelected(
                for: item,
                selectedAccountId: selectedAccountId,
                selectedFolderPath: selectedFolderPath
            )
        }

        let orderedItems: [AccountUnreadRollupItem]
        if let selectedIndex {
            let selectedItem = uniqueItems[selectedIndex]
            orderedItems = [selectedItem] + uniqueItems.enumerated().compactMap { index, item in
                index == selectedIndex ? nil : item
            }
        } else {
            orderedItems = uniqueItems
        }

        return partition(orderedItems, maximumVisibleCount: maximumVisibleCount)
    }

    package func limited(to count: Int) -> Self {
        Self.partition(orderedItems, maximumVisibleCount: count)
    }

    private static func partition(_ orderedItems: [AccountUnreadRollupItem], maximumVisibleCount: Int) -> Self {
        let visibleCount = min(max(0, maximumVisibleCount), orderedItems.count)
        return SidebarAccountPresentation(
            orderedItems: orderedItems,
            visibleItems: Array(orderedItems.prefix(visibleCount)),
            overflowItems: Array(orderedItems.dropFirst(visibleCount))
        )
    }

    package static func isInboxSelected(
        for item: AccountUnreadRollupItem,
        selectedAccountId: String?,
        selectedFolderPath: String?
    ) -> Bool {
        guard let selectedAccountId,
              let selectedFolderPath,
              selectedAccountId == item.accountId
        else {
            return false
        }
        let inboxPath = item.inboxFolderPath ?? "INBOX"
        return selectedFolderPath.caseInsensitiveCompare(inboxPath) == .orderedSame
    }

    /// Uses the full account name and lets SwiftUI truncate it only when the available width requires it.
    package static func displayLabel(for item: AccountUnreadRollupItem) -> String {
        let name = item.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? item.email : name
    }

    private init(
        orderedItems: [AccountUnreadRollupItem],
        visibleItems: [AccountUnreadRollupItem],
        overflowItems: [AccountUnreadRollupItem]
    ) {
        self.orderedItems = orderedItems
        self.visibleItems = visibleItems
        self.overflowItems = overflowItems
    }
}
