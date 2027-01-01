import Foundation
import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import Testing

struct InboxInsightsReportContextTests {
    @Test func usesReturnedScopeAndWindow() {
        let context = InboxInsightsReportContext(
            report: report(accountId: "internal-account", windowDays: 7),
            accounts: [account(id: "other", name: "Personal"), account(id: "internal-account", name: "Work Mail")],
            localeCode: "en"
        )
        #expect(context.scope == "Work Mail")
        #expect(context.window == "Last 7 days")
    }

    @Test func localizesAllAccountsAndHidesUnknownAccountIDs() {
        let unified = InboxInsightsReportContext(report: report(), accounts: [], localeCode: "zh-Hans")
        let unknown = InboxInsightsReportContext(
            report: report(accountId: "internal-account"), accounts: [], localeCode: "zh-Hans"
        )
        let unnamed = InboxInsightsReportContext(
            report: report(accountId: "internal-account"),
            accounts: [account(id: "internal-account", name: "  ")],
            localeCode: "en"
        )
        #expect(unified.scope == "所有账号")
        #expect(unknown.scope == "未知账号")
        #expect(unnamed.scope == "mail@example.com")
        #expect(unified.window == "近 30 天")
        #expect(unified.updated == "更新时间未知")
    }

    @Test func formatsGenerationTimeInLocalDateAcrossMidnight() {
        let context = InboxInsightsReportContext(
            report: report(at: 1_704_067_200),
            accounts: [],
            localeCode: "en-US",
            timeZone: TimeZone(secondsFromGMT: -8 * 3600)!
        )
        #expect(context.updated.contains("Dec 31, 2023"))
        #expect(context.updated.contains("4:00"))
    }

    @Test func switchingOrRefreshingNeverShowsThePreviousReport() {
        let first = InboxInsightsReportRequest(window: .days30, accountId: nil, revision: UUID())
        let switched = InboxInsightsReportRequest(window: .days7, accountId: nil, revision: UUID())
        let refreshed = InboxInsightsReportRequest(window: .days30, accountId: nil, revision: UUID())
        let result = InboxInsightsReportResult(request: first, phase: .loaded(report()))
        #expect(result.phase(for: first) == .loaded(report()))
        #expect(result.phase(for: switched) == .loading)
        #expect(result.phase(for: refreshed) == .loading)
        let failed = InboxInsightsReportResult(request: switched, phase: .failed)
        #expect(failed.phase(for: switched) == .failed)
        #expect(failed.phase(for: first) == .loading)
    }

    @Test func reportCopyHasBothLanguages() {
        #expect(Set(InboxInsightsL10n.enTable.keys) == Set(InboxInsightsL10n.zhHansTable.keys))
        #expect(Set(InboxInsightsDigestL10n.enTable.keys) == Set(InboxInsightsDigestL10n.zhHansTable.keys))
    }

    private func report(accountId: String? = nil, windowDays: Int = 30, at timestamp: Int64 = 0) -> InboxInsightsReport {
        InboxInsightsReport(
            generatedAtTs: timestamp,
            accountId: accountId,
            overview: InboxInsightsOverview(
                windowDays: windowDays, totalReceived: 0, unreadCount: 0, starredCount: 0,
                needsReplyCount: 0, readRatePct: 0, avgPerDay: 0, peakHourUtc: nil
            ),
            dailyVolume: [], categories: [], hourlyDistribution: [], topSenders: []
        )
    }

    private func account(id: String, name: String) -> AccountInfo {
        AccountInfo(
            id: id, displayName: name, email: EmailAddress(address: "mail@example.com"),
            color: .blue, protocolType: .imapSmtp, enabled: true, state: .idle, unreadCount: 0
        )
    }
}
