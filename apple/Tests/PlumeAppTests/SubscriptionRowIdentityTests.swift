import PlumeModels
import PlumeReaderUI
import Testing

@Suite struct SubscriptionRowIdentityTests {
    @Test func labelsUseTheRightNumberOfSenders() {
        #expect(SubscriptionFilterCounts.description(for: 1, localeCode: "en") == "1 sender")
        #expect(SubscriptionFilterCounts.description(for: 0, localeCode: "en") == "0 senders")
        #expect(SubscriptionFilterCounts.description(for: 2, localeCode: "en") == "2 senders")
        #expect(SubscriptionFilterCounts.description(for: 1, localeCode: "zh-Hans") == "1 个发件人")
    }

    @Test func sameSenderNameExposesEachFullAddress() {
        let promotions = SubscriptionRowIdentity(sender("deals@promo.ateliergoods.io", name: " Atelier Goods "))
        let newsletter = SubscriptionRowIdentity(sender("news@ateliergoods.io", name: "Atelier Goods"))

        #expect(promotions.title == newsletter.title)
        #expect(promotions.secondaryAddress == "deals@promo.ateliergoods.io")
        #expect(promotions.accessibilityLabel == "Atelier Goods, deals@promo.ateliergoods.io")
        #expect(newsletter.accessibilityLabel == "Atelier Goods, news@ateliergoods.io")
    }

    @Test(arguments: [nil, "", " \t", "NEWS@example.com"] as [String?])
    func emailOnlyIdentityUsesFullAddressOnce(name: String?) {
        let identity = SubscriptionRowIdentity(sender("news@example.com", name: name))

        #expect(identity.title == "news@example.com")
        #expect(identity.secondaryAddress == nil)
        #expect(identity.accessibilityLabel == "news@example.com")
    }

    @Test func listSelectionAndBulkCheckReportDifferentStates() {
        let selected = SubscriptionRowSelection.single(isSelected: true)
        let checked = SubscriptionRowSelection.bulk(isChecked: true)
        let unchecked = SubscriptionRowSelection.bulk(isChecked: false)

        #expect(selected.isSingleSelected)
        #expect(selected.bulkChecked == nil)
        #expect(checked.bulkChecked == true)
        #expect(!checked.isSingleSelected)
        #expect(unchecked.bulkChecked == false)
        #expect(!unchecked.isHighlighted)
        #expect(!SubscriptionRowSelection.single(isSelected: false).isHighlighted)
    }

    @Test func filterCountsExcludeUnsubscribedFromSuggestedUnsubscribes() {
        let counts = SubscriptionFilterCounts([
            sender("news@example.com"),
            sender("inactive@example.com", isInactive: true),
            sender("unsubscribed@example.com", isInactive: true, unsubscribedAtTs: 1),
        ])

        #expect(counts[.all] == 3)
        #expect(counts[.inactive] == 1)
        #expect(counts[.unsubscribed] == 1)
        #expect(SubscriptionFilterCounts([])[.unsubscribed] == 0)
    }

    private func sender(
        _ address: String,
        name: String? = nil,
        isInactive: Bool = false,
        unsubscribedAtTs: Int64? = nil
    ) -> SubscriptionSenderSummary {
        SubscriptionSenderSummary(
            senderAddr: address,
            senderName: name,
            accountId: "demo",
            totalCount: 2,
            recent30dCount: 1,
            unreadCount: 1,
            readRatePct: 50,
            isInactive: isInactive,
            latestMessageId: address,
            latestSubject: "Newsletter",
            latestDateTs: 1,
            unsubscribedAtTs: unsubscribedAtTs
        )
    }
}
