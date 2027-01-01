import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import Testing
@testable import PlumeTriageUI

struct TempAliasVisibilityTests {
    private let now: Int64 = 1_000

    @MainActor @Test func initialLoadAndRefreshRespectAnExplicitlyClearedSelection() {
        let store = AppStore()
        let first = alias("first", expiresAt: 2_000)
        let next = alias("next", expiresAt: 2_000)
        #expect(store.applyTempAliases([first], replacing: []))
        #expect(store.selectedTempAliasId == first.id)
        store.selectedTempAliasId = nil
        #expect(store.applyTempAliases([first, next], replacing: [first]))
        #expect(store.selectedTempAliasId == nil)
        #expect(!store.applyTempAliases([first], replacing: [first]))
        #expect(store.tempAliases == [first, next])
    }

    @MainActor @Test func removedAddressCannotKeepItsPreviousMessages() {
        let store = AppStore()
        let first = alias("first", expiresAt: 2_000)
        let next = alias("next", expiresAt: 2_000)
        store.tempAliases = [first, next]
        store.selectedTempAliasId = first.id
        store.tempMessages = [message("m", aliasId: first.id, code: "123456")]
        #expect(store.applyTempAliases([next], replacing: [first, next]))
        #expect(store.selectedTempAliasId == nil)
        #expect(store.tempMessages.isEmpty)
    }

    @Test
    func keepsVisibleSelectionAndClearsItWhenFilterOrSearchHidesIt() {
        let active = alias("active", expiresAt: 2_000)
        let soon = alias("soon", expiresAt: 1_100)
        let expired = alias("expired", expiresAt: 900)
        let aliases = [active, soon, expired]

        #expect(scope(aliases).selectedAlias(id: active.id) == active)
        #expect(scope(aliases, filter: .expired).selectedAlias(id: active.id) == nil)
        #expect(scope(aliases, filter: .expiringSoon).selectedAlias(id: soon.id) == soon)
        #expect(scope(aliases, query: "MISSING").selectedAlias(id: active.id) == nil)
        #expect(scope(aliases, query: "AcTiVe").selectedAlias(id: active.id) == active)
        #expect(scope(aliases).selectedAlias(id: nil) == nil)
        #expect(scope([soon, expired]).selectedAlias(id: active.id) == nil)
    }

    @Test
    func expiresSelectionAtLifecycleBoundaryAndCountsSearchResults() {
        let soon = alias("trial", expiresAt: 1_100)
        let expired = alias("other", expiresAt: 900)
        let before = scope([soon, expired], query: "trial", filter: .expiringSoon)
        #expect(before.selectedAlias(id: soon.id) == soon)
        #expect(before.counts.count(for: .all) == 1)
        #expect(before.counts.count(for: .expired) == 0)

        let after = TempAliasVisibility(
            aliases: [soon, expired], query: "trial", filter: .expiringSoon, nowTs: 1_100
        )
        #expect(after.selectedAlias(id: soon.id) == nil)
        #expect(after.counts.count(for: .expired) == 1)
    }

    @Test
    func showOnlyMatchingMessagesAfterSwitchingAddresses() {
        let first = alias("first", expiresAt: 2_000)
        let second = alias("second", expiresAt: 2_000)
        let firstOtp = message("otp-first", aliasId: first.id, code: "111111")
        let secondOtp = message("otp-second", aliasId: second.id, code: "222222")

        #expect(TempAliasVisibility.messages([firstOtp], for: second.id).isEmpty)
        let messages = TempAliasVisibility.messages([firstOtp, secondOtp], for: second.id)
        #expect(messages == [secondOtp])
        #expect(TempMailHubOrganizer.latestOtpMessage(in: messages)?.otpCode == "222222")
    }

    private func scope(
        _ aliases: [TempAlias], query: String = "", filter: TempAliasFilter = .all
    ) -> TempAliasVisibility {
        TempAliasVisibility(aliases: aliases, query: query, filter: filter, nowTs: now)
    }

    private func alias(_ id: String, expiresAt: Int64) -> TempAlias {
        TempAlias(
            id: id, address: "\(id)@example.test", domain: "example.test",
            expiresAtTs: expiresAt, createdAtTs: now
        )
    }

    private func message(_ id: String, aliasId: String, code: String) -> TempMessage {
        TempMessage(
            id: id, aliasId: aliasId, fromAddr: "sender@example.test", subject: "",
            textBody: "", otpCode: code, receivedAtTs: now
        )
    }
}
