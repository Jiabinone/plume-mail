# Ticket: snoozed-queue-timeline-and-reschedule-01

## Goal
Transform Plume Mail's `--view snoozed` into an actionable Snoozed Queue Wake-Up Timeline with time-bucket filters, Soonest Wake-Up sorting, one-click Wake Now / +1d / +1w / Reschedule actions, and multi-bucket `--demo` fixtures.

## Owned Paths (Exclusive)
- `apple/Sources/PlumeModels/SnoozedQueueEngine.swift` (new)
- `apple/Sources/PlumeModels/SnoozedQueueL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/SnoozedQueueBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit)
- `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift` (edit)
- `crates/plume-daemon/src/demo/messages_extra.rs` (edit)
- `apple/Tests/PlumeModelsTests/SnoozedQueueEngineTests.swift` (new)
- `docs/specs/snoozed-queue-timeline-and-reschedule.md`
- `docs/tickets/snoozed-queue-timeline-and-reschedule/01-snoozed-queue-timeline-and-reschedule.md`

## Implementation Checklist
1. **Pure Engine & L10n (`PlumeModels`)**:
   - Create `SnoozedQueueEngine.swift` with `SnoozedQueueBucket`, `SnoozedQueueFilter`, `SnoozedQueueSort`, `SnoozedQueueCounts`, `classify`, `counts`, `filterAndSort`, `nextPushTimestamp`, and bilingual wake countdown formatter.
   - Create `SnoozedQueueL10n.swift` with 100% EN / ZH-Hans key and placeholder parity.
2. **Atelier Bar UI (`SnoozedQueueBarView.swift`)**:
   - Build compact filter pills (`All`, `Today`, `Tomorrow`, `This Week`, `Later`) with live counts and `Soonest Wake` / `Newest` sort toggle.
   - Add selected-message quick actions (`Wake Now`, `+1d`, `+1w`, `Reschedule…`) wired to existing `store.cancelSnooze`, `store.snoozeMessage`, and `SmartSnoozeController.shared.open`.
3. **List & Context-Menu Integration (`MessageListView.swift`, `MessageListView+Actions.swift`)**:
   - Wire `isSnoozedView`, `snoozedFilter`, `snoozedSort`, `displayedMessages`, and `SnoozedQueueBarView` cleanly into `MessageListView.swift` (keep file well under 800 lines).
   - Add `Wake Now`, `Push +1d`, `Push +1w`, and `Reschedule…` to the row context menu in `MessageListView+Actions.swift` when `message.snoozeUntilTs != nil`.
4. **Demo Seed Enrichment (`crates/plume-daemon/src/demo/messages_extra.rs`)**:
   - Add 2 additional realistic snoozed demo messages (so `--demo --view snoozed` spans Waking Today, Tomorrow, and This Week) without breaking any existing demo assertions or the 800-line ceiling.
5. **Unit Tests (`SnoozedQueueEngineTests.swift`)**:
   - Cover bucketing boundaries, sorting, push-timestamp math, countdown formatting, and 100% EN/ZH L10n parity.

## Acceptance & Verification
- `bash scripts/check-file-lines.sh` passes (all files strictly ≤ 800 lines).
- `swift test --package-path apple --disable-xctest --filter SnoozedQueueEngineTests` passes.
- `swift build --package-path apple` succeeds cleanly.
- `cargo clippy -p plume-daemon --all-targets -- -D warnings && cargo test -p plume-daemon demo` passes.
