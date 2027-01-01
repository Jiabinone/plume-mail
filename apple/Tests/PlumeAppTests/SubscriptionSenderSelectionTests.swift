import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import Testing

@Suite struct SubscriptionSenderSelectionTests {
    @Test func firstAsyncResultUsesDisplayedOrderWhenTheStoreSuppliesADefault() {
        let waiting = snapshot([], selected: nil, isWaitingForSenders: true)
        let loaded = snapshot(["alpha", "cloud"], source: ["cloud", "alpha"], selected: "cloud", sort: .nameAsc)

        let update = SubscriptionSenderSelection.reconcile(from: waiting, to: loaded)

        #expect(update.selectedAddress == "alpha")
        #expect(update.revealAddress == "alpha")
    }

    @Test func initialAppearanceRevealsExistingSelectionBelowTheFirstRow() {
        let loaded = snapshot(["alpha", "beta", "cloud"], selected: "cloud")

        let update = SubscriptionSenderSelection.reconcile(from: nil, to: loaded)

        #expect(update.selectedAddress == "cloud")
        #expect(update.revealAddress == "cloud")
    }

    @Test func loadingKeepsAnExistingSelectionUntilItsRowArrives() {
        let waiting = snapshot([], selected: "cloud", isWaitingForSenders: true)
        let loaded = snapshot(["alpha", "cloud"], selected: "cloud")

        let pending = SubscriptionSenderSelection.reconcile(from: nil, to: waiting)
        #expect(pending.selectedAddress == "cloud")
        #expect(pending.revealAddress == nil)

        let update = SubscriptionSenderSelection.reconcile(from: waiting, to: loaded)
        #expect(update.selectedAddress == "cloud")
        #expect(update.revealAddress == "cloud")
    }

    @Test func sortingRevealsTheSameSelectionInItsNewPosition() {
        let recent = snapshot(["cloud", "alpha"], selected: "cloud")
        let sorted = snapshot(["alpha", "cloud"], source: ["cloud", "alpha"], selected: "cloud", sort: .nameAsc)

        let update = SubscriptionSenderSelection.reconcile(from: recent, to: sorted)

        #expect(update.selectedAddress == "cloud")
        #expect(update.revealAddress == "cloud")
    }

    @Test func filterAndSearchPreserveMatchingSelectionThenChooseFirstResult() {
        let source = ["alpha", "beta", "cloud"]
        let all = snapshot(source, selected: "cloud")
        let inactive = snapshot(["beta", "cloud"], source: source, selected: "cloud", filter: .inactive)
        let matching = snapshot(["cloud"], source: source, selected: "cloud", filter: .inactive, query: "weekly")
        let replacement = snapshot(["beta"], source: source, selected: "cloud", filter: .inactive, query: "beta")

        for update in [
            SubscriptionSenderSelection.reconcile(from: all, to: inactive),
            SubscriptionSenderSelection.reconcile(from: inactive, to: matching)
        ] {
            #expect(update.selectedAddress == "cloud")
            #expect(update.revealAddress == "cloud")
        }

        let update = SubscriptionSenderSelection.reconcile(from: matching, to: replacement)
        #expect(update.selectedAddress == "beta")
        #expect(update.revealAddress == "beta")
    }

    @Test func noSearchResultsClearDetailAndStayClearWhenStoreRefreshes() {
        let source = ["alpha", "cloud"]
        let all = snapshot(source, selected: "cloud")
        let empty = snapshot([], source: source, selected: "cloud", query: "no match")
        let cleared = snapshot([], source: source, selected: nil, query: "no match")
        let refreshed = snapshot([], source: source, selected: "alpha", query: "no match")

        for update in [
            SubscriptionSenderSelection.reconcile(from: all, to: empty),
            SubscriptionSenderSelection.reconcile(from: cleared, to: refreshed)
        ] {
            #expect(update.selectedAddress == nil)
            #expect(update.revealAddress == nil)
        }
    }

    @Test func ordinaryRefreshAndUserSelectionDoNotRequestScrolling() {
        let before = snapshot(["alpha", "cloud"], selected: "cloud")
        let refreshed = snapshot(["alpha", "beta", "cloud"], selected: "cloud")
        let clicked = snapshot(["alpha", "beta", "cloud"], selected: "beta")

        let refresh = SubscriptionSenderSelection.reconcile(from: before, to: refreshed)
        #expect(refresh.selectedAddress == "cloud")
        #expect(refresh.revealAddress == nil)

        let click = SubscriptionSenderSelection.reconcile(from: refreshed, to: clicked)
        #expect(click.selectedAddress == "beta")
        #expect(click.revealAddress == nil)
    }

    @Test func refreshThatRemovesSelectedSenderUsesDisplayedOrder() {
        let before = snapshot(["alpha", "beta", "cloud"], selected: "cloud", sort: .nameAsc)
        let after = snapshot(["alpha", "beta"], source: ["beta", "alpha"], selected: "beta", sort: .nameAsc)

        let update = SubscriptionSenderSelection.reconcile(from: before, to: after)

        #expect(update.selectedAddress == "alpha")
        #expect(update.revealAddress == "alpha")
    }

    @Test func multiSelectSuppressesScrollingUntilReturningToSingleSelection() {
        let before = snapshot(["alpha", "cloud"], selected: "alpha")
        let bulk = snapshot(["alpha", "cloud"], selected: "cloud", isMultiSelectMode: true)
        let sorted = snapshot(["cloud", "alpha"], selected: "cloud", sort: .volumeDesc, isMultiSelectMode: true)
        let single = snapshot(["cloud", "alpha"], selected: "cloud", sort: .volumeDesc)

        let toggle = SubscriptionSenderSelection.reconcile(from: before, to: bulk)
        #expect(toggle.selectedAddress == "cloud")
        #expect(toggle.revealAddress == nil)

        let sort = SubscriptionSenderSelection.reconcile(from: bulk, to: sorted)
        #expect(sort.selectedAddress == "cloud")
        #expect(sort.revealAddress == nil)

        let exit = SubscriptionSenderSelection.reconcile(from: sorted, to: single)
        #expect(exit.selectedAddress == "cloud")
        #expect(exit.revealAddress == "cloud")
    }

    @Test func feedLeavesSelectionAloneAndReturningToManageRevealsIt() {
        let manage = snapshot(["alpha", "cloud"], selected: "cloud")
        let feed = snapshot(["alpha", "cloud"], selected: "cloud", mode: .feed)

        let entered = SubscriptionSenderSelection.reconcile(from: manage, to: feed)
        #expect(entered.selectedAddress == "cloud")
        #expect(entered.revealAddress == nil)

        let returned = SubscriptionSenderSelection.reconcile(from: feed, to: manage)
        #expect(returned.selectedAddress == "cloud")
        #expect(returned.revealAddress == "cloud")
    }

    private func snapshot(
        _ visible: [String],
        source: [String]? = nil,
        selected: String?,
        filter: SubscriptionFilter = .all,
        query: String = "",
        sort: SubscriptionSortOption = .recent,
        mode: SubscriptionHubMode = .manage,
        isMultiSelectMode: Bool = false,
        isWaitingForSenders: Bool = false
    ) -> SubscriptionSenderSelection.Snapshot {
        SubscriptionSenderSelection.Snapshot(
            sourceAddresses: source ?? visible,
            visibleAddresses: visible,
            selectedAddress: selected,
            filter: filter,
            query: query,
            sort: sort,
            mode: mode,
            isMultiSelectMode: isMultiSelectMode,
            isWaitingForSenders: isWaitingForSenders
        )
    }
}
