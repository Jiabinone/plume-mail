# Scheduled Outbox Dispatch Radar & Triage Bar

## Problem Statement

Plume Mail's Smart Views (`Follow-Up`, `Snoozed`, and `Sent`) all provide dedicated triage radar bars for time-based filtering and one-click actions. However, the **Scheduled** smart view (`--view scheduled`) still displays only a bare single-line count header (`scheduledHeaderBar`), and `--demo` seeds only a single scheduled item. Users with multiple queued, upcoming, or failed scheduled emails cannot quickly filter by dispatch horizon (`≤2h`, `Today`, `Later`, `Failed`), see a clear countdown to the next outgoing email, or trigger one-click **Retry Failed** / **Send Next Now** / **Shift +1h** from the list bar.

## Solution

Deliver a cohesive **Scheduled Outbox Dispatch Radar** for `--view scheduled`, backed by a pure-Swift queue bucketing engine and richer multi-state demo data:

1. **Pure-Swift Dispatch Engine (`ScheduledQueueEngine.swift`)**:
   - Classifies `OutboxItem` items into deterministic buckets relative to `now`:
     - `.all`: all outbox items
     - `.imminent`: `UndoWindow`, `Queued`, `Sending`, or `Scheduled` with `sendAtTs <= now + 2 * 3600`
     - `.today`: `Scheduled` items later today (`sendAtTs > now + 2 * 3600` and same calendar day as `now`)
     - `.later`: `Scheduled` items on future calendar days (tomorrow and beyond)
     - `.failed`: items with `status == .failed`
   - Sorts filtered items by urgency (`Failed` first when viewing `.failed`, otherwise earliest `sendAtTs` / `createdAtTs` first) and identifies `nextDispatchItem` with a localized human-readable countdown (`<1m`, `45m`, `3h 15m`, `Tomorrow`).
   - Computes safe future shift timestamps (`shiftedTimestamp(for:deltaSeconds:now:)`, always strictly `> now + 60`) for one-click `+1h` rescheduling.
2. **Bilingual Localization (`ScheduledQueueL10n.swift`)**:
   - Self-contained EN / ZH-Hans dictionary with 100% key and format-placeholder parity verified by unit tests.
3. **Compact Atelier Radar Bar (`ScheduledQueueBarView.swift`)**:
   - Mounted directly beneath `scheduledHeaderBar` in `MessageListView.swift` (minimal wiring, keeping `MessageListView.swift` well under 800 lines).
   - Top status micro-row: shows live next-dispatch summary (e.g. `Next send in 45m` or `1 failed send`) + contextual quick action pill (**Retry Failed** when failed items exist, or **Send Next** / **+1h** on the soonest scheduled item, invoking existing `AppStore` outbox RPCs `retryOutboxItem` / `sendOutboxItemNow` / `rescheduleOutboxItem`).
   - Horizontally scrollable bucket pill strip (`All` / `≤2h` / `Today` / `Later` / `Failed` with counts, hiding zero-count non-All buckets or keeping compact badges so narrow 300pt list panes never clip or wrap).
   - Filters `scheduledOutboxList` by the active `ScheduledQueueBucket` and resets to `.all` when switching away from `.scheduled`.
4. **Rich Multi-Bucket `--demo` Seed (`crates/plume-daemon/src/demo/mod.rs`)**:
   - Expand `--demo` outbox seeding idempotently from 1 item to 4 realistic items covering all radar buckets:
     - `demo-scheduled-002`: imminent (`now + 2_700`, +45m)
     - `demo-scheduled-001`: existing (`now + 28_800`, +8h)
     - `demo-scheduled-003`: later (`now + 93_600`, +26h)
     - `demo-scheduled-004`: failed (`OutboxStatus::Failed` with realistic transient SMTP error) so users and visual QA immediately see the Failed badge and one-click Retry workflow.

## Acceptance Criteria

- `ScheduledQueueEngine` accurately buckets items across `all`/`imminent`/`today`/`later`/`failed`, computes next-dispatch countdowns, and guarantees shifted reschedule timestamps are strictly in the future.
- `ScheduledQueueBarView` filters `scheduledOutboxList` cleanly in narrow (~300pt) list columns without text clipping, and quick actions (`Retry Failed`, `Send Next`, `+1h`) invoke existing daemon outbox RPCs with busy-state guards.
- `--demo --view scheduled` displays all 4 seeded outbox items across multiple buckets including 1 retryable failed item.
- `ScheduledQueueL10n` has 100% EN/ZH key and placeholder parity.
- All Rust (`plume-daemon`) and Swift (`ScheduledQueueEngineTests`) tests pass and all modified files remain ≤ 800 lines.
