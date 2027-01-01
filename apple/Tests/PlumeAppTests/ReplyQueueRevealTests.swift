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
