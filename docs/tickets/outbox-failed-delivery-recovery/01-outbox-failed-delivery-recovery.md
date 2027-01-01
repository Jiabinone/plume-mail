# Ticket 01: Outbox Failed-Delivery Diagnostics & Recovery Console (`outbox-failed-delivery-recovery-01`)

## Goal
Close the critical reliability gap where failed outgoing sends (`OutboxStatus::Failed`) disappear under `pending_only` filtering with no retry, error diagnosis, or draft recovery path.

## Owned Paths
- `crates/plume-store/src/ops/outbox.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-store/src/ops/tests/messages_and_outbox.rs`
- `crates/plume-daemon/src/rpc/compose.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/demo/mod.rs`
- `apple/Sources/PlumeModels/OutboxRecoveryModels.swift`
- `apple/Sources/PlumeModels/OutboxRecoveryL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+OutboxRecovery.swift`
- `apple/Sources/PlumeApp/State/AppStore+OutboxRecovery.swift`
- `apple/Sources/PlumeApp/Views/OutboxRecoveryBannerView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+States.swift`
- `apple/Sources/PlumeApp/Views/MessageListView.swift`
- `apple/Tests/PlumeModelsTests/OutboxRecoveryTests.swift`

## Requirements
1. **Strict constraints**: `#![forbid(unsafe_code)]`, zero third-party Swift deps, production files ≤ 800 lines (watch `MessageListView.swift` carefully — it starts at 762 lines!), test files ≤ 1,000 lines, no edits outside `owned_paths`.
2. **Rust Store (`crates/plume-store/src/ops/outbox.rs`, `lib.rs`)**:
   - Preserve existing `list_outbox(pending_only)` behavior unchanged.
   - Add `retry_outbox`, `discard_outbox`, and `get_outbox_request` with strict state validation (`retry` only from `Failed`; `discard` only from `Failed` or `Canceled`).
   - Add thin async wrappers on `StoreHandle` in `lib.rs`.
3. **Daemon RPC & Demo (`crates/plume-daemon/src/rpc/compose.rs`, `rpc/mod.rs`, `demo/mod.rs`)**:
   - Expose `outbox.retry`, `outbox.discard`, `outbox.get_request` using a local `OutboxIdParam` deserialized struct inside `compose.rs` (zero edits to `plume-protocol`).
   - Emit `DaemonEvent::OutboxUpdated` and `emit_counts(state)` appropriately.
   - Seed 2 realistic failed outbox sends (auth expired `535` + transient timeout `421`) in `demo/mod.rs` so `--demo --view scheduled` showcases recovery immediately.
4. **Swift Models & L10n (`OutboxRecoveryModels.swift`, `OutboxRecoveryL10n.swift`)**:
   - Deterministic `OutboxFailureCategory` classifier (`authentication`, `networkTimeout`, `recipientRejected`, `messageTooLarge`, `rateLimited`, `serverTemporary`, `unknown`).
   - `OutboxQueuePartition` helper splitting `failed` items ahead of pending scheduled/queued items.
   - 100% EN/ZH-Hans key and placeholder parity.
5. **Client & State (`PlumeClient+OutboxRecovery.swift`, `AppStore+OutboxRecovery.swift`)**:
   - Add RPC wrappers and store actions: `refreshOutboxWithFailures()`, `retryFailedOutbox(id:)`, `retryAllFailedOutbox()`, `discardFailedOutbox(id:)`, `restoreFailedOutboxToDraft(id:)` (saves real draft with full `SendRequest` payload and surfaces confirmation toast).
6. **UI (`OutboxRecoveryBannerView.swift`, `MessageDetailView+States.swift`, `MessageListView.swift`)**:
   - Render `OutboxFailedSummaryBar` in `MessageListView.swift` when failed items exist (plus danger status pill for `.failed` rows and `.task(id: store.selection)` refresh). Keep `MessageListView.swift` diff ≤ 15 lines so total lines stay < 800.
   - Render `OutboxRecoveryDetailCard` in `MessageDetailView+States.swift` for `.failed` items with diagnosis badge, selectable raw error, attempt count, **Retry Send**, **Restore to Draft**, and **Discard** buttons.
7. **Tests (`messages_and_outbox.rs`, `OutboxRecoveryTests.swift`)**:
   - Rust tests for state transitions, invalid-state errors, deletion, and payload fidelity.
   - Swift tests for all 7 failure classifications, queue partitioning, and 100% EN/ZH parity.

## Verification
- `cargo test -p plume-store -p plume-daemon`
- `cargo clippy -p plume-store -p plume-daemon --all-targets -- -D warnings`
- `swift test --package-path apple --disable-xctest --filter OutboxRecoveryTests`
- `swift build --package-path apple`
- `bash scripts/check-file-lines.sh`
