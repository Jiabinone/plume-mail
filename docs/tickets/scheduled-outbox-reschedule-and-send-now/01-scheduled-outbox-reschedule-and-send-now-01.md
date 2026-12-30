# 01: Scheduled Outbox Lifecycle Control (Reschedule, Send Now & Retry Failed)

**What to build:** Complete end-to-end Scheduled Outbox lifecycle actions (`send.reschedule`, `send.send_now`, `send.retry`) across `plume-protocol`, `plume-store` (atomic SQLite state guards preserving idempotent delivery), `plume-daemon` (RPC dispatch + `OutboxUpdated` broadcast + `--demo` seeding), and native SwiftUI (`PlumeClient+ScheduledOutbox`, `AppStore+ScheduledOutbox`, `ScheduledOutboxActionsView`, `ScheduledOutboxL10n`, wired into `MessageDetailView.scheduledDetailView`).

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

## Owned Paths (strictly disjoint)
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-daemon/src/rpc.rs`
- `crates/plume-daemon/src/demo.rs`
- `apple/Sources/PlumeModels/ScheduledOutboxL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+ScheduledOutbox.swift` (new)
- `apple/Sources/PlumeApp/State/AppStore+ScheduledOutbox.swift` (new)
- `apple/Sources/PlumeApp/Views/ScheduledOutboxActionsView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Tests/PlumeAppTests/ScheduledOutboxTests.swift` (new)

## Acceptance Criteria

- [ ] `plume-protocol` defines `OutboxRescheduleParams` and `OutboxActionParams` with clean serde serialization.
- [ ] `plume-store` implements atomic `reschedule_outbox`, `send_now_outbox`, and `retry_failed_outbox` with strict SQLite status guards (`Scheduled`/`UndoWindow` for reschedule & send-now, `Failed` for retry), past-timestamp rejection (`send_at_ts <= now_ts`), and accurate `NotFound` vs `Conflict` error differentiation.
- [ ] `plume-daemon` dispatches `send.reschedule`, `send.send_now`, and `send.retry`, broadcasts `DaemonEvent::OutboxUpdated`, and ensures `--demo` seeds a realistic future-scheduled outbox item visible in `--view scheduled`.
- [ ] `PlumeClient+ScheduledOutbox` and `AppStore+ScheduledOutbox` implement typed RPC calls and state updates without touching `AppStore.swift` or `PlumeClient.swift`.
- [ ] `ScheduledOutboxActionsView` renders in `MessageDetailView.scheduledDetailView(_:)` with Reschedule popover (presets: +2h, Tomorrow 9:00 AM, Next Monday 9:00 AM, and future-validated custom DatePicker), Send Now, Retry Send (for `Failed` items), and Cancel Send, respecting `accessibilityReduceMotion` and Plume Atelier aesthetics.
- [ ] `ScheduledOutboxL10n` provides 100% EN/ZH key and format-placeholder parity, verified by `ScheduledOutboxTests.swift`.
- [ ] Strict `#![forbid(unsafe_code)]`, zero non-test `.unwrap()`/`panic!`, zero third-party Swift deps, `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings` and `swift test --package-path apple` pass, and Zero-Hijack `decision-gate` UI QA passes on `--demo --view scheduled` across Light/Dark × EN/ZH.
