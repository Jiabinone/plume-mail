# Ticket 01: Multi-Protocol Sync Activity Log & Scrubbed Diagnostics Console

- **ID**: `sync-activity-log-studio-01`
- **Spec**: `docs/specs/sync-activity-log-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Scope
Deliver an end-to-end **Sync Activity Log** spanning `plume-core`, `plume-protocol`, `plume-daemon` (piggybacking on `AccountSyncHealthTelemetry` to avoid touching `DaemonState` or existing test literals), `PlumeClient`, `PlumeModels`, and `PlumeApp` (Connection settings), complete with secret scrubbing, `--demo` fixtures, Markdown diagnostic export, EN/ZH L10n, and targeted unit tests.

## Owned Paths
- `crates/plume-core/src/sync_activity.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-protocol/src/sync_activity.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-daemon/src/sync_activity.rs`
- `crates/plume-daemon/src/lib.rs`
- `crates/plume-daemon/src/demo/sync_activity.rs`
- `crates/plume-daemon/src/demo/mod.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/rpc/sync_account.rs`
- `crates/plume-daemon/src/tests/sync_activity.rs`
- `crates/plume-daemon/src/tests/mod.rs`
- `apple/Sources/PlumeModels/SyncActivityModels.swift`
- `apple/Sources/PlumeModels/SyncActivityL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+SyncActivity.swift`
- `apple/Sources/PlumeApp/Views/SyncActivityLogSheetView.swift`
- `apple/Sources/PlumeApp/Views/SyncActivityLogEntryCardView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+ConnectionPrivacy.swift`
- `apple/Tests/PlumeModelsTests/SyncActivityTests.swift`

## Hard Constraints
- Do NOT add any new field to `DaemonState` (store ring buffer & `active_started_at` on `AccountSyncHealthTelemetry`, which already implements `Default`).
- Preserve `#![forbid(unsafe_code)]` and zero third-party Swift dependencies.
- Do NOT touch `StorageAndSyncHealthView.swift` or bump SQLite schema version.
- Every production file ≤ 800 lines; every test file ≤ 1,000 lines.

## Implementation Steps
1. Add `crates/plume-core/src/sync_activity.rs` (`SyncActivityLevel`, `SyncActivityKind`, `SyncActivityEntry`, `SyncActivitySummary`, `SyncActivityReport`, `clamp_sync_activity_limit`, `scrub_sync_error_message`) and re-export from `lib.rs`.
2. Add `crates/plume-protocol/src/sync_activity.rs` (`SyncActivityLogParams`, `SyncClearActivityLogParams` + re-exports) and re-export from `lib.rs`.
3. Add `crates/plume-daemon/src/sync_activity.rs` (ring-buffer push, `AtomicU64` sequence helper, filtering/sorting/summary builder) and wire into `AccountSyncHealthTelemetry` and the 5 `record_sync_*` methods in `crates/plume-daemon/src/lib.rs`.
4. Add `crates/plume-daemon/src/demo/sync_activity.rs` (realistic multi-protocol demo events) and expose via `demo/mod.rs`.
5. Route and handle `"sync.activity_log"` and `"sync.clear_activity_log"` in `rpc/mod.rs` and `rpc/sync_account.rs`.
6. Add daemon tests in `crates/plume-daemon/src/tests/sync_activity.rs` and register `mod sync_activity;` in `tests/mod.rs`.
7. Add Swift models, L10n (EN/ZH parity), `PlumeClient+SyncActivity.swift`, `SyncActivityLogEntryCardView.swift`, and `SyncActivityLogSheetView.swift`.
8. Mount `SyncActivityLogEntryCardView(store: store)` beneath `StorageAndSyncHealthView(store: store)` inside `SettingsView+ConnectionPrivacy.swift`.
9. Add `apple/Tests/PlumeModelsTests/SyncActivityTests.swift`.

## Verification
- `bash scripts/check-file-lines.sh`
- `cargo check -p plume-core -p plume-protocol -p plume-daemon`
- `cargo test -p plume-daemon sync_activity`
- `swift build --package-path apple --build-tests --disable-index-store`
- `swift test --package-path apple --disable-xctest --filter SyncActivityTests`
