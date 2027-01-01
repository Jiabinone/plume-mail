import PlumeAppCore
import PlumeModels
import Testing
@testable import PlumeApp

@MainActor
struct MessageListFilterSelectionTests {
    @Test(arguments: [SmartFolder.needsReply, .drafts, .sent, .snoozed, .followUp])
    func changingGroupClearsHiddenDetailAndKeepsVisibleSelection(mailbox: SmartFolder) {
        let hidden = message("hidden")
        let visible = message("visible")
        let store = makeStore([hidden, visible], mailbox: mailbox)
        let all = MessageListFilterSelection(mailbox: mailbox, group: "all")
        let group = MessageListFilterSelection(mailbox: mailbox, group: "group")

        select(hidden, in: store)
        #expect(group.reconcileChange(from: all, in: store, visibleIds: [visible.id]))
        expectNoDetail(in: store)
        #expect(store.selectedMessageIds.isEmpty)

        select(visible, in: store)
        #expect(group.reconcileChange(from: all, in: store, visibleIds: [visible.id]))
        #expect(store.selectedMessageId == visible.id)
        #expect(store.selectedMessageIds == [visible.id])
        #expect(store.selectedDetail?.summary == visible)
    }

    @Test func mixedBulkSelectionNeverOpensItsLastVisibleMessage() {
        let store = makeStore([], mailbox: .drafts)
        let all = MessageListFilterSelection(mailbox: .drafts, group: "all")
        let group = MessageListFilterSelection(mailbox: .drafts, group: "group")
        store.selectedMessageIds = ["hidden", "visible-a", "visible-b"]

        #expect(group.reconcileChange(from: all, in: store, visibleIds: ["visible-a", "visible-b"]))
        #expect(store.selectedMessageIds == ["visible-a", "visible-b"])
        expectNoDetail(in: store)

        #expect(group.reconcileChange(from: all, in: store, visibleIds: ["visible-a"]))
        #expect(store.selectedMessageIds.isEmpty)
        expectNoDetail(in: store)
    }

    @Test func emptyGroupAndReturnToAllDoNotReselect() {
        let selected = message("selected")
        let store = makeStore([selected], mailbox: .followUp)
        let all = MessageListFilterSelection(mailbox: .followUp, group: "all")
        let empty = MessageListFilterSelection(mailbox: .followUp, group: "empty")
        select(selected, in: store)

        #expect(empty.reconcileChange(from: all, in: store, visibleIds: []))
        #expect(all.reconcileChange(from: empty, in: store, visibleIds: [selected.id]))
        expectNoDetail(in: store)
        #expect(store.selectedMessageIds.isEmpty)
    }

    @Test func initialLocationMailboxSwitchAndRefreshPreserveTheStoreSelection() {
        let selected = message("selected")
        let store = makeStore([selected], mailbox: .needsReply)
        let current = MessageListFilterSelection(mailbox: .needsReply, group: "all")
        let other = MessageListFilterSelection(mailbox: .drafts, group: "group")
        select(selected, in: store)

        #expect(!current.reconcileChange(from: nil, in: store, visibleIds: []))
        #expect(!current.reconcileChange(from: other, in: store, visibleIds: []))
        #expect(!current.reconcileChange(from: current, in: store, visibleIds: []))
        #expect(store.selectedMessageId == selected.id)
        #expect(store.selectedDetail?.summary == selected)
    }

    private func makeStore(_ messages: [MessageSummary], mailbox: SmartFolder) -> AppStore {
        let store = AppStore()
        store.selection = .smart(mailbox)
        store.messages = messages
        return store
    }

    private func select(_ message: MessageSummary, in store: AppStore) {
        store.selectSingleMessage(message.id)
        store.selectedDetail = MessageDetail(summary: message, cc: [], textBody: "")
        store.threadMessages = [message]
    }

    private func expectNoDetail(in store: AppStore) {
        #expect(store.selectedMessageId == nil)
        #expect(store.selectedDetail == nil)
        #expect(store.threadMessages.isEmpty)
    }

    private func message(_ id: String) -> MessageSummary {
        MessageSummary(
            id: id, accountId: "test", folderPath: "INBOX", uid: 1, threadId: id,
            subject: "Test", from: EmailAddress(name: nil, address: "test@example.com"),
            to: [], dateTs: 1, snippet: "", isRead: false, isStarred: false,
            isDraft: false, hasAttachments: false, needsReply: true
        )
    }
}
