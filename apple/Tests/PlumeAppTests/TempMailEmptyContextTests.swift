import PlumeModels
import PlumeTriageKit
import Testing
@testable import PlumeTriageUI

struct TempMailEmptyContextTests {
    private let now: Int64 = 1_000

    @Test func emptyAddressBookTakesPriorityOverFilters() {
        let visibility = TempAliasVisibility(aliases: [], query: "missing", filter: .expired, nowTs: now)

        #expect(TempMailEmptyContext(visibility: visibility, selectedAliasId: "old") { _ in [] } == .noAliases)
    }

    @Test func combinedFiltersHideAddressAndItsMessages() {
        let address = alias("one")
        let visibility = TempAliasVisibility(aliases: [address], query: "one", filter: .expired, nowTs: now)

        #expect(visibility.counts.count(for: .all) == 1)
        #expect(visibility.counts.count(for: .expired) == 0)
        #expect(TempMailEmptyContext(visibility: visibility, selectedAliasId: address.id) { _ in
            Issue.record("A hidden address must not resolve messages")
            return []
        } == .noMatches)
    }

    @Test func restoredResultsWaitForSelection() {
        let visibility = TempAliasVisibility(aliases: [alias("one")], query: "", filter: .all, nowTs: now)

        #expect(TempMailEmptyContext(visibility: visibility, selectedAliasId: nil) { _ in [] } == .unselected)
    }

    @Test func selectedAddressDistinguishesEmptyInboxFromMessages() {
        let address = alias("one")
        let visibility = TempAliasVisibility(aliases: [address], query: "", filter: .all, nowTs: now)
        let message = TempMessage(
            id: "message", aliasId: address.id, fromAddr: "sender@example.test",
            subject: "Hello", textBody: "", receivedAtTs: now
        )

        #expect(TempMailEmptyContext(visibility: visibility, selectedAliasId: address.id) { _ in [] } == .noMessages(address))
        #expect(TempMailEmptyContext(visibility: visibility, selectedAliasId: address.id) { _ in [message] } == .messages(address, [message]))
    }

    @Test func emptyStateLocalizationHasMatchingKeys() {
        #expect(Set(TempMailHubL10n.enTable.keys) == Set(TempMailHubL10n.zhHansTable.keys))
    }

    @Test func onlyVisibleAddressesWithMailContributeToTheHint() {
        var first = alias("first")
        first.messageCount = 2
        var second = alias("second")
        second.messageCount = 1
        func visible(_ query: String) -> TempAliasVisibility {
            TempAliasVisibility(aliases: [first, second, alias("empty")], query: query, filter: .all, nowTs: now)
        }
        #expect(visible("").mailSummary(localeCode: "en") == "2 addresses have mail.")
        #expect(visible("first").mailSummary(localeCode: "en") == "1 address has mail.")
        #expect(visible("").mailSummary(localeCode: "zh-Hans") == "2 个地址有来信。")
        #expect(visible("empty").mailSummary(localeCode: "zh-Hans") == "暂无来信。")
    }

    private func alias(_ id: String) -> TempAlias {
        TempAlias(
            id: id, address: "\(id)@example.test", domain: "example.test",
            expiresAtTs: now + 3_600, createdAtTs: now
        )
    }
}
