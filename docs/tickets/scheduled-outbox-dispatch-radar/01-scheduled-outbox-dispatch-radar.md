# Ticket: Scheduled Outbox Dispatch Radar (`scheduled-outbox-dispatch-radar-01`)

## Objective
Add a pure-Swift Scheduled Outbox Dispatch Radar engine, compact Atelier filter/action bar in `MessageListView`, and multi-bucket `--demo` outbox fixtures so `--view scheduled` matches the triage depth of `Follow-Up`, `Snoozed`, and `Sent`.

## Owned Paths
- `apple/Sources/PlumeModels/ScheduledQueueEngine.swift` (new)
- `apple/Sources/PlumeModels/ScheduledQueueL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ScheduledQueueBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit — minimal wiring, keep ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/ScheduledQueueEngineTests.swift` (new)
- `crates/plume-daemon/src/demo/mod.rs` (edit — add idempotent demo outbox items)
- `docs/specs/scheduled-outbox-dispatch-radar.md`
- `docs/tickets/scheduled-outbox-dispatch-radar/01-scheduled-outbox-dispatch-radar.md`

## Implementation Tasks
1. **Pure-Swift Engine (`ScheduledQueueEngine.swift`)**:
   - Define `ScheduledQueueBucket` (`.all`, `.imminent`, `.today`, `.later`, `.failed`), `ScheduledQueueSummary`, and `ScheduledQueueEngine`.
   - Implement `summarize(items:now:calendar:)`, `filter(items:bucket:now:calendar:)`, `countdownLabel(for:now:localeCode:)`, and `shiftedTimestamp(for:deltaSeconds:now:)`.
2. **Bilingual L10n (`ScheduledQueueL10n.swift`)**:
   - Add EN and ZH-Hans strings for bucket labels, next-dispatch countdown phrases, empty-bucket hint, and quick action pills (`Retry Failed`, `Send Next`, `+1h`).
3. **SwiftUI Radar Bar (`ScheduledQueueBarView.swift`) & Wiring (`MessageListView.swift`)**:
   - Build compact `ScheduledQueueBarView` with horizontal `ScrollView(.horizontal, showsIndicators: false)` for bucket pills (preventing narrow-pane ellipsis clipping), next-send countdown micro-header, and one-click action pills calling existing `AppStore` outbox methods (`retryOutboxItem`, `sendOutboxItemNow`, `rescheduleOutboxItem`).
   - Wire `@State private var scheduledFilter: ScheduledQueueBucket = .all` in `MessageListView.swift`, display `ScheduledQueueBarView` when `case .smart(.scheduled) = store.selection` and `!store.outboxItems.isEmpty`, and filter `scheduledOutboxList` accordingly.
4. **Demo Fixtures (`crates/plume-daemon/src/demo/mod.rs`)**:
   - Keep `demo-scheduled-001` and idempotently seed `demo-scheduled-002` (`now + 2_700`), `demo-scheduled-003` (`now + 93_600`), and `demo-scheduled-004` (marked `OutboxStatus::Failed` via `store.update_outbox_status` with a realistic transient SMTP timeout message).
5. **Unit Tests (`ScheduledQueueEngineTests.swift`)**:
   - Cover all 5 buckets, midnight boundary behavior with injected `Calendar`, next-dispatch selection, countdown formatting in EN/ZH, future shift clamping, and 100% EN/ZH L10n key/placeholder parity.

## Verification
- `swift test --package-path apple --disable-xctest --filter ScheduledQueueEngineTests`
- `cargo test -p plume-daemon demo`
- `bash scripts/check-file-lines.sh`
- Zero-Hijack Visual QA target: `--demo --view scheduled` (Light/Dark × EN/ZH-Hans).
