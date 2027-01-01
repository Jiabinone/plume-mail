import PlumeModels
import PlumeReaderKit
@testable import PlumeReaderUI
import Testing

@Suite struct SubscriptionBulkReviewTests {
    @Test func zeroAndOneSenderMatchTheSelectedAddresses() {
        let source = sender("news@example.com", messages: 4)
        let empty = SubscriptionBulkReview(senders: [source], visibleSenders: [source], selectedAddresses: [])
        #expect(empty.visibleRows.isEmpty)
        #expect(empty.hiddenRows.isEmpty)
        #expect(empty.stats.selectedCount == 0)
        #expect(empty.stats.totalMessageCount == 0)

        let selected = SubscriptionBulkReview(
            senders: [source], visibleSenders: [source], selectedAddresses: [source.senderAddr]
        )
        #expect(selected.visibleRows.map(\.id) == ["news@example.com"])
        #expect(selected.visibleRows.first?.messageCount == 4)
        #expect(selected.stats.selectedCount == 1)
        #expect(selected.stats.totalMessageCount == 4)
    }

    @Test func sameNameSourcesRetainFullAddressesAcrossFilteringAndSorting() {
        let newsletter = sender("news@example.com", messages: 4)
        let promotions = sender("deals@promo.example.com", messages: 7)
        let unrelated = sender("other@example.com", messages: 10)
        let sources = [newsletter, promotions, unrelated]
        let selectedAddresses = Set([newsletter.senderAddr, promotions.senderAddr])
        let sorted = SubscriptionBulkReview(
            senders: sources,
            visibleSenders: [promotions, unrelated, newsletter],
            selectedAddresses: selectedAddresses
        )
        #expect(sorted.visibleRows.map(\.identity.title) == ["Atelier Goods", "Atelier Goods"])
        #expect(sorted.visibleRows.map(\.identity.secondaryAddress) == ["deals@promo.example.com", "news@example.com"])

        let filtered = SubscriptionBulkReview(
            senders: sources, visibleSenders: [newsletter], selectedAddresses: selectedAddresses
        )
        #expect(filtered.visibleRows.map(\.id) == ["news@example.com"])
        #expect(filtered.hiddenRows.map(\.id) == ["deals@promo.example.com"])
        #expect(filtered.hiddenRows.first?.messageCount == 7)
        #expect(filtered.selectedSenders.map(\.senderAddr) == ["news@example.com", "deals@promo.example.com"])
        #expect(filtered.stats.selectedCount == 2)
        #expect(filtered.stats.totalMessageCount == 11)
    }

    @Test func removedSourcesDoNotAppearInTheActionsOrReview() {
        let source = sender("news@example.com", messages: 4)
        let review = SubscriptionBulkReview(
            senders: [source], visibleSenders: [], selectedAddresses: ["expired@example.com", source.senderAddr]
        )
        #expect(review.selectedSenders.map(\.senderAddr) == ["news@example.com"])
        #expect(review.hiddenRows.map(\.id) == ["news@example.com"])
        #expect(review.stats.selectedCount == 1)
        #expect(review.stats.totalMessageCount == 4)
    }

    @Test func leavingSelectionAndRefreshingSourcesKeepEachWindowIndependent() {
        let newsletter = sender("news@example.com", messages: 4)
        let promotions = sender("deals@example.com", messages: 7)
        var firstWindow = SubscriptionHubScope()
        var secondWindow = SubscriptionHubScope()
        firstWindow.toggleBulkSelection()
        secondWindow.toggleBulkSelection()
        firstWindow.selectedAddresses = [newsletter.senderAddr, promotions.senderAddr]
        secondWindow.selectedAddresses = [promotions.senderAddr]

        firstWindow.retainSelection(in: [newsletter])
        firstWindow.retainSelection(in: [newsletter, promotions])
        #expect(firstWindow.selectedAddresses == ["news@example.com"])

        firstWindow.endBulkSelection()
        #expect(!firstWindow.isSelecting)
        #expect(firstWindow.selectedAddresses.isEmpty)
        #expect(secondWindow.isSelecting)
        #expect(secondWindow.selectedAddresses == ["deals@example.com"])
    }

    @Test func anEarlierBatchResultCannotClearANewSelection() throws {
        var scope = SubscriptionHubScope()
        scope.toggleBulkSelection()
        let firstSession = try #require(scope.bulkSession)
        scope.toggleBulkSelection()
        scope.toggleBulkSelection()
        let currentSession = try #require(scope.bulkSession)
        scope.selectedAddresses = ["news@example.com"]
        let success = SubscriptionBulkActionResult(processedCount: 1, failedCount: 0, archivedMessagesTotal: 4)

        scope.completeBulkAction(success, session: firstSession)
        #expect(scope.selectedAddresses == ["news@example.com"])

        scope.completeBulkAction(success, session: currentSession)
        #expect(scope.isSelecting)
        #expect(scope.selectedAddresses.isEmpty)
    }

    @Test func reviewCopyMatchesInBothLanguages() {
        #expect(Set(SubscriptionBulkCleanupL10n.enTable.keys) == Set(SubscriptionBulkCleanupL10n.zhHansTable.keys))
        #expect(SubscriptionBulkCleanupL10n.string("subs_bulk.review.title", localeCode: "en") == "Selected Senders")
        #expect(SubscriptionBulkCleanupL10n.string("subs_bulk.review.title", localeCode: "zh-Hans") == "已选发件人")
        #expect(SubscriptionBulkCleanupL10n.formatted("subs_bulk.review.message_count.one", localeCode: "en", UInt64(1)) == "1 message")
        #expect(SubscriptionBulkCleanupL10n.formatted("subs_bulk.review.message_count", localeCode: "zh-Hans", UInt64(7)) == "7 封邮件")
    }

    private func sender(_ address: String, messages: UInt64) -> SubscriptionSenderSummary {
        SubscriptionSenderSummary(
            senderAddr: address,
            senderName: "Atelier Goods",
            accountId: "demo",
            totalCount: messages,
            recent30dCount: messages,
            unreadCount: 0,
            readRatePct: 100,
            isInactive: false,
            latestMessageId: address,
            latestSubject: "Newsletter",
            latestDateTs: 1
        )
    }
}
