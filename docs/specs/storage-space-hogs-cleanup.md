# Local Storage Space Hogs Analyzer & Selective Cache Eviction (`storage-space-hogs-cleanup`)

## 1. Problem & Product Value
In **Settings → Connection** (`--open-settings connection`), `StorageAndSyncHealthView` currently shows only aggregate totals (`storage.stats`) and age-based pruning (`storage.prune_cache`). Users have no way to discover *which specific emails or senders* consume the most local SQLite/attachment cache space, nor selectively evict heavy local bodies/attachments without deleting the message from the server.

## 2. Architecture & End-to-End Contract
### 2.1 Rust Core Types (`crates/plume-core/src/types/storage_hogs.rs`)
- `StorageHeavyMessage`:
  - `message_id: String`, `account_id: String`, `subject: String`, `from_address: String`, `from_name: Option<String>`, `date_ts: i64`, `body_bytes: u64`, `attachment_bytes: u64`, `attachment_count: u64`, `total_bytes: u64`.
- `StorageHeavySender`:
  - `sender_address: String`, `sender_name: Option<String>`, `message_count: u64`, `attachment_count: u64`, `total_bytes: u64`.
- `StorageSpaceHogsReport`:
  - `top_messages: Vec<StorageHeavyMessage>`, `top_senders: Vec<StorageHeavySender>`, `total_reclaimable_bytes: u64`.
- `EvictMessageCacheResult`:
  - `evicted_messages: u64`, `reclaimed_body_bytes: u64`, `reclaimed_attachment_bytes: u64`.
- Re-export from `crates/plume-core/src/types/mod.rs`.

### 2.2 Protocol Params (`crates/plume-protocol/src/storage_hogs.rs`)
- `StorageSpaceHogsParams { account_id: Option<AccountId>, limit: Option<usize> }` (clamped to `1..=50`, default `10`).
- `StorageEvictCacheParams { message_ids: Vec<MessageId> }` (validated non-empty, max 200 IDs).
- Re-export from `crates/plume-protocol/src/lib.rs`.

### 2.3 SQLite Store Operations (`crates/plume-store/src/ops/storage_hogs.rs` + `store_storage_hogs.rs`)
- `compute_storage_space_hogs(conn, account_id, limit) -> StoreResult<StorageSpaceHogsReport>`:
  - Computes per-message `body_bytes` from `message_bodies` (`LENGTH(CAST(text_body AS BLOB)) + COALESCE(LENGTH(CAST(html_body AS BLOB)), 0)`) + `attachment_bytes` & `attachment_count` from `attachments` table (`COALESCE(SUM(size_bytes), 0)`).
  - Ranks top `limit` messages by `body_bytes + attachment_bytes DESC` (filtered by `account_id` if provided, excluding 0-byte rows).
  - Aggregates top `limit` senders by `LOWER(from_addr)` summing `body_bytes + attachment_bytes`, `COUNT(*)`, and attachment counts.
  - Sums `total_reclaimable_bytes` across `top_messages`.
- `evict_message_cache(conn, attachment_cache_dir, message_ids) -> StoreResult<EvictMessageCacheResult>`:
  - For each `message_id`: measures and deletes its `message_bodies` row inside a transaction while **preserving** the `messages` metadata row and `attachments` index rows (so emails remain searchable and re-downloadable on demand).
  - If `attachment_cache_dir` is provided, safely removes any cached files matching the message's sanitized attachment cache path without following symlinks or allowing path traversal.
- Expose async wrappers on `Store` in a dedicated sibling module `crates/plume-store/src/store_storage_hogs.rs` (only 1 line `mod store_storage_hogs;` added to `crates/plume-store/src/lib.rs` to stay well under 800 lines).

### 2.4 Daemon RPC (`crates/plume-daemon/src/rpc/storage_security.rs` & `rpc/mod.rs`)
- Register `"storage.space_hogs"` and `"storage.evict_message_cache"` in `rpc/mod.rs` routing to `storage_security::dispatch`.
- In `storage_security.rs`: validate params, call `state.store.compute_storage_space_hogs(...)` and `state.store.evict_message_cache(...)`, return JSON.

### 2.5 SwiftUI Models, Client & Atelier Card
- `apple/Sources/PlumeModels/StorageSpaceHogsModels.swift`: Codable mirrors of the 4 Rust structs + pure proportional bar ratio (`ratio(for:maxBytes:)`) and human byte formatting helpers.
- `apple/Sources/PlumeModels/StorageSpaceHogsL10n.swift`: 100% EN / ZH-Hans parity dictionary.
- `apple/Sources/PlumeClient/PlumeClient+StorageHogs.swift`: `storageSpaceHogs(accountId:limit:)` and `evictMessageCache(messageIds:)`.
- `apple/Sources/PlumeApp/Views/StorageSpaceHogsCardView.swift`:
  - Embedded in `StorageAndSyncHealthView.swift` right below `storageCard`.
  - Segmented switcher: **Largest Emails** (`最大邮件`) vs **Heaviest Senders** (`高占用发件人`).
  - Each row shows proportional horizontal size bar, formatted size (`4.2 MB`), attachment pill, sender/subject, and for emails a 1-click **Evict Cache** button (`释放本地缓存`) that reclaims local cache without touching the remote server, refreshing both `StorageSpaceHogsCardView` and `store.refreshDiagnostics()`.
  - Includes a compact **Reclaim Top Listed** button with confirmation and inline reclaimed-bytes feedback banner.

## 3. Non-Goals & Redlines
- Never delete remote server messages or local `messages` metadata rows during cache eviction.
- Strict `#![forbid(unsafe_code)]`, zero third-party Swift dependencies, all prod files ≤ 800 lines.

## 4. Verification
- `cargo test -p plume-store storage_hogs`
- `cargo clippy -p plume-core -p plume-protocol -p plume-store -p plume-daemon --all-targets -- -D warnings`
- `swift test --package-path apple --filter StorageSpaceHogsTests`
- `bash scripts/check-file-lines.sh`
- Visual check target: `--demo --open-settings connection` (Light/Dark × EN/ZH-Hans).
