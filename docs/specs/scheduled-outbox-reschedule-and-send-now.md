# Scheduled Outbox Lifecycle Control (Reschedule, Send Now & Retry Failed)

## Problem Statement

Plume Mail supports scheduling emails for later delivery and viewing them in the Scheduled smart view, backed by a two-phase idempotent SQLite Outbox state machine. However, once an email is scheduled (or fails delivery), the Scheduled detail view only offers a destructive "Cancel Send" button. Users cannot reschedule a scheduled email to a new date/time, cannot flush a scheduled email to send immediately ("Send Now"), and cannot retry a failed outbox item without re-composing from scratch.

## Solution

Deliver complete end-to-end Scheduled Outbox lifecycle controls across the Rust daemon/store and native macOS SwiftUI client:

1. **Atomic Rust Outbox Transitions (`plume-protocol`, `plume-store`, `plume-daemon`)**:
   - `send.reschedule`: Atomically updates `send_at_ts` and keeps/sets status to `Scheduled` for items currently in `Scheduled` or `UndoWindow` state, rejecting past timestamps (`ERR_INVALID_PARAMS`) and already-`Sending`/`Sent`/`Canceled`/`Failed` items (`ERR_CONFLICT`).
   - `send.send_now`: Atomically promotes a `Scheduled` or `UndoWindow` item to `Queued` with `send_at_ts = None` so the 1-second outbox scheduler dispatches it immediately, preserving the two-phase idempotent Outbox invariant.
   - `send.retry`: Atomically transitions a `Failed` outbox item back to `Queued` (clearing `last_error` and `next_retry_ts`), rejecting non-`Failed` items cleanly.
   - All three RPCs broadcast `DaemonEvent::OutboxUpdated` so every connected UI and CLI watcher updates in real time.
2. **Native SwiftUI Outbox Action Bar & Reschedule Popover**:
   - Replace the lone Cancel button in the Scheduled detail delivery card with a clean Plume Atelier control group: **Reschedule** (popover with smart presets — In 2 hours, Tomorrow 9:00 AM, Next Monday 9:00 AM, and a custom Date/Time picker validated to be in the future), **Send Now** (with inline busy state), **Retry Send** (shown when status is `Failed`), and **Cancel Send**.
   - Provide clear inline feedback and toast messages, full EN/ZH localization parity, Reduce-Motion compliance, and interactive `--demo --view scheduled` support.

## User Stories

1. As a user with a scheduled email in the Scheduled view, I want to reschedule it to "In 2 hours", "Tomorrow 9:00 AM", "Next Monday 9:00 AM", or a custom date/time, so I can adjust delivery timing without canceling and rewriting the email.
2. As a user who decides an email should go out right away, I want a "Send Now" button on any Scheduled or Undo-Window email, so the daemon queues it immediately without duplicating delivery.
3. As a user whose email failed to send due to a transient network or SMTP issue, I want a "Retry Send" button on the failed outbox item, so I can re-queue it in one click.
4. As a user attempting to reschedule an email to a timestamp in the past, I want both the UI picker and the Rust daemon to reject the past time with a clear message, so invalid schedules are impossible.
5. As a user racing with the 1-second scheduler (where an email just transitioned to `Sending` or `Sent`), I want the daemon to atomically reject `reschedule` or `send_now` with a conflict error instead of corrupting outbox state or sending duplicates.
6. As a user running `--demo --view scheduled`, I want to immediately see a realistic scheduled email and interactively test rescheduling, sending now, or canceling in both Light/Dark and EN/ZH modes.
7. As a user with Reduce Motion enabled, I want action popover and button transitions to respect `accessibilityReduceMotion`.

## Implementation Decisions

- **Protocol & RPC Contracts**:
  - Add `OutboxRescheduleParams { outbox_id: OutboxId, send_at_ts: i64 }` and `OutboxActionParams { outbox_id: OutboxId }` in `plume-protocol`.
  - Dispatch `send.reschedule`, `send.send_now`, and `send.retry` in `plume-daemon` RPC router, emitting `DaemonEvent::OutboxUpdated` on success and returning typed JSON-RPC errors (`ERR_INVALID_PARAMS`, `ERR_NOT_FOUND`, `ERR_CONFLICT`) on invalid transitions.
- **SQLite Atomic Transitions (`plume-store`)**:
  - Implement `reschedule_outbox`, `send_now_outbox`, and `retry_failed_outbox` inside the dedicated SQLite store thread using guarded `UPDATE outbox SET ... WHERE id = ? AND status IN (...)` statements (checking affected row count and reading back current status to distinguish not-found vs conflict).
  - Never allow `reschedule` or `send_now` on `Sending`, `Sent`, `ArchivedInSent`, or `Canceled` items, preserving the two-phase idempotent Outbox invariant.
- **Demo Seeding (`plume-daemon/src/demo.rs`)**:
  - Ensure `--demo` seeds a realistic future-scheduled outbox item (idempotent on repeated runs) so `--view scheduled` is immediately populated and interactive.
- **Swift Client & State Extensions**:
  - Add `PlumeClient+ScheduledOutbox.swift` calling `send.reschedule`, `send.send_now`, and `send.retry`.
  - Add `AppStore+ScheduledOutbox.swift` extension (accessing `internal` `client` and `outboxItems` without modifying `AppStore.swift`) with per-action in-flight guards, optimistic/authoritative `outboxItems` updates, and localized error surfacing.
- **UI & Localization**:
  - Add `ScheduledOutboxL10n.swift` (100% EN/ZH key and format-placeholder parity, no edits to `Localizable.strings`).
  - Add `ScheduledOutboxActionsView.swift` and wire it cleanly into `MessageDetailView.scheduledDetailView(_:)`.

## Testing Decisions

- **Rust Unit/Integration Tests (`plume-store` & `plume-daemon`)**:
  - `reschedule_outbox`: succeeds for `Scheduled` and `UndoWindow`, rejects `send_at_ts <= now_ts`, rejects `Sending`/`Sent`/`Canceled`/`Failed`, and returns `NotFound` for unknown ID.
  - `send_now_outbox`: transitions `Scheduled`/`UndoWindow` to `Queued` with `send_at_ts = None`, rejects `Sent`/`Canceled`/`Sending`.
  - `retry_failed_outbox`: transitions `Failed` to `Queued` and clears `last_error` / `next_retry_ts`, rejects `Scheduled`/`Sent`/`Canceled`.
- **Swift Unit Tests (`ScheduledOutboxTests.swift`)**:
  - Verify smart reschedule preset date computation (In 2 hours, Tomorrow 9:00 AM, Next Monday 9:00 AM) and future-date validation.
  - Verify 100% EN/ZH key and format-placeholder parity in `ScheduledOutboxL10n`.
- **Visual QA**: Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) on `--demo --view scheduled` across Light/Dark × EN/ZH.

## Out of Scope

- Editing the full MIME body/attachments of an already-queued outbox item in-place (users can cancel and re-compose if body edits are needed).
- Third-party Swift dependencies or `unsafe` Rust code.
