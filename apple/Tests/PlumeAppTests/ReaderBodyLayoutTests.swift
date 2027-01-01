import Foundation
import Testing
@testable import PlumeApp

@Suite("邮件详情的可用阅读空间")
struct ReaderBodyLayoutTests {
    @Test func smallHeaderLeavesEveryRemainingPointForTheMessage() {
        let layout = ReaderBodyLayoutMetrics(availableHeight: 460, topContentHeight: 72)
        #expect(layout.topContentViewportHeight == 72)
        #expect(layout.readerBodyHeight == 388)
    }

    @Test func tallCardsScrollBeforeCrowdingOutTheMessage() {
        let layout = ReaderBodyLayoutMetrics(availableHeight: 500, topContentHeight: 920)
        #expect(layout.topContentViewportHeight == 320)
        #expect(layout.readerBodyHeight == 180)
    }

    @Test func shortHeadersNeedNoExtraNavigation() {
        let layout = ReaderBodyLayoutMetrics(availableHeight: 462, topContentHeight: 280)
        #expect(layout.navigationHeight == 0)
        #expect(layout.headerScrollHeight == 280)
    }

    @Test func splitPreservesCompleteAttachmentRowsAndReturnsSpaceToBody() {
        let layout = ReaderBodyLayoutMetrics(
            availableHeight: 500, topContentHeight: 390, rowBounds: [260...302, 310...352]
        )
        #expect(layout.navigationHeight > 0)
        #expect(layout.headerScrollHeight == 260)
        #expect(layout.readerBodyHeight >= 180)
        #expect(layout.headerScrollHeight + layout.navigationHeight + layout.readerBodyHeight == 500)
    }

    @Test func narrowPrivacyNoticeIsNotSlicedThroughItsActions() {
        let layout = ReaderBodyLayoutMetrics(
            availableHeight: 305, topContentHeight: 660, rowBounds: [124...220]
        )
        #expect(layout.headerScrollHeight == 124)
        #expect(layout.readerBodyHeight == 157)
        #expect(layout.navigationHeight == 24)
    }

    @Test func expandedRecipientsDoNotLeaveOnlyTheTopOfAnInvitationVisible() {
        let layout = ReaderBodyLayoutMetrics(
            availableHeight: 485, topContentHeight: 600, rowBounds: [247...445]
        )
        #expect(layout.headerScrollHeight == 247)
        #expect(layout.readerBodyHeight == 214)
    }

    @Test func expandingAReplyKeepsTheSenderAndAddressOnTheSamePage() {
        // 960 × 675 窗口同时显示风险提示和快捷回复，主题占两行。
        let layout = ReaderBodyLayoutMetrics(
            availableHeight: 233, topContentHeight: 354, rowBounds: [77...115, 125...221]
        )
        #expect(layout.headerScrollHeight == 77)
        #expect(layout.navigationHeight == 24)
        #expect(layout.readerBodyHeight == 132)
    }

    @Test func openingAQuickReplyDoesNotDisplaceAParagraphWithTheNextCard() {
        let rows: [ClosedRange<CGFloat>] = [77...115, 125...189, 189...221, 229...261]
        for height in [376.0, 392.0, 406.0] as [CGFloat] {
            let layout = ReaderBodyLayoutMetrics(availableHeight: height, topContentHeight: 423, rowBounds: rows)
            #expect(layout.readerBodyHeight >= 168)
            #expect(layout.headerScrollHeight >= 125)
            #expect(!rows.contains { $0.lowerBound < layout.headerScrollHeight && layout.headerScrollHeight < $0.upperBound })
        }
    }

    @Test func assistantAnchorUsesTheVisibleSectionWhenChoosingAHeaderBoundary() {
        let rows: [ClosedRange<CGFloat>] = [0...108, 108...346, 346...378, 386...418]
        let fromTop = ReaderBodyLayoutMetrics(availableHeight: 500, topContentHeight: 620, rowBounds: rows)
        let fromResult = ReaderBodyLayoutMetrics(
            availableHeight: 500, topContentHeight: 620, rowBounds: rows, targetOffset: 108
        )
        #expect(fromTop.headerScrollHeight == 296)
        #expect(fromResult.headerScrollHeight == 278)
        #expect(fromResult.readerBodyHeight == 198)
    }

    @Test func oversizedPanelsStayScrollableWithoutHidingTheirEntireHeader() {
        let layout = ReaderBodyLayoutMetrics(
            availableHeight: 500, topContentHeight: 790, rowBounds: [32...780]
        )
        #expect(layout.headerScrollHeight > 260)
        #expect(layout.topContentViewportHeight == 320)
    }

    @Test func resizingAndOpeningAReplyLeaveSpaceForBothPanes() {
        let small = ReaderBodyLayoutMetrics(availableHeight: 220, topContentHeight: 920)
        #expect(small.topContentViewportHeight == 108)
        #expect(small.readerBodyHeight == 112)
        let tall = ReaderBodyLayoutMetrics(availableHeight: 900, topContentHeight: 920)
        #expect(tall.readerBodyHeight == 240)
        #expect(tall.topContentViewportHeight == 660)
    }

    @Test(arguments: [0.0, 48.0, 108.0, 228.5, 468.0, 950.0] as [CGFloat])
    func firstMeasurementAndResizesNeverOverflow(height: CGFloat) {
        for content in [nil, 0, 120, 1_400] as [CGFloat?] {
            let layout = ReaderBodyLayoutMetrics(availableHeight: height, topContentHeight: content)
            #expect(layout.readerBodyHeight >= min(height, 112))
            #expect(layout.topContentViewportHeight >= 0)
            #expect(abs(layout.topContentViewportHeight + layout.readerBodyHeight - height) < 0.001)
        }
    }
}
