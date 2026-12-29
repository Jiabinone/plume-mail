# 02: Daemon `attachments.list` RPC, Startup Backfill & Previewable Demo Attachments

**What to build:** Clients can query cross-account attachments via the `attachments.list` JSON-RPC endpoint with category, account, and search filters, existing databases backfill their attachment index automatically on daemon startup, and `--demo` mode provides realistic multi-account attachments (PDF invoice/receipt, PNG image, ZIP archive, TXT/MD documents) whose downloaded bytes are genuinely valid for QuickLook preview.

**Blocked by:** 01 (Core Attachment Classifier, SQLite Attachment Index & Backfill)

**Status:** done

- [x] `plume-protocol` defines `AttachmentsListParams` and re-exports `AttachmentCategory` & `IndexedAttachmentItem` with JSON contract tests.
- [x] `plume-daemon` wires `"attachments.list"` RPC, invokes `backfill_message_attachments_if_needed` on daemon startup, and keeps `SmartFolder::Attachments` handled cleanly anywhere `SmartFolder` is exhaustively matched.
- [x] `crates/plume-daemon/src/demo.rs` seeds multi-account demo attachments (PDF invoice/receipt, PNG image, ZIP archive, TXT/MD docs) without altering existing unread counts, and `demo_attachment_bytes` returns genuinely valid PDF (`%PDF-`), PNG (`\x89PNG`), ZIP (`PK\x03\x04`), and UTF-8 bytes.
- [x] Daemon RPC integration tests verify `attachments.list` filtering (`all`, `pdf_invoice`, `images`, `documents`, `archives`, `account_id`, `query`), `smart_folder_counts.attachments`, and `attachments.download` magic bytes in `--demo` mode.
- [x] Full Rust workspace tests and clippy pass (`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`).
