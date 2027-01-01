import Foundation
import Testing
import PlumeModels
import PlumeAppCore

@Suite("View Polish Regression Tests")
struct ViewPolishRegressionTests {
    // MARK: - PlumeRelativeTimeFormatter

    @Test @MainActor func relativeTimeFormatterReusesCachedInstancePerLocaleAndStyle() {
        let enAbbrevFirst = PlumeRelativeTimeFormatter.formatter(localeCode: "en", unitsStyle: .abbreviated)
        let enAbbrevSecond = PlumeRelativeTimeFormatter.formatter(localeCode: "en", unitsStyle: .abbreviated)
        #expect(enAbbrevFirst === enAbbrevSecond)

        let zhAbbrev = PlumeRelativeTimeFormatter.formatter(localeCode: "zh-Hans", unitsStyle: .abbreviated)
        #expect(zhAbbrev !== enAbbrevFirst)
        #expect(zhAbbrev === PlumeRelativeTimeFormatter.formatter(localeCode: "zh-Hans", unitsStyle: .abbreviated))

        let enFull = PlumeRelativeTimeFormatter.formatter(localeCode: "en", unitsStyle: .full)
        #expect(enFull !== enAbbrevFirst)
    }

    @Test @MainActor func relativeTimeFormatterFormatsPastAndFutureInEnAndZh() {
        let reference = Date(timeIntervalSince1970: 1_767_000_000)
        let fiveMinutesAgo = reference.addingTimeInterval(-300)
        let twoMinutesLater = reference.addingTimeInterval(120)

        let enPast = PlumeRelativeTimeFormatter.string(
            for: fiveMinutesAgo,
            relativeTo: reference,
            localeCode: "en"
        )
        let zhPast = PlumeRelativeTimeFormatter.string(
            for: fiveMinutesAgo,
            relativeTo: reference,
            localeCode: "zh-Hans"
        )
        #expect(!enPast.isEmpty)
        #expect(!zhPast.isEmpty)
        #expect(enPast != zhPast)
        #expect(enPast.contains("5"))
        #expect(zhPast.contains("5"))

        let enFuture = PlumeRelativeTimeFormatter.string(
            for: twoMinutesLater,
            relativeTo: reference,
            localeCode: "en"
        )
        let zhFuture = PlumeRelativeTimeFormatter.string(
            for: twoMinutesLater,
            relativeTo: reference,
            localeCode: "zh-Hans"
        )
        #expect(!enFuture.isEmpty)
        #expect(!zhFuture.isEmpty)
        #expect(enFuture != zhFuture)
        #expect(enFuture.contains("2"))
        #expect(zhFuture.contains("2"))

        // Switching back to English adapts immediately.
        let enPastAgain = PlumeRelativeTimeFormatter.string(
            for: fiveMinutesAgo,
            relativeTo: reference,
            localeCode: "en"
        )
        #expect(enPastAgain == enPast)
    }

    @Test @MainActor func relativeTimeFormatterHandlesEmptyLocaleFallback() {
        let reference = Date(timeIntervalSince1970: 1_767_000_000)
        let target = reference.addingTimeInterval(-120)

        let emptyLocale = PlumeRelativeTimeFormatter.string(
            for: target,
            relativeTo: reference,
            localeCode: "   "
        )
        let explicitEn = PlumeRelativeTimeFormatter.string(
            for: target,
            relativeTo: reference,
            localeCode: "en"
        )
        #expect(emptyLocale == explicitEn)
    }

    // MARK: - OfflineQueueSidebarPresentation

    @Test func sidebarPresentationReturnsNilForEmptySnapshot() {
        #expect(OfflineQueueSidebarPresentation.make(from: .empty, localeCode: "en") == nil)
        #expect(OfflineQueueSidebarPresentation.make(from: .empty, localeCode: "zh-Hans") == nil)
    }

    @Test func sidebarPresentationFormatsPendingOnlyInEnAndZh() {
        let snapshot = OfflineQueueSnapshot(items: [], pendingCount: 3, failedCount: 0, totalCount: 3)

        let en = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "en")
        #expect(en != nil)
        #expect(en?.isMixed == false)
        #expect(en?.hasFailed == false)
        #expect(en?.primaryText == "3 pending sync")
        #expect(en?.secondaryText == nil)
        #expect(en?.fullSummary == "3 pending sync")
        #expect(en?.inspectLabel == "Inspect")
        #expect(en?.accessibilityLabel.contains("3 pending sync") == true)
        #expect(en?.accessibilityLabel.contains("Inspect") == true)

        let zh = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "zh-Hans")
        #expect(zh != nil)
        #expect(zh?.isMixed == false)
        #expect(zh?.hasFailed == false)
        #expect(zh?.primaryText == "3 项待同步")
        #expect(zh?.secondaryText == nil)
        #expect(zh?.fullSummary == "3 项待同步")
        #expect(zh?.inspectLabel == "查看")
        #expect(zh?.accessibilityLabel.contains("3 项待同步") == true)
        #expect(zh?.accessibilityLabel.contains("查看") == true)
    }

    @Test func sidebarPresentationFormatsFailedOnlyInEnAndZh() {
        let snapshot = OfflineQueueSnapshot(items: [], pendingCount: 0, failedCount: 2, totalCount: 2)

        let en = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "en")
        #expect(en?.isMixed == false)
        #expect(en?.hasFailed == true)
        #expect(en?.primaryText == "2 sync failed")
        #expect(en?.secondaryText == nil)
        #expect(en?.fullSummary == "2 sync failed")

        let zh = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "zh-Hans")
        #expect(zh?.isMixed == false)
        #expect(zh?.hasFailed == true)
        #expect(zh?.primaryText == "2 项同步失败")
        #expect(zh?.secondaryText == nil)
        #expect(zh?.fullSummary == "2 项同步失败")
    }

    @Test func sidebarPresentationSplitsMixedCountsToPreventNarrowSidebarTruncation() {
        let demoSnapshot = OfflineQueueSnapshot(items: [], pendingCount: 1, failedCount: 1, totalCount: 2)

        let en = OfflineQueueSidebarPresentation.make(from: demoSnapshot, localeCode: "en")
        #expect(en?.isMixed == true)
        #expect(en?.hasFailed == true)
        #expect(en?.primaryText == "1 pending")
        #expect(en?.secondaryText == "1 failed")
        #expect(en?.fullSummary == "1 pending · 1 failed")
        #expect(en?.inspectLabel == "Inspect")
        #expect(en?.accessibilityLabel.contains("1 pending · 1 failed") == true)
        #expect(en?.accessibilityLabel.contains("Inspect") == true)

        let zh = OfflineQueueSidebarPresentation.make(from: demoSnapshot, localeCode: "zh-Hans")
        #expect(zh?.isMixed == true)
        #expect(zh?.hasFailed == true)
        #expect(zh?.primaryText == "1 项待同步")
        #expect(zh?.secondaryText == "1 项失败")
        #expect(zh?.fullSummary == "1 项待同步 · 1 项失败")
        #expect(zh?.inspectLabel == "查看")
        #expect(zh?.accessibilityLabel.contains("1 项待同步 · 1 项失败") == true)
        #expect(zh?.accessibilityLabel.contains("查看") == true)
    }

    @Test func sidebarPresentationUsesTotalCountWhenPendingAndFailedAreZero() {
        let snapshot = OfflineQueueSnapshot(items: [], pendingCount: 0, failedCount: 0, totalCount: 4)

        let en = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "en")
        #expect(en != nil)
        #expect(en?.isMixed == false)
        #expect(en?.hasFailed == false)
        #expect(en?.primaryText == "4 pending sync")
        #expect(en?.secondaryText == nil)
        #expect(en?.fullSummary == "4 pending sync")
        #expect(en?.accessibilityLabel.contains("4 pending sync") == true)

        let zh = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "zh-Hans")
        #expect(zh != nil)
        #expect(zh?.isMixed == false)
        #expect(zh?.hasFailed == false)
        #expect(zh?.primaryText == "4 项待同步")
        #expect(zh?.secondaryText == nil)
        #expect(zh?.fullSummary == "4 项待同步")
        #expect(zh?.accessibilityLabel.contains("4 项待同步") == true)
    }
}
