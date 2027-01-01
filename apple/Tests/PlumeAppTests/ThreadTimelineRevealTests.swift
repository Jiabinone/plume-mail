import AppKit
import PlumeReaderKit
@testable import PlumeReaderUI
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("会话时间线展开定位")
struct ThreadTimelineRevealTests {
    @MainActor
    @Test(arguments: ["en", "zh-Hans"])
    func filterActionsWrapInsideTheReader(locale: String) {
        let metrics = ThreadSnapshotMetrics(
            totalCount: 2, unreadCount: 1, attachmentMessageCount: 2,
            participants: [], earliestDateTs: nil, latestDateTs: nil
        )
        let bar = ThreadTimelineFilterBarView(
            metrics: metrics, filterState: .constant(.default),
            filteredCount: 2, localeCode: locale, didCopyDigest: false,
            onCopyDigest: {}, briefBadgeCount: 3, onOpenBrief: {}, onOpenCaseFile: {}
        )
        func height(at width: CGFloat) -> CGFloat {
            let host = NSHostingView(rootView: bar.frame(width: width))
            host.layoutSubtreeIfNeeded()
            return host.fittingSize.height
        }
        let wide = height(at: 820)
        #expect(wide > 25 && wide < 50)
        #expect(height(at: 434) > wide + 12)
    }

    @Test func openingWaitsForExpandedLayoutAndOnlyRevealsOnce() {
        var reveal = ReaderThreadReveal()
        reveal.setExpanded(true, currentOffset: 245)

        #expect(reveal.isExpanded)
        #expect(reveal.destination(measuredExpansion: false) == nil)
        #expect(reveal.destination(measuredExpansion: nil) == nil)
        #expect(reveal.destination(measuredExpansion: true) == .timeline)

        reveal.didScroll()
        reveal.setExpanded(true, currentOffset: 350)
        #expect(reveal.destination(measuredExpansion: true) == nil)
    }

    @Test func collapsingRestoresTheOffsetFromBeforeOpening() {
        var reveal = ReaderThreadReveal()
        reveal.setExpanded(true, currentOffset: 245)
        reveal.didScroll()
        reveal.setExpanded(false, currentOffset: 510)

        #expect(!reveal.isExpanded)
        #expect(reveal.destination(measuredExpansion: true) == nil)
        #expect(reveal.destination(measuredExpansion: false) == .restore(245))
    }

    @Test func manualScrollingCancelsPendingPlacementAndTheNextMessageStartsClosed() {
        var reveal = ReaderThreadReveal()
        reveal.setExpanded(true, currentOffset: 245)
        reveal.didScroll()

        #expect(reveal.destination(measuredExpansion: true) == nil)

        let nextMessage = ReaderThreadReveal()
        #expect(!nextMessage.isExpanded)
        #expect(nextMessage.destination(measuredExpansion: false) == nil)
    }
}
