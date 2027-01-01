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

    @Test(arguments: ["en", "zh-Hans"], [0, 127])
    @MainActor func draftsFitsWithAnEmptySelectedGroupAndAThreeDigitTotal(locale: String, staleCount: Int) {
        expectCompactFit(DraftsTriageBarView(
            summary: .init(totalCount: 127, readyCount: 127 - staleCount, needsAttentionCount: 0,
                           staleCount: staleCount, staleDraftIds: []),
            staleCleanupCount: staleCount,
            filter: .constant(.needsAttention),
            sort: .constant(.newestEdited),
            selectedMessage: nil,
            isCleaningStale: false,
            isCleanupAvailable: true,
            localeCode: locale,
            currentReview: { nil },
            onMoveToTrash: { _ in }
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
