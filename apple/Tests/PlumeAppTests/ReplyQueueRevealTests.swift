import Foundation
import Testing
@testable import PlumeApp

struct ReplyQueueRevealTests {
    private let queue = ReplyQueueReveal.Scope.needsReply(.all, .longestWaiting)

    @Test func waitsForInitialSortedRowsAndKeepsTheStoreSelection() {
        var reveal = ReplyQueueReveal()
        #expect(reveal.target(for: snapshot(queue, rows: [], loading: true)) == nil)
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"], loading: true)) == nil)
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"])) == "lin")
    }

    @Test func revealsTheSameSelectionAfterFilterAndSortChanges() {
        var reveal = ReplyQueueReveal()
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"])) == "lin")
        #expect(reveal.target(for: snapshot(.needsReply(.overdue24h, .longestWaiting), rows: [])) == nil)
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"])) == "lin")
        #expect(reveal.target(for: snapshot(.needsReply(.all, .newestFirst), rows: ["lin", "older"])) == "lin")
    }

    @Test func handlesDirectAndManualSelectionWithoutRepeatingARevealOnRefresh() {
        var reveal = ReplyQueueReveal()
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"])) == "lin")
        #expect(reveal.target(for: snapshot(queue, selected: "older", rows: ["older", "lin"])) == "older")
        #expect(reveal.target(for: snapshot(queue, selected: "older", rows: [], loading: true)) == nil)
        #expect(reveal.target(for: snapshot(queue, selected: "older", rows: ["lin", "older"])) == nil)
    }

    @Test func ignoresBulkSelectionAndRowsOutsideTheCurrentList() {
        var reveal = ReplyQueueReveal()
        #expect(reveal.target(for: snapshot(nil, rows: ["lin"])) == nil)
        #expect(reveal.target(for: snapshot(queue, rows: ["older"])) == nil)
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"], selectedIds: ["older", "lin"])) == nil)
        #expect(reveal.target(for: snapshot(queue, rows: ["older", "lin"])) == "lin")
    }

    @Test func onlyShrinkingPastAPreviouslyVisibleRowRevealsIt() {
        var reveal = ReplyQueueReveal()
        let before = CGRect(x: 225, y: 207, width: 300, height: 503)
        let smaller = CGRect(x: 225, y: 207, width: 300, height: 468)
        #expect(reveal.resizeTarget(selectedId: "lin", from: before, to: smaller) == nil)
        reveal.measure("lin", frame: CGRect(x: 239, y: 594, width: 271, height: 115))
        #expect(reveal.resizeTarget(selectedId: "lin", from: before, to: smaller) == "lin")
        let transient = before.offsetBy(dx: 0, dy: -35)
        #expect(reveal.resizeTarget(selectedId: "lin", from: before, to: transient) == "lin")
        #expect(reveal.resizeTarget(selectedId: "lin", from: transient, to: smaller) == nil)
        #expect(reveal.resizeTarget(selectedId: "other", from: before, to: smaller) == nil)
        #expect(reveal.resizeTarget(selectedId: "lin", from: smaller, to: before) == nil)
        reveal.measure("lin", frame: CGRect(x: 239, y: 400, width: 271, height: 115))
        #expect(reveal.resizeTarget(selectedId: "lin", from: before, to: smaller) == nil)
        // 用户自己滚动到其他邮件后，调整窗口大小也不能把滚动位置抢回去。
        reveal.measure("lin", frame: CGRect(x: 239, y: 677, width: 271, height: 115))
        #expect(reveal.resizeTarget(selectedId: "lin", from: before, to: smaller) == nil)
        reveal.measure("lin", frame: nil)
        #expect(reveal.resizeTarget(selectedId: "lin", from: before, to: smaller) == nil)
    }

    private func snapshot(
        _ scope: ReplyQueueReveal.Scope?,
        selected: String = "lin",
        rows: [String],
        selectedIds: Set<String>? = nil,
        loading: Bool = false
    ) -> ReplyQueueReveal.Snapshot {
        .init(
            scope: scope,
            selectedMessageId: selected,
            selectedMessageIds: selectedIds ?? [selected],
            displayedIds: rows,
            isLoading: loading
        )
    }
}
