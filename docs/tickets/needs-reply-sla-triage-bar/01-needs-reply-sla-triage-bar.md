# Ticket: needs-reply-sla-triage-bar-01

## Goal
Ship the Needs Reply SLA & Triage Bar (`--view needs_reply`) end-to-end: pure-Swift SLA bucketing/sorting engine, EN/ZH-Hans L10n parity, Atelier horizontally-scrollable triage bar, `MessageListView` + context-menu wiring, enriched `--demo` fixtures, and unit tests.

## Owned Paths
- `apple/Sources/PlumeModels/NeedsReplySlaEngine.swift` (new)
- `apple/Sources/PlumeModels/NeedsReplySlaL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/NeedsReplySlaBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit)
- `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift` (edit)
- `apple/Tests/PlumeModelsTests/NeedsReplySlaEngineTests.swift` (new)
- `crates/plume-daemon/src/demo/messages.rs` (edit)
- `docs/specs/needs-reply-sla-triage-bar.md`
- `docs/tickets/needs-reply-sla-triage-bar/01-needs-reply-sla-triage-bar.md`

## Implementation Checklist
1. Implement `NeedsReplySlaEngine.swift` and `NeedsReplySlaL10n.swift` in `PlumeModels` (0ms deterministic bucketing, FIFO/newest sorting, wait-age formatting, stale detection, 100% EN/ZH parity).
2. Add `NeedsReplySlaEngineTests.swift` covering all buckets, VIP matching (case-insensitive), FIFO vs newest sort, stale >7d filtering, wait-age formatting in EN/ZH, and strict L10n key & placeholder parity.
3. Build `NeedsReplySlaBarView.swift` with horizontal scroll for bucket pills (no truncation at 300px width), max-wait SLA indicator, sort switcher, and `Clear >7d` batch dismiss action.
4. Wire `NeedsReplySlaBarView` into `MessageListView.swift` and `MessageListView+Actions.swift` (plus context-menu "No Reply Needed" action using existing `store.setMessagesNeedsReply`).
5. Enrich `crates/plume-daemon/src/demo/messages.rs` with 4 realistic `needs_reply: true` messages across Overdue VIP, Overdue >24h, Today, and Stale >7d.
6. Run `bash scripts/check-file-lines.sh`, `swift test --package-path apple --filter NeedsReplySlaEngineTests`, `swift build --package-path apple`, and `cargo test -p plume-daemon demo`.

## Acceptance Criteria
- `--demo --view needs_reply` displays the SLA bar with accurate counts across All / >24h / VIP / Today and no pill truncation at 300px list width.
- Toggling `Longest Wait` vs `Newest` reorders messages deterministically; clicking `Clear >7d` or row context-menu `No Reply Needed` clears `needs_reply` via daemon RPC with undo support.
- All unit tests pass and all modified/created files stay ≤ 800 lines.
