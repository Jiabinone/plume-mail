import AppKit
import SwiftUI
import Testing
@testable import PlumeApp
import PlumeTriageKit
import PlumeTriageUI

struct MailboxFilterAccessibilityTests {
    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func needsReplyFitsWithAnEmptySelectedBucketAndAThreeDigitTotal(locale: String) {
        expectCompactFit(NeedsReplySlaBarView(
            summary: .init(totalCount: 127, overdueCount: 0, vipCount: 0, todayCount: 127,
                           staleOver7DaysCount: 0, maxWaitSeconds: 1800),
            filter: .constant(.vip),
            sort: .constant(.longestWaiting),
            selectedMessage: nil,
            localeCode: locale,
            onDismissSelected: { _ in },
            onClearStale: {}
        ))
    }

    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func sentFitsWithAnEmptySelectedGroupAndAThreeDigitTotal(locale: String) {
        expectCompactFit(SentReplyRadarBarView(
            summary: .init(all: 127, awaiting: 127, overdue: 0, tracking: 0, replied: 0),
            threadCounts: [:],
            filter: .constant(.replied),
            sort: .constant(.oldestUnanswered),
            selectedMessage: nil,
            localeCode: locale,
            onTrack3Days: { _ in },
            onNudge: { _ in }
        ))
    }

    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func draftsFitsWithAnEmptySelectedGroupAndAThreeDigitTotal(locale: String) {
        expectCompactFit(DraftsTriageBarView(
            summary: .init(totalCount: 127, readyCount: 127, needsAttentionCount: 0,
                           staleCount: 0, staleDraftIds: []),
            filter: .constant(.needsAttention),
            sort: .constant(.newestEdited),
            selectedMessage: nil,
            isCleaningStale: false,
            localeCode: locale,
            onCleanStale: {}
        ))
    }

    @MainActor private func expectCompactFit(_ bar: some View) {
        let width: CGFloat = 300
        let host = NSHostingView(rootView: bar.frame(width: width, alignment: .leading))
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width <= width + 1)
        #expect(host.fittingSize.height > 0)
    }
}
