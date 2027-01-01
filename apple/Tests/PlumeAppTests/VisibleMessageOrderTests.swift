import Foundation
import PlumeAppCore
import PlumeModels
import Testing

@MainActor
struct VisibleMessageOrderTests {
    @Test(arguments: [SmartFolder.needsReply, .followUp, .sent, .snoozed, .drafts, .verificationCodes])
    func bothDirectionsFollowTheCurrentRenderedOrder(mailbox: SmartFolder) {
        let newest = message("newest")
        let older = message("older", daysAgo: 20)
        let hidden = message("hidden", daysAgo: 40)
        let store = AppStore()
        store.selection = .smart(mailbox)
        store.messages = [newest, older, hidden]

        let rows = [older, newest]
        store.publishVisibleMessageOrder(store.renderedMessageOrder(rows: rows, sections: nil))
        store.selectSingleMessage(nil)
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageId == older.id)
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageId == newest.id)
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageId == newest.id)
        store.selectNextMessage(delta: -1)
        #expect(store.selectedMessageId == older.id)

        let sections = MessageDateGroup.groupMessages(rows)
        store.publishVisibleMessageOrder(store.renderedMessageOrder(rows: rows, sections: sections))
        store.selectSingleMessage(hidden.id)
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageId == newest.id)
        store.selectNextMessage(delta: -1)
        #expect(store.selectedMessageId == newest.id)
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageId == older.id)
    }

    @Test func emptyVisibleGroupKeepsNavigationFromSelectingHiddenMail() {
        let store = AppStore()
        store.selection = .smart(.needsReply)
        store.messages = [message("hidden")]
        store.publishVisibleMessageOrder(store.renderedMessageOrder(rows: [], sections: nil))

        #expect(store.visibleMessageOrder?.ids.isEmpty == true)
        store.selectNextMessage(delta: 1)
        store.selectNextMessage(delta: -1)
        #expect(store.selectedMessageIds.isEmpty)
    }

    @Test func refreshedRowsAndMailboxChangesInvalidatePublishedOrder() {
        let old = message("old")
        let replacement = message("replacement")
        let store = AppStore()
        store.selection = .smart(.needsReply)
        store.messages = [old]
        let oldOrder = store.renderedMessageOrder(rows: [old], sections: nil)
        store.publishVisibleMessageOrder(oldOrder)

        store.messages = [replacement]
        store.publishVisibleMessageOrder(oldOrder)
        store.selectNextMessage(delta: 1)
        #expect(store.visibleMessageOrder == nil)
        #expect(store.selectedMessageId == nil)

        store.publishVisibleMessageOrder(store.renderedMessageOrder(rows: [replacement], sections: nil))
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageId == replacement.id)

        store.selection = .smart(.unifiedInbox)
        store.selectSingleMessage(nil)
        store.publishVisibleMessageOrder(store.renderedMessageOrder(rows: [replacement], sections: nil))
        store.selectNextMessage(delta: 1)
        #expect(store.visibleMessageOrder == nil)
        #expect(store.selectedMessageId == nil)
    }

    @Test func ordinaryInboxKeepsPinnedOrderAndExistingMultiSelectionBehavior() {
        let newest = message("newest")
        let pinned = message("pinned", daysAgo: 20, pinned: true)
        let store = AppStore()
        store.messages = [newest, pinned]
        store.selectedMessageIds = [newest.id, pinned.id]

        // The ordinary inbox can still navigate before the list first appears.
        store.selectNextMessage(delta: -1)
        #expect(store.selectedMessageIds == [pinned.id])

        let sections = MessageDateGroup.groupMessages(store.messages)
        store.publishVisibleMessageOrder(store.renderedMessageOrder(rows: store.messages, sections: sections))
        store.selectNextMessage(delta: 1)
        #expect(store.selectedMessageIds == [newest.id])
        store.selectNextMessage(delta: -1)
        #expect(store.selectedMessageIds == [pinned.id])
    }

    private func message(_ id: String, daysAgo: Int = 0, pinned: Bool = false) -> MessageSummary {
        MessageSummary(
            id: id, accountId: "test", folderPath: "INBOX", uid: 1, threadId: id,
            subject: id, from: EmailAddress(name: nil, address: "test@example.com"), to: [],
            dateTs: Int64(Date().timeIntervalSince1970) - Int64(daysAgo) * 86_400,
            snippet: "", isRead: false, isStarred: false, isDraft: false,
            hasAttachments: false, needsReply: true, isPinned: pinned
        )
    }
}
