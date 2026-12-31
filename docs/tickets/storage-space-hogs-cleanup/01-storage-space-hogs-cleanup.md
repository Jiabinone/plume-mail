# Ticket: storage-space-hogs-cleanup-01

## Goal
Implement the Local Storage Space Hogs Analyzer & Selective Cache Eviction end-to-end across Rust (`plume-core`, `plume-protocol`, `plume-store`, `plume-daemon`) and SwiftUI (`PlumeModels`, `PlumeClient`, `StorageSpaceHogsCardView` in `Settings → Connection`).

## Owned Paths
- `crates/plume-core/src/types/storage_hogs.rs` (new)
- `crates/plume-core/src/types/mod.rs` (edit)
- `crates/plume-protocol/src/storage_hogs.rs` (new)
- `crates/plume-protocol/src/lib.rs` (edit)
- `crates/plume-store/src/ops/storage_hogs.rs` (new)
- `crates/plume-store/src/ops/mod.rs` (edit)
- `crates/plume-store/src/store_storage_hogs.rs` (new)
- `crates/plume-store/src/lib.rs` (edit)
- `crates/plume-store/src/ops/tests/storage_hogs_tests.rs` (new)
- `crates/plume-store/src/ops/tests/mod.rs` (edit)
- `crates/plume-daemon/src/rpc/storage_security.rs` (edit)
- `crates/plume-daemon/src/rpc/mod.rs` (edit)
- `apple/Sources/PlumeModels/StorageSpaceHogsModels.swift` (new)
- `apple/Sources/PlumeModels/StorageSpaceHogsL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+StorageHogs.swift` (new)
- `apple/Sources/PlumeApp/Views/StorageSpaceHogsCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/StorageAndSyncHealthView.swift` (edit)
- `apple/Tests/PlumeModelsTests/StorageSpaceHogsTests.swift` (new)
- `docs/specs/storage-space-hogs-cleanup.md`
- `docs/tickets/storage-space-hogs-cleanup/01-storage-space-hogs-cleanup.md`

## Implementation Checklist
1. Add Rust types in `plume-core` and RPC param structs in `plume-protocol`.
2. Implement `compute_storage_space_hogs` and `evict_message_cache` in `plume-store/src/ops/storage_hogs.rs` and async `Store` wrappers in `store_storage_hogs.rs`.
3. Add Rust unit tests in `storage_hogs_tests.rs` verifying ranking, account scoping, cache eviction preserving `messages` metadata, and symlink/path-traversal safety.
4. Wire `storage.space_hogs` and `storage.evict_message_cache` in `plume-daemon/src/rpc/storage_security.rs` and `rpc/mod.rs`.
5. Add Swift models, EN/ZH L10n parity table, `PlumeClient+StorageHogs.swift`, and `StorageSpaceHogsTests.swift`.
6. Build `StorageSpaceHogsCardView.swift` and embed it in `StorageAndSyncHealthView.swift` (with Largest Emails / Heaviest Senders toggle, proportional size bars, per-item & bulk cache eviction, and reclaimed-bytes feedback).
7. Run `bash scripts/check-file-lines.sh`, Rust tests & clippy (`-D warnings`), and Swift tests & build.

## Acceptance Criteria
- `--demo --open-settings connection` renders the Space Hogs card with real seeded message/sender byte breakdowns and proportional bars.
- Evicting a message's local cache reclaims `message_bodies` bytes without deleting the email row, and refreshes storage stats cleanly.
- All Rust & Swift tests pass with zero clippy warnings and all files ≤ 800 lines.
