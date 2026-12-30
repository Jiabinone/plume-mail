# 01: 10k-Message SQLite Index Optimization, Single-Pass Smart Counts & Store Hardening

**What to build:** Make 10,000+ message mailboxes fast and deterministic at the Rust storage layer by adding schema v9 expression/partial indexes, collapsing `smart_folder_counts`'s repeated `messages` scans into a single conditional-aggregation pass, adding deterministic `id DESC` tie-breaking for paginated `list_messages` queries, tuning SQLite connection PRAGMAs, and removing the remaining non-test `.unwrap()` in `plume-gmail`.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Owned paths:**
- `crates/plume-store/src/schema.rs`
- `crates/plume-store/src/ops.rs`
- `crates/plume-gmail/src/lib.rs`

**Acceptance criteria:**
- [ ] Schema migration `v9` adds idempotent expression/partial indexes covering `lower(folder_path)` + `snooze_until_ts` + `is_pinned DESC, date_ts DESC, id DESC`, Split Inbox categories (`mail_category`), `is_starred = 1`, `follow_up_at_ts IS NOT NULL`, `needs_reply = 1`, and `lower(trim(from_addr))`.
- [ ] Connection initialization configures safe performance PRAGMAs (`PRAGMA temp_store = MEMORY; PRAGMA cache_size = -16000;`) without relaxing durability or WAL safety.
- [ ] `smart_folder_counts` collapses the repeated `messages`-table scans (`unified_inbox`, `needs_reply`, `follow_up`, `snoozed`, `verification_codes`, `inbox_primary`, `inbox_vip`, `inbox_updates`, `inbox_promotions`, `inbox_newsletters`) into a single conditional-aggregation pass while preserving 100% identical count semantics for all 16 fields.
- [ ] `list_messages` uses deterministic ordering (`ORDER BY is_pinned DESC, date_ts DESC, id DESC`) so paginated `LIMIT/OFFSET` queries never duplicate or skip rows sharing the same `date_ts`.
- [ ] The non-test `.unwrap()` in `crates/plume-gmail/src/lib.rs` MIME content-type fallback is replaced with a panic-free fallback while preserving `#![forbid(unsafe_code)]`.
- [ ] Rust regression tests seed a 10,000-message store and verify: (a) exact `smart_folder_counts` parity, (b) `EXPLAIN QUERY PLAN` uses the new v9 indexes on Unified Inbox queries, and (c) multi-page `list_messages` with tied timestamps produces zero duplicates and zero gaps.
- [ ] `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` pass with 0 warnings.
