# Local Duplicate Message Detector & Safe Cleanup

## Problem Statement

Multi-account and IMAP/Gmail users frequently accumulate duplicate copies of the exact same email across folders (e.g., IMAP UID re-syncs, Gmail `[Gmail]/All Mail` vs `INBOX` copies, or repeated `.eml`/`.mbox` local imports) sharing the same `message_id_header` or identical `(account_id, subject, from_addr, date_ts)`. These redundant copies waste SQLite storage, clutter search results, and dilute local RAG context, yet Plume Mail currently has no duplicate scanner or safe deduplication workflow.

## Solution

Deliver a full-stack, safe, local-first duplicate message detector and cleanup workflow spanning `plume-core`, `plume-protocol`, `plume-store`, `plume-daemon`, and the native macOS SwiftUI Settings → Connection & Storage view:

1. **Core Domain Types (`crates/plume-core/src/duplicates.rs`)**:
   - `DuplicateCopyInfo`: `message_id`, `account_id`, `folder_path`, `subject`, `from_addr`, `date_ts`, `raw_size`, `is_starred`, `is_read`, `is_canonical_keep`.
   - `DuplicateMessageGroup`: `dedup_key`, `subject`, `from_addr`, `date_ts`, `keep_copy: DuplicateCopyInfo`, `redundant_copies: Vec<DuplicateCopyInfo>`, `reclaimable_bytes: u64`.
   - `DuplicateScanReport`: `total_groups: usize`, `total_redundant_copies: usize`, `total_reclaimable_bytes: u64`, `groups: Vec<DuplicateMessageGroup>`.
   - `DuplicateCleanupResult`: `removed_count: usize`, `skipped_last_copy_count: usize`, `reclaimed_bytes: u64`.
2. **SQLite Scanner & Last-Copy-Protected Cleaner (`crates/plume-store/src/ops/duplicates.rs` + `store_duplicates.rs`)**:
   - `scan_duplicate_messages(conn, account_id: Option<&AccountId>, limit: usize)`:
     - Groups rows in `messages` by normalized `LOWER(TRIM(message_id_header))` when non-empty, or fallback key `account_id || '|' || LOWER(TRIM(subject)) || '|' || LOWER(TRIM(from_addr)) || '|' || date_ts` when `message_id_header` is null/empty.
     - Filters to groups with `COUNT(*) > 1`.
     - Ranks the canonical **keep** copy deterministically: folder priority (`INBOX` > `Sent` > `Archive` > custom > `Drafts` > `Trash`), then `is_starred DESC`, then `is_read DESC`, then `uid ASC`, then `id ASC`.
     - Computes `reclaimable_bytes` from `raw_size` of redundant copies.
   - `cleanup_duplicate_messages(conn, message_ids: &[MessageId])`:
     - **Safety Invariant**: For every requested `message_id`, resolves its duplicate group in SQLite and **refuses to delete** if deleting it would leave 0 copies in that group (incrementing `skipped_last_copy_count`).
     - Deletes verified redundant `messages` rows (and cleans orphaned `message_labels` / `message_attachments` via foreign key / explicit cleanup) inside a single SQLite transaction, returning `DuplicateCleanupResult`.
3. **Daemon RPCs & Demo Fixtures (`plume-protocol`, `plume-daemon`)**:
   - `storage.scan_duplicates` (`StorageScanDuplicatesParams { account_id: Option<AccountId>, limit: Option<usize> }`) → `DuplicateScanReport`.
   - `storage.cleanup_duplicates` (`StorageCleanupDuplicatesParams { message_ids: Vec<MessageId> }`) → `DuplicateCleanupResult`, broadcasting `DaemonEvent::CountsUpdated`.
   - Add 2 realistic duplicate copies in `crates/plume-daemon/src/demo/messages.rs` (e.g., Archive copies sharing `message_id_header` with existing `gmail:INBOX` messages) so `--demo --open-settings connection` immediately demonstrates live duplicate detection and safe cleanup.
4. **Native macOS SwiftUI Card (`DuplicateCleanerCardView.swift`)**:
   - Integrated into `StorageAndSyncHealthView.swift` right below `StorageSpaceHogsCardView`.
   - Displays scan summary (duplicate groups, redundant copies, reclaimable bytes), expandable per-group preview highlighting the **Keep** folder vs **Remove** folder badges, a **Scan** refresh button, and a **Clean Redundant Copies** action with confirmation and inline result feedback.
   - 100% EN / ZH-Hans parity via `DuplicateCleanerL10n.swift`.

## Testing Decisions

- **Rust (`crates/plume-store/src/ops/duplicates.rs`)**:
  - Groups by `message_id_header` and by fallback `(account_id, subject, from_addr, date_ts)`.
  - Verifies canonical keep ranking (`INBOX` beats `Archive` and `Trash`; starred beats unstarred).
  - Verifies **last-copy safety invariant**: passing all message IDs of a duplicate group removes `N - 1` copies and skips the final remaining copy (`skipped_last_copy_count == 1`).
  - Clean database returns 0 groups and 0 reclaimable bytes.
- **Swift (`apple/Tests/PlumeModelsTests/DuplicateCleanerTests.swift`)**:
  - Codable snake_case decoding for `DuplicateScanReport` and `DuplicateCleanupResult`.
  - Redundant ID collection helper & byte formatting.
  - 100% EN/ZH key and format-placeholder parity in `DuplicateCleanerL10n`.

## Out of Scope

- Remote IMAP `EXPUNGE` of deleted duplicates (cleanup operates safely on local SQLite index first).
- Fuzzy body-similarity deduplication.
