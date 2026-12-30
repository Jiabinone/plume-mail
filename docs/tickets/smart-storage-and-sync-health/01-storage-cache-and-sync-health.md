# 01: Local Storage, Attachment Cache Manager & Sync Health Diagnostics

**What to build:** End-to-end Sync Health Diagnostics and Local Storage / Attachment Cache Manager spanning Rust diagnostics models, SQLite storage introspection & safe cache pruning / `VACUUM`, per-account sync health telemetry in `plume-daemon` (with `--demo` support), JSON-RPC endpoints (`sync.health`, `storage.stats`, `storage.prune_cache`, `storage.vacuum`), and a native macOS SwiftUI diagnostics & storage panel inside Settings → Connection with full EN/ZH localization.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `plume-core` defines `#![forbid(unsafe_code)]` diagnostic structs (`SyncHealthReport`, `AccountSyncHealth`, `StorageBreakdown`, `CachePruneResult`, `VacuumResult`).
- [ ] `plume-store` accurately computes DB/WAL/body/attachment/AI-cache storage stats and safely implements attachment cache pruning (preserving metadata), AI cache clearing, and SQLite `VACUUM`.
- [ ] `plume-daemon` tracks live per-account sync health (IDLE/healthy/syncing/backoff/error + last error + next retry) and exposes `sync.health`, `storage.stats`, `storage.prune_cache`, and `storage.vacuum` RPCs with realistic `--demo` responses.
- [ ] Settings → Connection displays live per-account sync health cards (with per-account Retry action) and a segmented local storage bar with one-click Prune Cache, Clear AI Cache, and Compact Database controls showing reclaimed bytes.
- [ ] All new UI strings are localized in both `en` and `zh-Hans` with 100% key parity verified by Swift tests.
- [ ] Rust build/tests, Swift build/tests, and Zero-Hijack visual QA (`--demo --open-settings connection` via `decision-gate` `ui-qa`) pass cleanly.
