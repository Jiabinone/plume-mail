# 01: Core Attachment Classifier, SQLite Attachment Index & Backfill

**What to build:** Plume Mail deterministically classifies attachments (`pdf_invoice`, `images`, `documents`, `archives`, `other`), maintains a normalized `message_attachments` SQLite index automatically synced on message upsert and backfilled for existing databases, excludes inline/draft/trash attachments at query time, and surfaces the cross-account attachment count in `SmartFolderCounts`.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core::attachments` exports documented `AttachmentCategory`, `IndexedAttachmentItem`, and `classify_attachment(filename, content_type, subject)`.
- [x] `plume-core::types` adds `SmartFolder::Attachments` (`"attachments"`) and `#[serde(default)] pub attachments: u64` on `SmartFolderCounts`.
- [x] `plume-store` creates `message_attachments` (`schema_version = 6`) with indexes and `ON DELETE CASCADE`, maintains rows in `upsert_message` without wiping attachments on header-only re-sync, provides idempotent `backfill_message_attachments_if_needed`, implements `list_attachments` (category/account/escaped-LIKE query/pagination, excluding inline/draft/trash), and updates `smart_folder_counts`.
- [x] Strict TDD unit and SQLite integration tests pass (`cargo test -p plume-core -p plume-store && cargo clippy -p plume-core -p plume-store --all-targets -- -D warnings`).
