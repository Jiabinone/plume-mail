import Foundation
import Testing
@testable import PlumeApp

struct InboxRevealLifecycleTests {
    private let viewport = CGRect(x: 225, y: 210, width: 300, height: 465)

    @Test(arguments: [true, false])
    func resumesOnlyTheUnfinishedCorrectionAfterLoadingOrFiltering(loading: Bool) throws {
        var reveal = ReplyQueueReveal()
        let ready = snapshot()
        #expect(reveal.target(for: ready) == "deep")
        let cancelled = try #require(reveal.correctionRequest(for: ready))

        let interrupted = loading ? snapshot(loading: true) : snapshot(rows: ["new"])
        reveal.observe(interrupted)
        #expect(reveal.correction(in: viewport, request: cancelled) == nil)
        #expect(reveal.correctionRequest(for: interrupted) == nil)

        #expect(reveal.target(for: ready) == nil)
        let resumed = try #require(reveal.correctionRequest(for: ready))
        #expect(reveal.correction(in: viewport, request: cancelled) == nil)
        #expect(reveal.correction(in: viewport, request: resumed) == "deep")

        reveal.observe(snapshot(loading: true))
        #expect(reveal.target(for: ready) == nil)
        #expect(reveal.correctionRequest(for: ready) == nil)
    }

    @Test func checkingAnAlreadyVisibleRowCompletesTheRevealAcrossRefresh() throws {
        var reveal = ReplyQueueReveal()
        let ready = snapshot()
        #expect(reveal.target(for: ready) == "deep")
        let request = try #require(reveal.correctionRequest(for: ready))
        reveal.measure("deep", frame: CGRect(x: 240, y: 550, width: 270, height: 100))
        #expect(reveal.correction(in: viewport, request: request) == nil)

        reveal.observe(snapshot(rows: []))
        #expect(reveal.target(for: ready) == nil)
        #expect(reveal.correctionRequest(for: ready) == nil)
    }

    @Test func manualScrollingEndsTheCorrectionEvenDuringLoading() throws {
        var reveal = ReplyQueueReveal()
        let ready = snapshot()
        #expect(reveal.target(for: ready) == "deep")
        let request = try #require(reveal.correctionRequest(for: ready))

        reveal.observe(snapshot(loading: true))
        reveal.userDidScroll()
        #expect(reveal.target(for: ready) == nil)
        #expect(reveal.correction(in: viewport, request: request) == nil)
        #expect(reveal.correctionRequest(for: ready) == nil)
    }

    @Test func switchingSelectionOrScopeInvalidatesCallbacksEvenWhenReturningToTheSameRow() throws {
        var reveal = ReplyQueueReveal()
        let ready = snapshot()
        #expect(reveal.target(for: ready) == "deep")
        let previousSelection = try #require(reveal.correctionRequest(for: ready))
        reveal.observe(snapshot(selected: "new", loading: true))
        #expect(reveal.target(for: ready) == "deep")
        let previousScope = try #require(reveal.correctionRequest(for: ready))
        reveal.observe(snapshot(scope: .mailbox(.smart(.archive))))
        #expect(reveal.target(for: ready) == "deep")
        let current = try #require(reveal.correctionRequest(for: ready))

        #expect(reveal.correction(in: viewport, request: previousSelection) == nil)
        #expect(reveal.correction(in: viewport, request: previousScope) == nil)
        #expect(reveal.correction(in: viewport, request: current) == "deep")
    }

    @Test func anOlderRowHostCannotEraseTheReplacementRowsMeasurement() throws {
        var reveal = ReplyQueueReveal()
        let ready = snapshot()
        #expect(reveal.target(for: ready) == "deep")
        let request = try #require(reveal.correctionRequest(for: ready))
        let previousHost = UUID()
        let visibleRow = CGRect(x: 240, y: 550, width: 270, height: 100)
        reveal.measure("deep", frame: visibleRow, source: previousHost)
        reveal.measure("deep", frame: visibleRow, source: UUID())
        reveal.measure("deep", frame: nil, source: previousHost)
        #expect(reveal.correction(in: viewport, request: request) == nil)
    }

    @Test func invalidViewportAndOversizedRowsDoNotScroll() throws {
        var reveal = ReplyQueueReveal()
        let ready = snapshot()
        #expect(reveal.target(for: ready) == "deep")
        let request = try #require(reveal.correctionRequest(for: ready))
        let invalidViewport = CGRect(x: 225, y: 210, width: 0, height: 465)
        #expect(reveal.correction(in: invalidViewport, request: request) == nil)

        let other = snapshot(selected: "new")
        #expect(reveal.target(for: other) == "new")
        let oversized = try #require(reveal.correctionRequest(for: other))
        reveal.measure("new", frame: CGRect(x: 240, y: 550, width: 270, height: 500))
        #expect(reveal.correction(in: viewport, request: oversized) == nil)
    }

    private func snapshot(
        scope: ReplyQueueReveal.Scope = .mailbox(.smart(.unifiedInbox)),
        selected: String = "deep",
        rows: [String] = ["new", "deep"],
        loading: Bool = false
    ) -> ReplyQueueReveal.Snapshot {
        .init(
            scope: scope,
            selectedMessageId: selected,
            selectedMessageIds: [selected],
            displayedIds: rows,
            isLoading: loading
        )
    }
}
