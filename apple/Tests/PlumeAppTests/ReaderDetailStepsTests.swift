import Foundation
import Testing
@testable import PlumeApp

@Suite("邮件信头逐段查看")
struct ReaderDetailStepsTests {
    @Test func fromTheInitialSplitThePrivacyNoticeAndAttachmentsEachBecomeVisible() {
        let rows: [ClosedRange<CGFloat>] = [124...220, 228...268, 276...362, 370...400]
        let layout = ReaderBodyLayoutMetrics(availableHeight: 305, topContentHeight: 410, rowBounds: rows)
        let viewportHeight = layout.headerScrollHeight
        #expect(viewportHeight == 124)
        #expect(layout.readerBodyHeight == 157)

        let top = ReaderDetailSteps(offset: 0, viewportHeight: viewportHeight, contentHeight: 410)
        #expect(top.nextOffset(rowBounds: rows) == 124)
        let privacy = ReaderDetailSteps(offset: 124, viewportHeight: viewportHeight, contentHeight: 410)
        #expect(privacy.nextOffset(rowBounds: rows) == 228)
        let tools = ReaderDetailSteps(offset: 228, viewportHeight: viewportHeight, contentHeight: 410)
        #expect(tools.nextOffset(rowBounds: rows) == 276)
        let attachments = ReaderDetailSteps(offset: 276, viewportHeight: viewportHeight, contentHeight: 410)
        #expect(!attachments.isAtEnd)
        #expect(attachments.nextOffset(rowBounds: rows) == 286)
        let end = ReaderDetailSteps(offset: 286, viewportHeight: viewportHeight, contentHeight: 410)
        #expect(end.isAtEnd)
        #expect(end.nextOffset(rowBounds: rows) == nil)
    }

    @Test func anOversizedCardContinuesFromTheCurrentPositionAfterManualScrolling() {
        let rows: [ClosedRange<CGFloat>] = [0...64, 72...394, 404...452]
        let midway = ReaderDetailSteps(offset: 130, viewportHeight: 112, contentHeight: 462)
        #expect(midway.nextOffset(rowBounds: rows) == 242)
        let nearEndOfCard = ReaderDetailSteps(offset: 310, viewportHeight: 112, contentHeight: 462)
        #expect(nearEndOfCard.nextOffset(rowBounds: rows) == 350)
    }

    @Test func theLastShortSectionTakesOneClickAndTheWindowHeightCanChange() {
        let rows: [ClosedRange<CGFloat>] = [120...200]
        let compact = ReaderDetailSteps(offset: 0, viewportHeight: 100, contentHeight: 215)
        #expect(compact.nextOffset(rowBounds: rows) == 100)
        let resized = ReaderDetailSteps(offset: 0, viewportHeight: 128, contentHeight: 215)
        #expect(resized.nextOffset(rowBounds: rows) == 87)
        let fits = ReaderDetailSteps(offset: 0, viewportHeight: 230, contentHeight: 215)
        #expect(fits.nextOffset(rowBounds: rows) == nil)
    }
}
