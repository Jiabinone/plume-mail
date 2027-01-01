# Local Attachment Full-Text Content Index & Search

## Problem Statement

One of the highest-friction moments in email is searching for a specific invoice number, contract clause, tracking identifier, or technical phrase buried *inside* a PDF or text attachment when the sender and subject line are forgotten. Today Plume Mail's `AttachmentsHubView` only filters by `filename`, `content_type`, `sender_name`, `sender_addr`, and `subject` — it cannot extract or search text inside attachments.

## Goals

1. **Zero-dependency native content extraction**: Extract clean text locally from PDFs (`PDFKit`), plain text (`.txt`, `.log`, `.md`, `.markdown`, `.csv`, `.tsv`, `.json`, `.yaml`, `.yml`, `.xml`, `.html`, `.htm`, `.rtf` best-effort) using built-in macOS 15 frameworks with strict safety caps (max 15 MiB input, max 150 PDF pages, max 200 KiB normalized extracted UTF-8 text).
2. **Safety-aware progressive indexing**: Automatically index any supported attachment downloaded/previewed, plus provide a one-click **"Index Contents"** button in `AttachmentsHubView` with live progress (`N / M`) that skips unsafe/executable/credential files flagged by `AttachmentSafetyAnalyzer` and runs with bounded concurrency (`2`).
3. **Instant content search & highlighted snippets**: Add a compact **"Content"** toggle chip next to the search capsule in `AttachmentsHubView`. When active and a query is entered, match both metadata and extracted attachment text (CJK & English case-insensitive token/substring search), display an inline `AttachmentContentSnippetView` highlighting the matched phrase in the list row, and show the full extracted excerpt preview + copy button in `AttachmentsHubView+Detail`.
4. **Demo isolation & instant QA**: In `--demo` mode, seed realistic bilingual indexed excerpts for demo attachments (e.g., invoice number `INV-2026-4419`, NDA clause `termination for convenience`, Chinese reimbursement wording `差旅报销`) in an isolated demo index file so users/reviewers can verify content search immediately without hitting any remote IMAP server.

## Non-Goals

- No external Rust PDF crates or changes to `crates/plume-daemon/src/rpc/mod.rs` (currently locked by an in-flight ticket).
- No OCR on scanned image-only PDFs in this ticket (clearly show an `indexedEmpty` / "No selectable text" status badge when a PDF contains zero extractable text).
- No changes to `AppStore.swift` or `AppStore+HubsAndSearch.swift`.

## Design

### 1. Models (`apple/Sources/PlumeModels/AttachmentContentIndexModels.swift`)
- `AttachmentIndexStatus`: `indexed`, `noText`, `skippedUnsafe`, `skippedUnsupported`, `skippedTooLarge`, `failed`.
- `AttachmentContentRecord`: `id: String` (matches `IndexedAttachmentItem.id`), `filename: String`, `contentType: String`, `extractedText: String`, `characterCount: Int`, `pageCount: Int?`, `status: AttachmentIndexStatus`, `indexedAtTs: Int64`.
- `AttachmentContentMatch`: `recordId: String`, `snippet: String`, `matchRangeInSnippet: Range<Int>` (UTF-16/String safe offsets encoded as `location: Int, length: Int` for Sendable/Equatable simplicity), `matchCount: Int`.
- `AttachmentIndexStats`: `indexedCount: Int`, `noTextCount: Int`, `totalCharacters: Int`.
- `AttachmentContentLimits`: `maxInputBytes = 15 * 1024 * 1024`, `maxExtractedChars = 120_000`, `maxPdfPages = 150`.

### 2. Extractor (`apple/Sources/PlumeModels/AttachmentContentExtractor.swift`)
Pure Apple `Foundation` + `PDFKit`:
- `isSupported(filename: String, contentType: String) -> Bool` covering PDF + plain text/Markdown/CSV/TSV/JSON/YAML/XML/HTML.
- `extract(data: Data, filename: String, contentType: String) -> (status: AttachmentIndexStatus, text: String, pageCount: Int?)`:
  - Rejects payloads exceeding `maxInputBytes` with `.skippedTooLarge`.
  - PDF branch: `PDFDocument(data:)` iterating `0 ..< min(document.pageCount, maxPdfPages)`, joining non-empty `page.string` with `\n\n`, normalizing excess blank lines, returning `.noText` if trimmed output is empty.
  - HTML branch: strips `<script>`/`<style>` blocks and tags cleanly, decodes common entities (`&amp;`, `&lt;`, `&gt;`, `&quot;`, `&#39;`, `&nbsp;`).
  - UTF-8 text/code/CSV/JSON branch: decodes UTF-8 (with `.isoLatin1` safe fallback only if zero NUL bytes), normalizes line endings and trims to `maxExtractedChars`.
  - Zero force-unwraps, completely safe against corrupt/binary bytes.

### 3. Store & Search (`apple/Sources/PlumeModels/AttachmentContentIndexStore.swift`)
Thread-safe (`NSLock`) `@unchecked Sendable` JSON store:
- `defaultStorageURL(isDemoMode:)`: `Application Support/PlumeMail/attachment-content-index.json` (isolated `attachment-content-index-demo.json` when `--demo`).
- Atomic persistence with debounce/explicit `flush()`.
- `record(for id: String)`, `upsert(_:)`, `remove(id:)`, `stats() -> AttachmentIndexStats`.
- `search(query: String, among ids: Set<String>?) -> [String: AttachmentContentMatch]`:
  - Supports multi-token AND matching and exact phrase CJK/English case-insensitive search.
  - Builds a centered ~140-character excerpt snippet around the earliest match with exact highlight span bounds so `AttachmentContentSnippetView` renders crisp yellow/accent highlighting safely without out-of-bounds crashes.
- `seedDemoExcerptsIfEmpty(for items: [IndexedAttachmentItem], isDemoMode: Bool)`: attaches realistic invoice/contract/report excerpts (containing both EN & ZH search terms) only when `--demo` is active and the store is empty.

### 4. Localization (`apple/Sources/PlumeModels/AttachmentContentIndexL10n.swift`)
100% EN / ZH-Hans parity for toggle chip, indexing button, progress status, badges (`Indexed`, `Content match`, `No selectable text`, `Too large`, `Unsafe skipped`), preview header, copy action, and empty states.

### 5. AppStore Extension (`apple/Sources/PlumeApp/State/AppStore+AttachmentContentIndex.swift`)
- `@MainActor` extension methods on `AppStore` (no edits to `AppStore.swift` or `AppStore+HubsAndSearch.swift`):
  - Uses a lightweight `@MainActor` state holder (`AttachmentContentIndexRuntime`) keyed by app session to store loaded index revision, active indexing progress (`isIndexing`, `indexedDone`, `indexedTotal`), and toggle `includeAttachmentContentSearch`.
  - `indexAttachmentContent(for item: IndexedAttachmentItem) async`: guards safety via `AttachmentSafetyAnalyzer.assess`, downloads bytes via `client.downloadAttachment`, extracts off-main via `Task.detached`, persists to store, bumps revision.
  - `indexVisibleAttachmentsBatch() async`: indexes unindexed supported items in `store.indexedAttachments` with bounded concurrency (`2`), cancellable, updating live progress.
  - `matchedContentSnippet(for itemId: String, query: String) -> AttachmentContentMatch?` and `combinedVisibleAttachments(query: String) -> [IndexedAttachmentItem]` (when `includeContentSearch` is ON, merges daemon metadata matches with local full-text matches across all known indexed attachments so searching an invoice number inside a PDF surfaces the attachment even if its filename doesn't contain the number!).

### 6. Views
- `AttachmentContentSnippetView.swift` (new): renders a compact Atelier highlighted excerpt pill/card with `AttributedString` keyword highlight (accent tinted background + bold text), safe fallback when range is empty, and optional "Full-text match" badge.
- `AttachmentsHubView.swift` (minimal edit, ~65 lines, 549 → ~615 lines):
  - Add compact toggle chip (`doc.text.magnifyingglass` / "Content") and "Index Contents" action button (with inline mini progress indicator while batch indexing).
  - Display `AttachmentContentSnippetView` inside `AttachmentRowView` whenever the active search query hits inside extracted attachment text.
  - When `includeContentSearch` is enabled and daemon query returns empty metadata hits, still keep content-matched items visible using the runtime's local index merge (fetching base unfiltered attachment list via existing `client.listAttachments` when needed, zero backend edits).
- `AttachmentsHubView+Detail.swift` (minimal edit, ~55 lines, 642 → ~697 lines):
  - Add an Atelier "Extracted Content" card below the metadata card showing index status badge (page count / char count / `No selectable text`), scrollable selectable preview (first 4,000 chars or highlighted around search hit), "Index Now / Re-index" button, and "Copy Text" button.

### 7. Testing (`apple/Tests/PlumeModelsTests/AttachmentContentIndexTests.swift`)
- Generate a real multi-page PDF in memory with CoreGraphics (`CGContext` PDF consumer) containing known English + text strings and verify `PDFKit` extracts text and page count accurately.
- Verify HTML `<script>`/`<style>` stripping & entity decoding, Markdown/CSV/JSON UTF-8 extraction, oversized (>15 MiB) rejection, and corrupt binary handling returning `.failed` / `.noText` safely.
- Verify `AttachmentContentIndexStore` persistence round-trip, CJK + English case-insensitive multi-token search, snippet centering & safe highlight bounds, and `--demo` isolation.
- Verify 100% EN / ZH-Hans parity in `AttachmentContentIndexL10n`.
