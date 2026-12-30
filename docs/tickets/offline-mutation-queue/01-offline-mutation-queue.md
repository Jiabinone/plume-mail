# 01: Offline Mutation Queue, Exponential-Backoff Auto-Replay & Pending Sync UI

**What to build:** End-to-end persistent Offline Mutation Queue across `plume-core`, `plume-store`, `plume-daemon`, `plume-protocol`, `PlumeModels`, `PlumeClient`, `AppStore`, and macOS Settings → Connection & Sync Status UI so that offline/failed remote triage mutations (`set_flags`, `move`, `delete`, `set_labels`) are durably queued in SQLite, coalesced, automatically replayed with capped exponential backoff, and inspectable/retryable/discardable in Light/Dark & EN/ZH (with `--demo` pre-seeded showcase).

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `plume-core` defines `#![forbid(unsafe_code)]` offline mutation types (`OfflineMutationKind`, `OfflineMutationStatus`, `OfflineMutationItem`, `OfflineQueueSnapshot`) and capped exponential backoff calculation.
- [ ] `plume-store` adds a `pending_mutations` table with migration, coalescing enqueue logic, due-item selection, retry rescheduling/exhaustion, manual retry reset, and discard operations.
- [ ] `plume-daemon` captures failed remote mutations from flag/move/delete/label RPCs into `pending_mutations`, replays due items on the background scheduler, exposes `offline_queue.list`, `offline_queue.retry_now`, and `offline_queue.discard` RPCs, broadcasts `DaemonEvent::OfflineQueueUpdated`, and pre-seeds interactive demo items in `--demo` mode.
- [ ] `PlumeModels`, `PlumeClient`, and `AppStore` decode and synchronize `OfflineQueueSnapshot` live, exposing `refreshOfflineQueue`, `retryOfflineMutations`, and `discardOfflineMutation`.
- [ ] Settings → Connection (`StorageAndSyncHealthView` + `OfflineQueueSectionView`) displays queued/failed mutations with Retry / Retry All / Discard controls, and `SyncProgressViews` displays a compact pending-sync indicator when items are queued.
- [ ] All new UI strings have 100% EN/ZH localization parity in `Localizable.strings`, verified by unit tests.
- [ ] Rust unit/store tests, Swift unit tests, `cargo clippy --workspace --all-targets -- -D warnings`, and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass.
