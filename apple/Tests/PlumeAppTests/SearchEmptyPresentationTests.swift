import Testing
import PlumeTriageKit
@testable import PlumeApp

@Suite("搜索结果与阅读区提示")
struct SearchEmptyPresentationTests {
    @Test func ordinaryMailboxLoadingNeverOffersRemoteSearch() {
        #expect(SearchEmptyPresentation.resolve(query: "  ", isLoading: true, messageCount: 0, remote: false) == .browsing)
        #expect(SearchEmptyPresentation.resolve(query: "", isLoading: false, messageCount: 0, remote: true) == .browsing)
    }

    @Test func loadingAndFilteredMessagesAreNotMissingResults() {
        #expect(SearchEmptyPresentation.resolve(query: "invoice", isLoading: true, messageCount: 0, remote: false) == .loading)
        #expect(SearchEmptyPresentation.resolve(query: "invoice", isLoading: true, messageCount: 4, remote: true) == .results)
        #expect(SearchEmptyPresentation.resolve(query: "invoice", isLoading: false, messageCount: 4, remote: false) == .results)
    }

    @Test func offerOnlyTheOtherScopeForAnEmptySearch() {
        #expect(SearchEmptyPresentation.resolve(query: "invoice", isLoading: false, messageCount: 0, remote: false) == .noMatches(remote: false))
        #expect(SearchEmptyPresentation.resolve(query: "invoice", isLoading: false, messageCount: 0, remote: true) == .noMatches(remote: true))
        #expect(SearchEmptyL10n.action(remote: false, localeCode: "en") == "Search Server")
        #expect(SearchEmptyL10n.action(remote: true, localeCode: "zh-Hans") == "搜本地")
        #expect(SearchEmptyL10n.action(remote: false, localeCode: "zh-Hans") == "搜云端")
        #expect(SearchEmptyL10n.action(remote: true, localeCode: "en") == "Search Locally")
    }
}
