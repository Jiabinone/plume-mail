import Foundation

struct ReaderDetailSteps: Equatable {
    var offset: CGFloat = 0
    var viewportHeight: CGFloat = 0
    var contentHeight: CGFloat = 0

    private var endOffset: CGFloat { max(0, contentHeight - viewportHeight) }

    var isAtEnd: Bool {
        viewportHeight > 0 && endOffset > 0 && offset >= endOffset - 1
    }

    func nextOffset(rowBounds: [ClosedRange<CGFloat>]) -> CGFloat? {
        guard viewportHeight > 0, offset < endOffset, !isAtEnd else { return nil }
        let visibleEnd = offset + viewportHeight
        let nextRow = rowBounds.lazy
            .filter { $0.upperBound > visibleEnd + 1 && $0.upperBound > $0.lowerBound }
            .min { $0.lowerBound < $1.lowerBound }

        // 优先让一屏能容下的下一行完整出现。过高的行和未测量的区段逐屏前进。
        if let nextRow, nextRow.lowerBound > offset,
           nextRow.upperBound - nextRow.lowerBound <= viewportHeight {
            return min(nextRow.lowerBound, visibleEnd, endOffset)
        }
        return min(visibleEnd, endOffset)
    }
}
