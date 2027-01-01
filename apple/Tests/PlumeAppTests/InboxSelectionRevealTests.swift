import PlumeAppCore
import Testing
@testable import PlumeApp

struct InboxSelectionRevealTests {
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
