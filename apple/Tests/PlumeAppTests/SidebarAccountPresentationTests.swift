import Testing
import PlumeTriageKit
@testable import PlumeTriageUI

@Suite("Sidebar account presentation")
struct SidebarAccountPresentationTests {
    private let items = [
        AccountUnreadRollupItem(
            accountId: "work",
            displayName: "Work",
            email: "work@example.com",
            color: .blue,
            inboxFolderPath: "INBOX",
            unreadCount: 4
        ),
        AccountUnreadRollupItem(
            accountId: "personal",
            displayName: "Personal",
            email: "me@example.com",
            color: .green,
            inboxFolderPath: "Inbox/Primary",
            unreadCount: 2
        ),
        AccountUnreadRollupItem(
            accountId: "archive",
            displayName: "Archive",
            email: "archive@example.com",
            color: .orange,
            inboxFolderPath: nil,
            unreadCount: 0
        ),
    ]

    @Test func selectedInboxAccountLeadsAndOverflowKeepsSourceOrder() {
        let presentation = SidebarAccountPresentation.make(
            items: items,
            selectedAccountId: "personal",
            selectedFolderPath: "inbox/primary",
            maximumVisibleCount: 2
        )

        #expect(presentation.orderedItems.map(\.accountId) == ["personal", "work", "archive"])
        #expect(presentation.visibleItems.map(\.accountId) == ["personal", "work"])
        #expect(presentation.overflowItems.map(\.accountId) == ["archive"])
        #expect(presentation.visibleItems.count + presentation.overflowItems.count == items.count)
    }

    @Test func nonInboxSelectionDoesNotMoveAccountAheadOfStableOrder() {
        let presentation = SidebarAccountPresentation.make(
            items: items,
            selectedAccountId: "personal",
            selectedFolderPath: "Sent",
            maximumVisibleCount: 2
        )

        #expect(presentation.orderedItems.map(\.accountId) == ["work", "personal", "archive"])
        #expect(presentation.visibleItems.map(\.accountId) == ["work", "personal"])
        #expect(presentation.overflowItems.map(\.accountId) == ["archive"])
    }

    @Test func emptyAndZeroVisibleCapacityPreserveEveryItemExactlyOnce() {
        let empty = SidebarAccountPresentation.make(
            items: [],
            selectedAccountId: nil,
            selectedFolderPath: nil,
            maximumVisibleCount: 2
        )
        #expect(empty.orderedItems.isEmpty)
        #expect(empty.visibleItems.isEmpty)
        #expect(empty.overflowItems.isEmpty)

        let allOverflow = SidebarAccountPresentation.make(
            items: items,
            selectedAccountId: nil,
            selectedFolderPath: nil,
            maximumVisibleCount: 0
        )
        #expect(allOverflow.visibleItems.isEmpty)
        #expect(allOverflow.overflowItems.map(\.accountId) == ["work", "personal", "archive"])
    }

    @Test func duplicateAccountIdsAreRemovedWithoutChangingFirstOccurrenceOrder() {
        let presentation = SidebarAccountPresentation.make(
            items: [items[0], items[1], items[0], items[2]],
            selectedAccountId: nil,
            selectedFolderPath: nil,
            maximumVisibleCount: 3
        )

        #expect(presentation.orderedItems.map(\.accountId) == ["work", "personal", "archive"])
        #expect(presentation.visibleItems.count + presentation.overflowItems.count == 3)
    }

    @Test func displayLabelKeepsFullAccountName() {
        let gmail = AccountUnreadRollupItem(
            accountId: "personal",
            displayName: "Personal Gmail",
            email: "me@example.com",
            color: .green,
            inboxFolderPath: "INBOX",
            unreadCount: 2
        )

        #expect(SidebarAccountPresentation.displayLabel(for: gmail) == "Personal Gmail")
    }
}
