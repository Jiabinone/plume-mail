import Testing
@testable import PlumeApp

@Suite("邮箱阅读区空状态")
struct EmptyMailboxPresentationTests {
    @Test func distinguishesAnEmptyMailboxFromAnUnselectedMessage() {
        #expect(mailbox(messageCount: 0) == .emptyMailbox)
        #expect(mailbox(messageCount: 2) == .selectMessage)
    }

    @Test func identifiesAnEmptyFilteredList() {
        #expect(mailbox(messageCount: 2, visibleMessageCount: 0) == .emptyFilteredList)
        #expect(mailbox(messageCount: 0, hasActiveFilter: true) == .emptyFilteredList)
    }

    @Test func loadingAnEmptyMailboxDoesNotClaimItIsEmpty() {
        #expect(mailbox(query: " ", isLoading: true, messageCount: 0) == .loadingMailbox)
        #expect(mailbox(isLoading: true, messageCount: 2) == .selectMessage)
    }

    @Test func searchTakesPriorityOverMailboxEmptiness() {
        #expect(mailbox(query: "receipt", isLoading: true, messageCount: 0) == .loadingSearch)
        #expect(mailbox(query: "receipt", messageCount: 0, hasActiveFilter: true) == .noMatches(remote: false))
        #expect(mailbox(query: "receipt", messageCount: 0, remote: true) == .noMatches(remote: true))
        #expect(mailbox(query: "receipt", messageCount: 2, visibleMessageCount: 0) == .emptyFilteredList)
        #expect(mailbox(query: "receipt", messageCount: 2, remote: true) == .selectMessage)
    }

    @Test func scheduledQueueUsesItsOwnLoadingAndEmptyStates() {
        #expect(EmptyMailboxPresentation.scheduled(isLoading: true, itemCount: 0) == .loadingMailbox)
        #expect(EmptyMailboxPresentation.scheduled(isLoading: false, itemCount: 0) == .emptyScheduled)
        #expect(EmptyMailboxPresentation.scheduled(isLoading: false, itemCount: 2) == .selectScheduled)
    }

    @Test func namesTheMailboxInBothSupportedLanguages() {
        #expect(EmptyMailboxPresentation.emptyTitle(mailboxName: "Trash", localeCode: "en") == "No mail in Trash")
        #expect(EmptyMailboxPresentation.emptyTitle(mailboxName: "垃圾箱", localeCode: "zh-Hans") == "「垃圾箱」暂无邮件")
    }

    private func mailbox(
        query: String = "", isLoading: Bool = false, messageCount: Int,
        visibleMessageCount: Int? = nil, hasActiveFilter: Bool = false, remote: Bool = false
    ) -> EmptyMailboxPresentation {
        EmptyMailboxPresentation.resolve(
            query: query,
            isLoading: isLoading,
            messageCount: messageCount,
            visibleMessageCount: visibleMessageCount ?? messageCount,
            hasActiveFilter: hasActiveFilter,
            remote: remote
        )
    }
}
