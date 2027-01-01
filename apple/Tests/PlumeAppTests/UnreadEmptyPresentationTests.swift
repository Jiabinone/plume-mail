import Testing
@testable import PlumeApp

struct UnreadEmptyPresentationTests {
    @Test func archiveCanRecoverAfterUnreadFilterHidesBothMessages() {
        #expect(!showsRecovery(unreadOnly: false, messageCount: 2))
        #expect(showsRecovery(unreadOnly: true, messageCount: 0))
        #expect(!showsRecovery(unreadOnly: false, messageCount: 2))
    }

    @Test func ordinaryEmptyMailboxAndUnreadResultsHaveNoRecoveryAction() {
        #expect(!showsRecovery(unreadOnly: false, messageCount: 0))
        #expect(!showsRecovery(unreadOnly: true, messageCount: 1))
    }

    @Test func searchAndLocalGroupsKeepTheirOwnEmptyStates() {
        #expect(!showsRecovery(query: "receipt"))
        #expect(!showsRecovery(query: "is:unread"))
        #expect(!showsRecovery(query: "is:unread", unreadOnly: false))
        #expect(!showsRecovery(hasLocalGroup: true))
    }

    @Test func loadingHidesRecoveryAndWhitespaceIsNotASearch() {
        #expect(!showsRecovery(isLoading: true))
        #expect(showsRecovery(query: " \n"))
    }

    @Test func recoveryAndToolbarCopyIsAvailableInBothLanguages() {
        #expect(UnreadEmptyPresentation.title(localeCode: "en") == "No Unread Mail")
        #expect(UnreadEmptyPresentation.title(localeCode: "zh-Hans") == "没有未读邮件")
        #expect(UnreadEmptyPresentation.showAll(localeCode: "en") == "Show All Mail")
        #expect(UnreadEmptyPresentation.showAll(localeCode: "zh-Hans") == "查看全部")
        #expect(UnreadEmptyPresentation.filterHelp(isActive: false, localeCode: "en") == "Show Unread Mail Only")
        #expect(UnreadEmptyPresentation.filterHelp(isActive: true, localeCode: "zh-Hans") == "关闭未读筛选")
    }

    private func showsRecovery(
        query: String = "",
        unreadOnly: Bool = true,
        isLoading: Bool = false,
        messageCount: Int = 0,
        hasLocalGroup: Bool = false
    ) -> Bool {
        UnreadEmptyPresentation.shouldShow(
            query: query,
            unreadOnly: unreadOnly,
            isLoading: isLoading,
            messageCount: messageCount,
            hasLocalGroup: hasLocalGroup
        )
    }
}
