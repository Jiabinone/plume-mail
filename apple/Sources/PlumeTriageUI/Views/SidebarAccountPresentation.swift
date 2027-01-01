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

    /// Shortens only compact strip labels. The complete name and address stay available to VoiceOver and the popover.
    package static func compactLabel(for item: AccountUnreadRollupItem) -> String {
        let name = item.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            return String(item.email.prefix(11))
        }

        let words = name.split(whereSeparator: \.isWhitespace)
        if let firstWord = words.first, words.count > 1 {
            let first = String(firstWord)
            if first.count > 10 {
                return String(first.prefix(9)) + "…"
            }
            let initials = words.dropFirst().compactMap(\.first).map(String.init).joined()
            return initials.isEmpty ? first : "\(first) \(initials)."
        }

        guard name.count > 12 else { return name }
        return String(name.prefix(11)) + "…"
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
