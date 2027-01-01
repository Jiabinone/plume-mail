# Ticket: attachment-content-search-index-01

- **Spec**: `docs/specs/attachment-content-search-index.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox` → click Attachments in sidebar)
- **Dependencies**: None (100% orthogonal to in-flight tickets and sibling lookahead tickets)

## Owned Paths
- `apple/Sources/PlumeModels/AttachmentContentIndexModels.swift` (new)
- `apple/Sources/PlumeModels/AttachmentContentExtractor.swift` (new)
- `apple/Sources/PlumeModels/AttachmentContentIndexStore.swift` (new)
- `apple/Sources/PlumeModels/AttachmentContentIndexL10n.swift` (new)
- `apple/Sources/PlumeApp/State/AppStore+AttachmentContentIndex.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentContentSnippetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift` (edit — keep ≤ 660 lines)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (edit — keep ≤ 740 lines)
- `apple/Tests/PlumeModelsTests/AttachmentContentIndexTests.swift` (new)

## Acceptance Criteria
1. Pure Apple `PDFKit` + `Foundation` implementation — zero third-party Swift packages and zero edits to Rust files or `rpc/mod.rs`.
2. `AttachmentContentExtractor` enforces 15 MiB input cap, 150 PDF page cap, and 120,000-character output cap, strips HTML `<script>`/`<style>` cleanly, and returns typed status enums (never crashes/force-unwraps).
3. Batch indexing in `AppStore+AttachmentContentIndex.swift` skips unsafe/executable/credential files via `AttachmentSafetyAnalyzer`, bounds concurrency to 2, supports cancellation, and updates live progress UI.
4. `AttachmentsHubView` exposes a compact "Content" search toggle and "Index Contents" action button, displaying attachments matched inside extracted text with highlighted `AttachmentContentSnippetView` excerpts (both English and CJK).
5. `AttachmentsHubView+Detail` shows an "Extracted Content" card with status badge, page/char counts, highlighted excerpt preview, "Index / Re-index", and "Copy Text".
6. `--demo` mode uses an isolated index file seeded with realistic bilingual invoice/contract/reimbursement excerpts so searching `INV-2026` or `报销` works immediately offline.
7. 100% EN / ZH-Hans parity in `AttachmentContentIndexL10n`; all modified files stay strictly ≤ 800 lines; `AttachmentContentIndexTests` and `swift build --package-path apple` pass.

## Verification Steps
1. Run `swift test --package-path apple --disable-xctest --filter AttachmentContentIndexTests`.
2. Run `swift build --package-path apple`.
3. Run `bash scripts/check-file-lines.sh`.
4. (Post-merge UI QA) Launch `--demo` in Light/Dark & EN/ZH-Hans, navigate to Attachments Hub in sidebar, toggle Content search and search `INV-2026` / `报销`, capture with Zero-Hijack Peekaboo and score via `decision-gate`.
