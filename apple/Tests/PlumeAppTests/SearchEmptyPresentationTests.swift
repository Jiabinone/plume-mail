import Testing
import PlumeTriageKit
@testable import PlumeApp

@Suite("搜索结果与阅读区提示")
struct SearchEmptyPresentationTests {
    @Test func searchTitlesKeepTermsAndAvoidRepeatingRawOperators() {
        #expect(SearchEmptyPresentation.title(query: "Quarterly update", localeCode: "en") == "Quarterly update")
        #expect(SearchEmptyPresentation.title(query: "from:partner@example.test agenda", localeCode: "en") == "agenda")
        #expect(SearchEmptyPresentation.title(query: "account:internal-123", localeCode: "en") == "1 filter applied")
        let query = "from:partner@example.test to:test@example.test is:starred after:2026-12-01"
        #expect(SearchEmptyPresentation.title(query: query, localeCode: "zh-Hans") == "已应用 4 个筛选条件")
    }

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
