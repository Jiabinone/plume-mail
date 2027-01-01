import Foundation
import PlumeAppCore
import Testing
@testable import PlumeApp

struct InboxSelectionRevealTests {
    private let viewport = CGRect(x: 225, y: 210, width: 300, height: 465)

    @Test func routeIsNotConsumedBeforeTheFirstListIsReady() {
        var reveal = ReplyQueueReveal()
        let loading = ReplyQueueReveal.Snapshot(
            scope: .mailbox(.smart(.unifiedInbox)),
            selectedMessageId: "deep", selectedMessageIds: ["deep"],
            displayedIds: ["new", "deep"], isLoading: false, isRouting: true
        )
        #expect(reveal.target(for: loading) == nil)
        let ready = snapshot(rows: ["new", "deep"], chosen: "deep")
        #expect(reveal.target(for: ready) == "deep")
        reveal.measure("deep", frame: CGRect(x: 239, y: 991, width: 271, height: 92.5))
        #expect(reveal.correction(in: viewport, selectedId: "deep") == "deep")
        #expect(reveal.correction(in: viewport, selectedId: "deep") == nil)
        #expect(reveal.target(for: ready) == nil)
    }

    @Test func aVisibleSelectionOrUserScrollCancelsTheCorrection() {
        let ready = snapshot(rows: ["new", "deep"], chosen: "deep")
        var reveal = ReplyQueueReveal()
        #expect(reveal.target(for: ready) == "deep")
        reveal.measure("deep", frame: CGRect(x: 239, y: 582.5, width: 271, height: 92.5))
        #expect(reveal.correction(in: viewport, selectedId: "deep") == nil)
        reveal.measure("deep", frame: nil)
        #expect(reveal.correction(in: viewport, selectedId: "deep") == nil)
        #expect(reveal.target(for: snapshot(rows: ["new"], chosen: "new")) == "new")
        reveal.userDidScroll()
        #expect(reveal.correction(in: viewport, selectedId: "new") == nil)
    }

    @Test func onlyTheLatestOrdinaryMailboxTargetCanBeCorrected() {
        var reveal = ReplyQueueReveal()
        #expect(reveal.target(for: snapshot(rows: ["new", "deep"], chosen: "deep")) == "deep")
        #expect(reveal.target(for: snapshot(rows: ["new"], chosen: "new")) == "new")
        #expect(reveal.correction(in: viewport, selectedId: "deep") == nil)
        #expect(reveal.correction(in: viewport, selectedId: "new") == "new")
        let queue = ReplyQueueReveal.Snapshot(
            scope: .needsReply(.all, .longestWaiting),
            selectedMessageId: "deep", selectedMessageIds: ["deep"],
            displayedIds: ["deep"], isLoading: false
        )
        #expect(reveal.target(for: queue) == "deep")
        #expect(reveal.correction(in: viewport, selectedId: "deep") == nil)
    }

    @Test func revealsASingleSelectionAfterTheInboxFinishesLoading() {
        var reveal = ReplyQueueReveal()
        let rows = (30...109).map { "gmail:INBOX:\($0)" }
        let target = "gmail:INBOX:109"

        #expect(reveal.target(for: snapshot(rows: rows, chosen: target, loading: true)) == nil)
        #expect(reveal.target(for: snapshot(rows: rows, chosen: target)) == target)
        #expect(reveal.target(for: snapshot(rows: Array(rows.reversed()), chosen: target)) == nil)
    }

    @Test func onlyRevealsTheNewSelectionWhenItIsInTheRenderedList() {
        var reveal = ReplyQueueReveal()
        let rows = ["pinned", "recent", "older"]
        let folder = SidebarSelection.folder(accountId: "gmail", path: "INBOX", displayName: "Inbox")
        let snapshot: ([String], String, Set<String>) -> ReplyQueueReveal.Snapshot = { rows, target, selectedIds in
            .init(
                scope: ReplyQueueReveal.Scope.ordinaryMailbox(folder),
                selectedMessageId: target,
                selectedMessageIds: selectedIds,
                displayedIds: rows,
                isLoading: false
            )
        }

        #expect(reveal.target(for: snapshot(rows, "pinned", ["pinned"])) == "pinned")
        #expect(reveal.target(for: snapshot([], "pinned", ["pinned"])) == nil)
        #expect(reveal.target(for: snapshot(rows, "pinned", ["pinned"])) == nil)
        #expect(reveal.target(for: snapshot(rows, "older", ["recent", "older"])) == nil)
        #expect(reveal.target(for: snapshot(["recent"], "older", ["older"])) == nil)
        #expect(reveal.target(for: snapshot(rows, "older", ["older"])) == "older")
    }

    @Test func leavesTheExistingSmartQueueScopesInCharge() {
        #expect(ReplyQueueReveal.Scope.ordinaryMailbox(.smart(.needsReply)) == nil)
        #expect(ReplyQueueReveal.Scope.ordinaryMailbox(.smart(.followUp)) == nil)
        #expect(ReplyQueueReveal.Scope.ordinaryMailbox(.smart(.verificationCodes)) == nil)
    }

    private func snapshot(
        rows: [String],
        chosen: String,
        loading: Bool = false
    ) -> ReplyQueueReveal.Snapshot {
        .init(
            scope: ReplyQueueReveal.Scope.ordinaryMailbox(.smart(.unifiedInbox)),
            selectedMessageId: chosen,
            selectedMessageIds: [chosen],
            displayedIds: rows,
            isLoading: loading
        )
    }
}
