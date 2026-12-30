# Offline Mutation Queue & Exponential-Backoff Auto-Replay

## Problem Statement

When a Plume Mail user is offline (on a flight, switching networks, behind an intermittent VPN, or facing a temporary IMAP/Gmail/Graph/JMAP server outage) and performs message triage actions—marking messages read/unread, starring, archiving/moving, deleting, or updating labels—the daemon currently logs a warning and discards the failed remote mutation. The local SQLite state changes optimistically, but the remote server never receives the mutation, causing silent drift or reversion on the next sync cycle. Users also have no visibility into queued or failed remote mutations and no way to retry or discard stuck operations.

## Solution

Introduce a persistent, SQLite-backed **Offline Mutation Queue** in the Rust engine with automatic coalescing, capped exponential-backoff replay in the daemon scheduler, JSON-RPC inspection and control (`offline_queue.list`, `offline_queue.retry_now`, `offline_queue.discard`), live event notifications, and native macOS SwiftUI visibility in both the sync status indicator and **Settings → Connection** (alongside Sync Health Diagnostics). In `--demo` mode, pre-seed realistic pending and failed queue items so users and automated QA can inspect, retry, and discard mutations immediately.

## User Stories

1. As a frequent traveler, I want my read/unread, star, archive, move, delete, and label actions taken while offline to be durably queued in SQLite, so that my inbox triage is never silently lost when my network drops.
2. As a heavy email user, I want repeated flag changes on the same message while offline (e.g., marking read then unread) to coalesce cleanly into a single pending mutation, so that the replay queue stays compact and accurate.
3. As a user reconnecting to Wi-Fi, I want the daemon scheduler to automatically replay queued mutations in order using capped exponential backoff, so that my remote mailbox catches up without manual intervention.
4. As a user encountering a permanently rejected remote mutation (e.g., a message already expunged remotely or a read-only folder), I want the mutation to transition to a clear `failed` state with a human-readable error message after bounded retries, so that it does not retry forever or block other accounts.
5. As a user inspecting sync reliability, I want to see the count of pending and failed offline mutations in the app's sync status area and inspect the full list in Settings → Connection, so that I always know whether local changes have reached the server.
6. As a user resolving a transient outage, I want a one-click **Retry Now** button (for a single item or all queued items) in Settings → Connection, so that I can flush the queue immediately once connectivity returns.
7. As a user encountering a stale or unwanted failed mutation, I want a **Discard** action to remove it from the queue cleanly, so that my sync health returns to green.
8. As a bilingual user (English / Simplified Chinese), I want all queue statuses, mutation summaries, error hints, and controls to be 100% localized in both languages.
9. As a developer or QA engineer running `--demo`, I want realistic pre-seeded offline queue items that respond interactively to Retry Now and Discard, so that the end-to-end UX can be verified without real network outages.

## Implementation Decisions

- **Core Domain Types (`plume-core`)**:
  - Define pure, `#![forbid(unsafe_code)]` types for offline mutations: `OfflineMutationKind` (`SetFlags`, `MoveMessage`, `DeleteMessage`, `SetLabels`), `OfflineMutationStatus` (`Pending`, `Retrying`, `Failed`), `OfflineMutationItem`, and `OfflineQueueSnapshot` (items + `pending_count`, `failed_count`, `total_count`).
  - Provide deterministic backoff calculation (`next_retry_delay_secs(attempts)`) with capped exponential schedule (`15s, 30s, 60s, 120s, 240s, 300s`) and max attempts (`8`).
- **SQLite Persistence (`plume-store`)**:
  - Add a `pending_mutations` table with schema migration support, indexed by `(status, next_retry_ts)` and `(account_id, message_id)`.
  - Implement atomic store operations:
    - `enqueue_offline_mutation`: inserts or coalesces existing pending mutations for the same `(account_id, message_id, kind)` (and supersedes flag/label updates if a delete mutation is queued for the same message).
    - `list_offline_mutations`: returns ordered queue items and aggregate counts.
    - `list_due_offline_mutations(now_ts, limit)`: selects `pending` items with `next_retry_ts <= now_ts`.
    - `mark_offline_mutation_retrying`, `complete_offline_mutation` (deletes succeeded row), `reschedule_offline_mutation` (increments attempts, computes backoff or marks `failed` when `attempts >= max_attempts`), `force_retry_offline_mutations` (resets `next_retry_ts = now_ts`, `status = 'pending'`, resets exhausted attempts to allow manual retry), and `discard_offline_mutation`.
- **Daemon Capture, Replay & RPC (`plume-daemon` + `plume-protocol`)**:
  - In RPC mutation handlers (`messages.set_flags`, `messages.move`, `messages.delete`, `messages.batch_set_flags`, `messages.batch_move`, `messages.batch_delete`, `messages.set_labels`): when remote backend execution fails (or backend construction/secret lookup fails transiently in non-demo mode), apply the local SQLite update as before AND enqueue a corresponding `pending_mutations` record, then broadcast `DaemonEvent::OfflineQueueUpdated`.
  - In the daemon scheduler loop: periodically (every 15s) claim due mutations, execute them against the account's protocol backend (IMAP/Gmail/Graph/JMAP), complete on success, or reschedule with backoff / mark failed on error, emitting `DaemonEvent::OfflineQueueUpdated` whenever queue state changes.
  - Expose JSON-RPC methods:
    - `offline_queue.list` → `OfflineQueueSnapshot`
    - `offline_queue.retry_now` (`{ mutation_id?: string }`) → replays matching due/failed item(s) immediately (in `--demo` mode, simulates instant success for pending items and transitions demo failed item on retry) and returns updated `OfflineQueueSnapshot`.
    - `offline_queue.discard` (`{ mutation_id: string }`) → removes the item and returns updated `OfflineQueueSnapshot`.
  - In `--demo` mode: seed 2 realistic demo offline queue items (e.g., 1 `pending` archive mutation waiting for retry and 1 `failed` flag mutation with a clear diagnostic message) so the Settings → Connection panel and status badge are immediately demonstrable.
- **macOS SwiftUI Integration (`PlumeModels`, `PlumeClient`, `AppStore`, Views)**:
  - Add `Codable` Swift models for `OfflineMutationKind`, `OfflineMutationStatus`, `OfflineMutationItem`, and `OfflineQueueSnapshot`.
  - Add typed RPC calls on `PlumeClient` and reactive state/actions on `AppStore` (`offlineQueue`, `refreshOfflineQueue()`, `retryOfflineMutations(id:)`, `discardOfflineMutation(id:)`), subscribed to `DaemonEvent::OfflineQueueUpdated`.
  - Render an Atelier-styled **Offline Queue** section inside **Settings → Connection** (`StorageAndSyncHealthView`), showing pending/failed counts, per-item action summary, account badge, attempt counter, next retry / error detail, per-item Retry / Discard buttons, and a bulk **Retry All** action.
  - Surface a compact, non-intrusive pending-sync indicator in `SyncProgressViews` when `offlineQueue.totalCount > 0`.
  - Add complete EN and ZH-Hans strings to `Localizable.strings` with 100% key and format-specifier parity.

## Testing Decisions

- **Rust Unit & Store Tests**:
  - Test backoff schedule bounds, status transitions, and coalescing rules (duplicate `set_flags` coalesces; `delete_message` supersedes earlier `set_flags` on the same message).
  - Test `plume-store` CRUD, due-query ordering, retry exhaustion -> `failed` transition, manual `force_retry`, and `discard`.
  - Test daemon RPC handlers (`offline_queue.list`, `offline_queue.retry_now`, `offline_queue.discard`) in demo and in-memory store contexts.
- **Swift Unit Tests**:
  - Test JSON decoding of `OfflineQueueSnapshot` and `OfflineMutationItem` (snake_case fields, all kinds/statuses).
  - Test EN/ZH localization parity for all new `offline_queue.*` keys.
- **Visual UI QA**:
  - Verify Settings → Connection (`--open-settings connection`) in Light/Dark and EN/ZH via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Queuing full SMTP outbound sends (already handled by the existing two-phase idempotent `outbox` state machine).
- Conflict-resolution UI for remote body edits (emails are immutable once received; only flags/folder/labels/deletion mutate).
- Offline draft body persistence (covered in a separate Compose spec).

## Further Notes

- All Rust code must strictly preserve `#![forbid(unsafe_code)]` with zero non-test `unwrap()`/`expect()` calls.
- All SwiftUI code must use zero third-party dependencies and respect `@MainActor` / structured task cancellation.
