# Attachments & Receipts Hub (Cross-Account Indexed Attachment Search, Filtering, QuickLook & Jump to Source)

## Problem Statement

Users frequently need to locate a PDF invoice, receipt, image mockup, or release archive buried across multiple email accounts and weeks of threads. Currently, Plume Mail only exposes attachments inside an already-opened email detail view—forcing users to guess which message or account contained a file, with no way to browse all attachments by file type, search filenames across accounts, preview with native macOS QuickLook, or jump back to the originating email.

## Solution

Build a local-first **Attachments & Receipts Hub** directly integrated into Plume Mail's Smart Tools section:

1. **Deterministic Attachment Classification & SQLite Index (`plume-core`, `plume-store`)**: Classify every attachment into `pdf_invoice`, `images`, `documents`, `archives`, or `other` using MIME type, extension, and invoice/receipt hints. Maintain an indexed `message_attachments` SQLite table updated atomically on message upsert, cleaned up via cascade deletes, and backfilled idempotently for existing databases. Exclude inline CID assets, drafts, and trashed messages cleanly at query time.
2. **Daemon `attachments.list` RPC & Real Previewable Demo Files (`plume-protocol`, `plume-daemon`)**: Expose `attachments.list` with category, account, filename/sender/subject search, and pagination filters, add `SmartFolder::Attachments` + `SmartFolderCounts.attachments`, and seed realistic valid demo attachments (valid PDF receipt/invoice, PNG image, ZIP archive, TXT/MD documents) so QuickLook and Reveal in Finder work genuinely in `--demo` mode.
3. **macOS Attachments Hub UI with Native QuickLook (`PlumeModels`, `PlumeClient`, `PlumeApp`)**: Add `附件中心 / Attachments` to the Sidebar Smart Tools and Command Palette, with a calm 2-pane Plume Atelier hub featuring search, category/account filters, on-demand download + native `QLPreviewPanel` QuickLook preview, Save Copy, Reveal in Finder, and one-click Jump to Source Email.

## User Stories

1. As a user managing multiple accounts, I want a dedicated **Attachments / 附件中心** view under Smart Tools that aggregates all non-inline attachments across every account in one chronological list.
2. As a user doing expense reimbursement, I want a one-click **PDF & Receipts / PDF 票据** filter pill to immediately isolate PDF invoices, receipts, and statements without digging through folders.
3. As a user looking for a specific file, I want to filter by category (`All`, `PDF & Receipts`, `Images`, `Documents`, `Archives`), filter by account, and search by filename, sender, or email subject instantaneously from local SQLite.
4. As a macOS user inspecting an attachment, I want one-click native **QuickLook** preview (`QLPreviewPanel`), **Save Copy**, and **Reveal in Finder** without manually hunting in temporary directories.
5. As a user who found an invoice or design asset in the Attachments Hub, I want a one-click **Open Source Email / 查看原邮件** action that jumps directly to that email in its mailbox/reading pane.
6. As a user who deletes an email or moves it to Trash, I want its attachments to disappear automatically from the Attachments Hub without leaving dead entries.

## Implementation Decisions

- **Pure Attachment Classifier & Types (`plume-core::attachments`)**:
  - `AttachmentCategory` (`snake_case`): `all`, `pdf_invoice`, `images`, `documents`, `archives`, `other`.
  - `classify_attachment(filename: &str, content_type: &str, subject: &str) -> AttachmentCategory`:
    - PDFs (`application/pdf` or `.pdf`) always classify as `pdf_invoice`.
    - Non-image documents whose filename or subject strongly indicates billing/receipts (`invoice`, `receipt`, `bill`, `statement`, `发票`, `账单`, `收据`, `报销`, `行程单`) classify as `pdf_invoice` when PDF/doc, while standard raster/vector images (`image/*` or `.png`/`.jpg`/`.jpeg`/`.gif`/`.webp`/`.heic`/`.heif`/`.svg`/`.bmp`/`.tiff`) classify as `images` (unless filename explicitly denotes an invoice/receipt).
    - Archives (`.zip`, `.tar`, `.gz`, `.tgz`, `.bz2`, `.xz`, `.7z`, `.rar`, `.dmg`, archive MIME types) classify as `archives`.
    - Documents (`.doc`, `.docx`, `.xls`, `.xlsx`, `.ppt`, `.pptx`, `.txt`, `.md`, `.csv`, `.rtf`, `.pages`, `.numbers`, `.key`, `.odt`, `.ods`, `.odp`, `.json`, `.xml`, `text/*`, office MIME types) classify as `documents`.
    - Fallback: `other`.
  - `IndexedAttachmentItem { message_id, account_id, part_id, filename, content_type, size_bytes, category, is_inline, sender_name, sender_addr, subject, message_date_ts }`.
  - Add `SmartFolder::Attachments` (`"attachments"`) and `#[serde(default)] pub attachments: u64` on `SmartFolderCounts`.
- **SQLite Indexed Table & Query (`plume-store`)**:
  - Add `message_attachments` table (`schema_version = 6`) with `PRIMARY KEY (message_id, part_id)`, `FOREIGN KEY (message_id) REFERENCES messages(id) ON DELETE CASCADE`, `FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE`, and composite indexes on `(is_inline, message_date_ts DESC)`, `(category, is_inline, message_date_ts DESC)`, and `(account_id, is_inline, message_date_ts DESC)`.
  - Maintain rows inside `upsert_message` transaction (replace rows for `message_id` when attachments are provided; preserve existing rows when re-syncing header-only metadata where `attachments` is empty and `has_attachments` was already set? Better: only overwrite `message_attachments` when `!input.attachments.is_empty()` or message is newly inserted, avoiding wiping attachment index on metadata-only re-sync!).
  - Provide idempotent `backfill_message_attachments_if_needed` (called on daemon startup) that populates `message_attachments` for existing DB messages where `has_attachments = 1` from `message_bodies.attachments_json`.
  - `list_attachments`: joins `messages m` and excludes `a.is_inline = 1`, `m.is_draft = 1`, and messages sitting in `Trash` or `Drafts` folders; filters by `category`, `account_id`, and escaped ASCII-lowercased `LIKE` across `filename`, `sender_name`, `sender_addr`, `subject`.
  - `smart_folder_counts`: populates `attachments` using the exact same visibility filter.
- **Daemon RPC & Real Demo Attachments (`plume-protocol`, `plume-daemon`)**:
  - `AttachmentsListParams { category?: String, account_id?: AccountId, query?: String, limit: usize, offset: usize }`.
  - RPC method `"attachments.list"` → `Vec<IndexedAttachmentItem>`.
  - Update `demo.rs` to seed realistic multi-account attachments (PDF invoice/receipt, PNG image, ZIP archive, TXT/MD docs) with `demo_attachment_bytes` returning genuine valid PDF, PNG, ZIP, and UTF-8 bytes so QuickLook works end-to-end offline. Keep newly added demo email `is_read: true` so existing unread count assertions remain stable.
- **macOS Attachments Hub & QuickLook (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - `AttachmentHubModels.swift` mirroring `AttachmentCategory` and `IndexedAttachmentItem`, plus file-type SF Symbol and human-readable helpers.
  - Add `SmartFolder.attachments` (`"attachments"`), `SmartFolderCounts.attachments` (default `0`), and `--view attachments` (plus aliases `attachment`, `receipts`) in `PlumeLaunchOptions`.
  - `PlumeClient.listAttachments(category:accountId:query:limit:offset:)` calling `"attachments.list"`.
  - `AttachmentsHubView.swift` (`AttachmentsHubListView` + `AttachmentsHubDetailView`) routed in `MainSplitView` when `selection == .smart(.attachments)`:
    - Clean 2-pane Atelier layout matching `SubscriptionHubView`, with search bar, wrapping/compact category filter pills, optional account menu, scannable attachment cards, detail studio card with QuickLook (`QLPreviewPanel` via `QuickLookUI`), Save Copy (`NSSavePanel`), Reveal in Finder, and Open Source Email (`store.openMessageById`), all with `.focusEffectDisabled()` and `reduceMotion`-aware transitions.
  - Add `.attachments` to `SidebarView.toolFolders` and `CommandPaletteView`.

## Testing Decisions

- **Public seams tested (strict TDD, Red→Green)**:
  1. **Rust `plume-core::attachments` & `plume-store` seam**: Classifier tests across extensions/MIME/receipt hints; SQLite `upsert_message` indexing, `backfill_message_attachments_if_needed`, `list_attachments` filtering (category, account, escaped LIKE search, inline exclusion, trash/draft exclusion, pagination), cascade delete cleanup, and `smart_folder_counts().attachments`.
  2. **Rust `plume-protocol` & `plume-daemon` seam**: `AttachmentsListParams` contract test, `"attachments.list"` RPC round-trip in `--demo` mode (filtering by `pdf_invoice`, `images`, `archives`, `documents`, `account_id`, and `query`), and `"attachments.download"` returning valid PDF/PNG/ZIP headers (`%PDF-`, PNG magic bytes, `PK\x03\x04`).
  3. **Swift `PlumeModels` & `PlumeClient` seam**: Codable decoding of `IndexedAttachmentItem`, `AttachmentCategory`, legacy `SmartFolderCounts` (omitting `attachments`), `--view attachments` launch flag, real non-starving `AF_UNIX` socket contract test for `PlumeClient.listAttachments`, and EN/ZH localization parity + zero orphaned keys.
  4. **Visual QA seam**: Zero-Hijack `--snapshot-out` + `decision-gate` (`ui-qa`) scoring on `--demo --lang zh-Hans --view attachments` (dark & light modes).

## Out of Scope

- Full-text OCR inside scanned PDFs or image attachments (filename, MIME, sender, and email subject/body search cover local retrieval cleanly without heavy OCR engines).
- Bulk cloud zip export or external cloud-drive upload.
