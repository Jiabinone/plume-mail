import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI
import Testing

@MainActor
@Suite struct SubscriptionEmptyPresentationTests {
    @Test func missingSearchResultsOfferClearingAndRestoreSelectionWithinTheFilter() throws {
        let senders = [sender(named: "Alpha"), sender(named: "Weekly", isInactive: true)]
        var query = "no such sender"
        var filter = SubscriptionFilter.inactive
        let before = selection(senders, query: query, filter: filter)
        let empty = presentation(senders, query: query, filter: filter)
        #expect(empty == .noSearchResults)
        #expect(!empty.showsSelectionPrompt)

        let recovery = try #require(empty.recovery)
        recovery.apply(query: Binding(get: { query }, set: { query = $0 }),
                       filter: Binding(get: { filter }, set: { filter = $0 }))
        #expect(query.isEmpty)
        #expect(filter == .inactive)
        #expect(presentation(senders, query: query, filter: filter).showsSelectionPrompt)
        let after = selection(senders, query: query, filter: filter)
        let update = SubscriptionSenderSelection.reconcile(from: before, to: after)
        #expect(update.selectedAddress == "weekly@example.com")
        #expect(update.revealAddress == "weekly@example.com")
    }

    @Test func whitespaceOnlySearchCanReturnFromAnEmptyFilterToAll() throws {
        let senders = [sender(named: "Weekly")]
        var query = " \t\n "
        var filter = SubscriptionFilter.unsubscribed
        let empty = presentation(senders, query: query, filter: filter)
        #expect(empty == .noFilterResults)
        #expect(!empty.showsSelectionPrompt)

        let recovery = try #require(empty.recovery)
        recovery.apply(query: Binding(get: { query }, set: { query = $0 }),
                       filter: Binding(get: { filter }, set: { filter = $0 }))
        #expect(filter == .all)
        #expect(query == " \t\n ")
        #expect(presentation(senders, query: query, filter: filter) == .results)
    }

    @Test func loadingAndNoSubscriptionsDoNotOfferRecoveryOrAPickPrompt() {
        let loading = presentation([], query: "weekly", filter: .inactive, isLoading: true)
        let empty = presentation([], query: "weekly", filter: .inactive)
        #expect(loading == .loading)
        #expect(empty == .noSubscriptions)
        #expect(loading.recovery == nil)
        #expect(empty.recovery == nil)
        #expect(!loading.showsSelectionPrompt)
        #expect(!empty.showsSelectionPrompt)
    }

    private func presentation(
        _ senders: [SubscriptionSenderSummary],
        query: String,
        filter: SubscriptionFilter,
        isLoading: Bool = false
    ) -> SubscriptionEmptyPresentation {
        let visible = SubscriptionHubFilterEngine.filterAndSort(senders, filter: filter, query: query, sort: .nameAsc)
        return SubscriptionEmptyPresentation(
            hasSubscriptions: !senders.isEmpty,
            hasVisibleSubscriptions: !visible.isEmpty,
            isLoading: isLoading,
            query: query
        )
    }

    private func selection(
        _ senders: [SubscriptionSenderSummary],
        query: String,
        filter: SubscriptionFilter
    ) -> SubscriptionSenderSelection.Snapshot {
        let visible = SubscriptionHubFilterEngine.filterAndSort(senders, filter: filter, query: query, sort: .nameAsc)
        return SubscriptionSenderSelection.Snapshot(
            sourceAddresses: senders.map(\.senderAddr),
            visibleAddresses: visible.map(\.senderAddr),
            selectedAddress: nil,
            filter: filter,
            query: query,
            sort: .nameAsc,
            mode: .manage,
            isMultiSelectMode: false,
            isWaitingForSenders: false
        )
    }

    private func sender(named name: String, isInactive: Bool = false) -> SubscriptionSenderSummary {
        SubscriptionSenderSummary(
            senderAddr: "\(name.lowercased())@example.com",
            senderName: name,
            accountId: "test",
            category: .newsletters,
            totalCount: 5,
            recent30dCount: 3,
            unreadCount: 2,
            readRatePct: 60,
            isInactive: isInactive,
            latestMessageId: "msg-\(name)",
            latestSubject: "Newsletter",
            latestDateTs: 1_760_000_000,
            unsubscribeUrl: nil,
            unsubscribeMailto: nil,
            unsubscribeOneClick: false,
            unsubscribedAtTs: nil
        )
    }
}
