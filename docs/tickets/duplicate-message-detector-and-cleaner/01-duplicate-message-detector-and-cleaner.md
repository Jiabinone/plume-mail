# Ticket: Local Duplicate Message Detector & Safe Cleanup (`duplicate-message-detector-and-cleaner-01`)

## Objective
Implement end-to-end local duplicate message detection and last-copy-protected cleanup across `plume-core`, `plume-protocol`, `plume-store`, `plume-daemon`, `PlumeModels`, `PlumeClient`, and `PlumeApp` (Settings → Connection & Storage).

## Owned Paths
- `crates/plume-core/src/duplicates.rs` (new)
- `crates/plume-core/src/lib.rs` (export `duplicates`)
- `crates/plume-protocol/src/params.rs` (add `StorageScanDuplicatesParams`, `StorageCleanupDuplicatesParams`)
- `crates/plume-protocol/src/lib.rs` (re-export params)
- `crates/plume-store/src/ops/duplicates.rs` (new: scan, canonical ranking, safe cleanup + Rust unit tests)
- `crates/plume-store/src/ops/mod.rs` (export `duplicates` ops)
- `crates/plume-store/src/store_duplicates.rs` (new: `impl Store` wrappers)
- `crates/plume-store/src/lib.rs` (add `mod store_duplicates;`)
- `crates/plume-daemon/src/rpc/storage_security.rs` (dispatch `storage.scan_duplicates` & `storage.cleanup_duplicates`)
- `crates/plume-daemon/src/rpc/mod.rs` (route the 2 new RPC methods to `storage_security::dispatch`)
- `crates/plume-daemon/src/demo/messages.rs` (add 2 realistic cross-folder duplicate copies for `--demo`)
- `apple/Sources/PlumeModels/DuplicateCleanerModels.swift` (new)
- `apple/Sources/PlumeModels/DuplicateCleanerL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+Duplicates.swift` (new)
- `apple/Sources/PlumeApp/Views/DuplicateCleanerCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/StorageAndSyncHealthView.swift` (add `DuplicateCleanerCardView(store: store)`)
- `apple/Tests/PlumeModelsTests/DuplicateCleanerTests.swift` (new)
- `docs/specs/duplicate-message-detector-and-cleaner.md`
- `docs/tickets/duplicate-message-detector-and-cleaner/01-duplicate-message-detector-and-cleaner.md`

## Acceptance Criteria
1. **Rust Safety & Redlines**:
   - `#![forbid(unsafe_code)]` respected in all Rust files.
   - `scan_duplicate_messages` groups by normalized `message_id_header` (with fallback key when empty), ranks canonical keep copy (`INBOX` > `Sent` > `Archive` > custom > `Drafts` > `Trash`, then starred/read/uid).
   - `cleanup_duplicate_messages` enforces the **last-copy safety invariant** inside a transaction: never deletes the sole remaining copy of a duplicate group, reporting `skipped_last_copy_count`.
   - `storage.scan_duplicates` and `storage.cleanup_duplicates` RPCs wired cleanly and emit `DaemonEvent::CountsUpdated` on cleanup.
   - `--demo` seeds 2 cross-folder duplicate copies in `messages.rs`.
2. **Swift Models, Client & UI**:
   - `DuplicateCleanerModels.swift` decodes snake_case JSON from `storage.scan_duplicates` / `storage.cleanup_duplicates`.
   - `DuplicateCleanerL10n.swift` has 100% EN / ZH-Hans key and placeholder parity.
   - `DuplicateCleanerCardView.swift` renders cleanly in Settings → Connection & Storage (`--demo --open-settings connection`) with scan button, KPI summary, expandable group preview (`Keep` vs `Remove` folder pills), and confirmed one-click cleanup with inline feedback.
3. **Verification**:
   - `cargo test -p plume-store duplicates` passes.
   - `cargo clippy --workspace --all-targets -- -D warnings` (or targeted crates) compiles cleanly.
   - `swift test --package-path apple --disable-xctest --filter DuplicateCleanerTests` passes and `swift build --package-path apple` succeeds.
   - All files stay within AGENTS.md line-count limits (≤ 800 prod / ≤ 1,000 test).
