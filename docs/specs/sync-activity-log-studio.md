# Spec: Multi-Protocol Sync Activity Log & Scrubbed Diagnostics Console

## Problem
Currently, `plume-daemon` only stores the *latest* `SyncHealthState` and a single `last_error: Option<String>` per account in `AccountSyncHealthTelemetry`. When an IMAP, Gmail, Graph, or JMAP account intermittently slows down, hits exponential backoff, or flaps between `Syncing` and `Error`, users and developers have zero chronological timeline (no timestamps, durations, sequence of retries, or scrubbed diagnostic export) to understand what happened.

## Goals
1. Add a **bounded, secret-scrubbed per-account Sync Activity Ring Buffer** inside `AccountSyncHealthTelemetry` (ZERO new fields on `DaemonState`, so ZERO churn across 25 existing daemon test files and ZERO SQLite schema version bumps!).
2. Automatically capture all existing sync lifecycle transitions inside `record_sync_started`, `record_sync_idle`, `record_sync_success`, `record_sync_backoff`, and `record_sync_error` in `crates/plume-daemon/src/lib.rs`, computing exact `duration_ms` via `active_started_at: Option<std::time::Instant>`.
3. Expose two JSON-RPC 2.0 endpoints:
   - `sync.activity_log` (optional filters: `account_id`, `level` (`info`|`warn`|`error`), `limit` default 100, clamped `1..=250`)
   - `sync.clear_activity_log` (optional `account_id`; clears all when omitted)
4. Scrub potential credentials/tokens (`Bearer ...`, `password=...`, `token=...`, `secret=...`, `Authorization: ...`, URL `user:pass@host`) from recorded error/detail messages before storing or returning over RPC.
5. Seed realistic multi-protocol `--demo` activity entries in `crates/plume-daemon/src/demo/sync_activity.rs` so opening **Settings → Connection** in `--demo` mode immediately displays informative healthy/idle/backoff/error history.
6. Provide a polished macOS SwiftUI **Sync Activity Log Studio** (`SyncActivityLogEntryCardView` + `SyncActivityLogSheetView`) mounted cleanly in `SettingsView+ConnectionPrivacy.swift` right beneath `StorageAndSyncHealthView`, supporting account & severity filtering, live refresh, clear log, summary KPIs, and **Copy Scrubbed Diagnostic Log (Markdown)**.

## Non-Goals
- No SQLite migration / schema bump (strictly bounded in-memory ring buffer: 60 events per account, merged and sorted descending by `ts DESC, seq DESC`).
- No edits to `DaemonState` struct fields or the ~25 existing test files that construct `DaemonState`.
- No edits to `StorageAndSyncHealthView.swift` (514 lines).
- No live TCP/DNS network probing in this ticket (keep scope tight and fast).

## Architecture & Owned Files
### Rust (`#![forbid(unsafe_code)]`)
- `crates/plume-core/src/sync_activity.rs` (+ re-export in `crates/plume-core/src/lib.rs`):
  - `SYNC_ACTIVITY_MAX_PER_ACCOUNT = 60`, `SYNC_ACTIVITY_DEFAULT_LIMIT = 100`, `SYNC_ACTIVITY_MAX_LIMIT = 250`
  - `SyncActivityLevel` (`info`, `warn`, `error`)
  - `SyncActivityKind` (`started`, `succeeded`, `idle_entered`, `backoff`, `error`)
  - `SyncActivityEntry` (`seq`, `ts`, `account_id`, `display_name`, `email`, `protocol`, `kind`, `level`, `duration_ms`, `backoff_secs`, `consecutive_errors`, `message`)
  - `SyncActivitySummary` (`total_count`, `success_count`, `warn_count`, `error_count`, `avg_duration_ms`)
  - `SyncActivityReport` (`generated_at_ts`, `summary`, `entries`)
  - `clamp_sync_activity_limit(limit: Option<usize>) -> usize`
  - `scrub_sync_error_message(raw: &str) -> String` (redacts bearer tokens, key=value secrets, URL credentials, caps length at 280 chars)
- `crates/plume-protocol/src/sync_activity.rs` (+ re-export in `crates/plume-protocol/src/lib.rs`):
  - `SyncActivityLogParams` (`account_id: Option<AccountId>`, `level: Option<SyncActivityLevel>`, `limit: Option<usize>`)
  - `SyncClearActivityLogParams` (`account_id: Option<AccountId>`)
  - Re-exports `SyncActivityEntry`, `SyncActivityKind`, `SyncActivityLevel`, `SyncActivityReport`, `SyncActivitySummary`
- `crates/plume-daemon/src/sync_activity.rs`: Pure helper functions for pushing bounded events, computing durations, building filtered/sorted `SyncActivityReport`, and clearing per-account or all ring buffers.
- `crates/plume-daemon/src/lib.rs` (372 lines): Add `active_started_at: Option<Instant>` and `recent_events: VecDeque<StoredSyncActivityEvent>` to `AccountSyncHealthTelemetry` (both defaulted in `impl Default`), call `sync_activity` helpers inside the 5 existing `record_sync_*` methods, and expose `sync_activity_report(...)` / `clear_sync_activity(...)`.
- `crates/plume-daemon/src/demo/sync_activity.rs` (+ `pub use` in `crates/plume-daemon/src/demo/mod.rs`, 548 lines): Deterministic multi-protocol demo activity entries merged with any live telemetry.
- `crates/plume-daemon/src/rpc/sync_account.rs` (413 lines) & `crates/plume-daemon/src/rpc/mod.rs` (391 lines): Route and handle `"sync.activity_log"` and `"sync.clear_activity_log"`.
- `crates/plume-daemon/src/tests/sync_activity.rs` (+ `mod sync_activity;` in `crates/plume-daemon/src/tests/mod.rs`): Tests for ring buffer capping, ordering, secret scrubbing, filtering, clear semantics, demo report generation, and RPC dispatch.

### Apple (`Swift`, zero third-party deps)
- `apple/Sources/PlumeModels/SyncActivityModels.swift`: Codable Swift mirrors (`SyncActivityLevel`, `SyncActivityKind`, `SyncActivityEntry`, `SyncActivitySummary`, `SyncActivityReport`) + `SyncActivityMarkdownExporter.format(report:localeCode:)` + duration/timestamp formatting helpers.
- `apple/Sources/PlumeModels/SyncActivityL10n.swift`: Full EN & ZH-Hans string parity.
- `apple/Sources/PlumeClient/PlumeClient+SyncActivity.swift`: `getSyncActivityLog(accountId:level:limit:)` and `clearSyncActivityLog(accountId:)`.
- `apple/Sources/PlumeApp/Views/SyncActivityLogEntryCardView.swift`: Compact Settings summary card showing total events, success/warn/error pills, last event summary, and `Open Activity Log` button.
- `apple/Sources/PlumeApp/Views/SyncActivityLogSheetView.swift`: Clean Atelier sheet (≈780×560) with KPI strip, account picker, severity segmented filter (`All / Info / Warn / Error`), Refresh, Clear Log, Copy Diagnostic Markdown, and chronological timeline rows with protocol badge, duration pill, and scrubbed error detail.
- `apple/Sources/PlumeApp/Views/SettingsView+ConnectionPrivacy.swift` (433 lines): Mount `SyncActivityLogEntryCardView(store: store)` cleanly right beneath `StorageAndSyncHealthView(store: store)`.
- `apple/Tests/PlumeModelsTests/SyncActivityTests.swift`: Codable round-trip, Markdown export scrubbing/formatting, summary computation, and EN/ZH-Hans L10n parity tests.

## Acceptance Criteria
1. `#![forbid(unsafe_code)]` preserved across all Rust crates; zero new Swift dependencies; all files ≤ 800 lines (tests ≤ 1,000 lines).
2. Zero changes to `DaemonState` fields (no churn in the 25 existing test files) and zero SQLite schema changes.
3. Sensitive credentials in error strings (Bearer tokens, `password=...`, URL `user:pass@`) are scrubbed before storage and RPC serialization.
4. `sync.activity_log` and `sync.clear_activity_log` work end-to-end in both live and `--demo` modes.
5. `cargo check -p plume-core -p plume-protocol -p plume-daemon`, `cargo test -p plume-daemon sync_activity`, `swift build --package-path apple --build-tests --disable-index-store`, and `swift test --package-path apple --disable-xctest --filter SyncActivityTests` succeed cleanly.
