import Testing
@testable import PlumeApp

@Suite("会话时间线展开定位")
struct ThreadTimelineRevealTests {
    @Test func openingWaitsForExpandedLayoutAndOnlyRevealsOnce() {
        var reveal = ReaderThreadReveal()
        reveal.setExpanded(true, currentOffset: 245)

        #expect(reveal.isExpanded)
        #expect(reveal.scrollOffset(timelineIsExpanded: false, timelineStart: 350) == nil)
        #expect(reveal.scrollOffset(timelineIsExpanded: true, timelineStart: nil) == nil)
        #expect(reveal.scrollOffset(timelineIsExpanded: true, timelineStart: 350) == 350)

        reveal.didScroll()
        reveal.setExpanded(true, currentOffset: 350)
        #expect(reveal.scrollOffset(timelineIsExpanded: true, timelineStart: 374) == nil)
    }

    @Test func collapsingRestoresTheOffsetFromBeforeOpening() {
        var reveal = ReaderThreadReveal()
        reveal.setExpanded(true, currentOffset: 245)
        reveal.didScroll()
        reveal.setExpanded(false, currentOffset: 510)

        #expect(!reveal.isExpanded)
        #expect(reveal.scrollOffset(timelineIsExpanded: true, timelineStart: 350) == nil)
        #expect(reveal.scrollOffset(timelineIsExpanded: false, timelineStart: 350) == 245)
    }

    @Test func manualScrollingCancelsPendingPlacementAndTheNextMessageStartsClosed() {
        var reveal = ReaderThreadReveal()
        reveal.setExpanded(true, currentOffset: 245)
        reveal.didScroll()

        #expect(reveal.scrollOffset(timelineIsExpanded: true, timelineStart: 350) == nil)

        let nextMessage = ReaderThreadReveal()
        #expect(!nextMessage.isExpanded)
        #expect(nextMessage.scrollOffset(timelineIsExpanded: false, timelineStart: 320) == nil)
    }
}
