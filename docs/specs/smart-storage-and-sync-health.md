# Local Storage, Attachment Cache Manager & Sync Health Diagnostics

## Problem Statement

Heavy multi-account Plume Mail users accumulate gigabytes of cached email bodies, downloaded attachments, and AI responses in their local SQLite database and cache directories over months of daily use. Meanwhile, when an IMAP/Gmail/Graph/JMAP account hits a transient network error, rate limit, or expired credential and enters exponential backoff, users currently lack a clear diagnostic view showing which accounts are healthy, connected via IMAP IDLE, or backing off—and have no built-in way to inspect local disk usage, prune stale attachment caches, clear AI cache, or compact the SQLite database without manually touching files on disk.

## Solution

Provide an end-to-end **Storage & Sync Health Diagnostics** center built into Plume's Rust daemon and macOS SwiftUI Settings window:

- Track live per-account sync health telemetry inside the background sync supervisor (connection state, last successful sync timestamp, consecutive error count, current backoff interval, next retry timestamp, IDLE active flag, and last error message).
- Compute an accurate local storage breakdown across SQLite database & WAL files, cached message bodies, cached attachment blobs (including per-account totals), and AI cache entries, plus safe maintenance actions: prune cached attachments older than a configurable retention threshold (never deleting remote mail or local message metadata), clear AI cache, and compact the SQLite database (`VACUUM`).
- Surface both live sync health cards (with one-click per-account **Sync Now / Retry**) and an interactive segmented storage usage bar with one-click cleanup controls inside **Settings → Connection** (accessible directly via `--demo --open-settings connection`), fully localized in English and Simplified Chinese.

## User Stories

1. As a multi-account Plume Mail user, I want to see the live sync health status of every configured account (healthy, IDLE listening, syncing, backing off, or error) in Settings, so that I immediately know if any mailbox stopped syncing.
2. As a user with an account experiencing transient network errors, I want to see the last error message, consecutive failure count, and next automatic retry time, so that I can diagnose whether it is a temporary outage or an expired credential.
3. As a user diagnosing a stalled account, I want a one-click **Retry Now** button next to each account's health row, so that I can force an immediate sync attempt without waiting for backoff.
4. As a user with limited MacBook SSD space, I want to see how much disk space Plume uses—broken down by database/metadata, cached message bodies, cached attachments, and AI cache—so that I know what is consuming storage.
5. As a user inspecting storage usage, I want to see per-account cached message and attachment counts/sizes, so that I can identify which account takes up the most space.
6. As a user freeing disk space, I want to prune locally cached attachment payloads older than 30 days (or clear all cached attachment files) with a single click and see exactly how many files and megabytes were reclaimed, without losing any emails or server-side attachments.
7. As a user who wants fresh AI results or smaller local storage, I want a one-click **Clear AI Cache** action that safely removes cached AI summaries/translations/briefings.
8. As a long-term user whose SQLite file has grown fragmented after deletions and pruning, I want a **Compact Database (VACUUM)** button that reclaims unused SQLite pages and reports bytes saved.
9. As a demo evaluator running `--demo --open-settings connection`, I want realistic multi-account sync health states (including healthy IDLE and warning/backoff examples) and realistic storage breakdown metrics to be immediately visible and interactive.
10. As a bilingual user, I want every label, status badge, byte count summary, confirmation message, and toast to render idiomatically in both English (`en`) and Simplified Chinese (`zh-Hans`).

## Implementation Decisions

- **Rust Core Diagnostic Types (`plume-core`)**:
  - Introduce a dedicated diagnostics module exporting `SyncHealthState` (`healthy`, `syncing`, `idle`, `backoff`, `error`, `disabled`), `AccountSyncHealth`, `SyncHealthReport`, `StorageBreakdown`, `AccountStorageSummary`, `CachePruneRequest`, `CachePruneResult`, and `VacuumResult`.
  - Keep all code strictly `#![forbid(unsafe_code)]`.
- **SQLite Storage & Maintenance Operations (`plume-store`)**:
  - Add read-only storage introspection queries returning DB file size, WAL file size, total message count, cached body count & byte total, cached attachment count & byte total, AI cache entry count & byte total, and per-account message/body/attachment aggregates.
  - Add safe maintenance operations:
    - `prune_attachment_cache`: removes locally cached attachment files/blobs older than `older_than_days` (default 30, or `0` to clear all cached payloads) while preserving attachment metadata rows so any attachment can be re-downloaded on demand from the server.
    - `clear_ai_cache`: deletes rows from `ai_cache` and returns deleted count & estimated reclaimed bytes.
    - `vacuum_database`: checkpoints WAL and executes `VACUUM`, returning before/after byte sizes and reclaimed bytes.
- **Sync Health Telemetry (`plume-daemon`)**:
  - Maintain a thread-safe in-memory map on `DaemonState` updated by the sync worker on every sync start, success, IDLE transition, and error/backoff schedule.
  - Expose four JSON-RPC 2.0 endpoints:
    - `sync.health` → returns `SyncHealthReport` (in `--demo` mode, synthesizes realistic demo health entries for demo accounts including IDLE-connected and backoff states).
    - `storage.stats` → returns `StorageBreakdown` (in `--demo` mode, computes live demo store metrics enriched with realistic cached attachment figures).
    - `storage.prune_cache` → accepts `{ older_than_days?: u32, include_ai_cache?: bool }`, returns `CachePruneResult`.
    - `storage.vacuum` → compacts the SQLite store and returns `VacuumResult`.
- **SwiftUI Models, Client, State & Settings UI (`apple/`)**:
  - Add `Codable`, `Sendable` Swift models for storage breakdown, prune/vacuum results, and sync health reports, plus typed `PlumeClient` RPC wrappers and `AppStore` async actions.
  - Render a clean Atelier-styled **Sync Health & Local Storage** module inside Settings → Connection (`SettingsView`), featuring:
    - Per-account sync health rows with semantic status pills (green IDLE/Healthy, amber Backoff, red Error), relative last-sync timestamp, backoff/error details, and a **Retry** button.
    - A horizontal segmented storage bar (Bodies / Attachments / AI Cache / Metadata & Index) with legend, human-readable `ByteCountFormatter` sizes, and action buttons for **Prune Old Cache (30d)**, **Clear AI Cache**, and **Compact Database**, displaying inline reclaimed-space feedback.
  - Add full `en` and `zh-Hans` localization keys with 100% key parity.

## Testing Decisions

- **Rust Unit & Integration Tests**:
  - Test storage stats calculation, attachment cache pruning (verifying metadata survives while cached payload bytes are reclaimed), AI cache clearing, and SQLite `VACUUM` in `plume-store` / `plume-daemon`.
  - Test `sync.health`, `storage.stats`, `storage.prune_cache`, and `storage.vacuum` RPC round-trips in `--demo` and real-store test harnesses.
- **Swift Unit Tests**:
  - Test JSON decoding of `SyncHealthReport`, `StorageBreakdown`, `CachePruneResult`, and `VacuumResult`.
  - Test byte formatting / segment ratio calculations and verify 100% EN/ZH localization parity for all new keys.
- **Visual QA**:
  - Verify via Zero-Hijack macOS UI capture (`--demo --open-settings connection`) in both light/dark and EN/ZH modes, gated by `decision-gate` (`ui-qa`).

## Out of Scope

- Full offline mutation queue replay across network drops (tracked separately).
- Deleting remote messages or server-side attachments during local cache pruning.
- Automatic background scheduled `VACUUM` (manual user-triggered compaction only in this wave).

## Further Notes

- Reclaiming attachment cache must NEVER remove `message_attachments` metadata rows or break the Attachments Hub listing; pruned attachments simply re-fetch cleanly when opened.
