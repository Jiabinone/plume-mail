# Attachments Hub Multi-Sort, Size-Tier Filtering & Batch Save-All Export

## Problem Statement

Plume Mail's Attachments & Receipts Hub (`AttachmentsHubView`) lets users browse indexed attachments by category, account, and keyword, and preview or save one file at a time. However, heavy email users managing hundreds of invoices, PDFs, and large deliverables still face two daily bottlenecks:
1. They cannot sort attachments by **Largest First** or filter by **Size Tier** (`> 1 MB`, `> 5 MB`) to quickly locate oversized files or see the total size of matching attachments.
2. When preparing expense reports, tax filings, or project handoffs, they have to click and save each attachment individually instead of selecting multiple attachments (or all filtered results) and saving them into a folder in one click.

## Solution

Upgrade `AttachmentsHubView` with **Multi-Sort, Size-Tier Filtering, Aggregate Size Summary, and Batch Save-All Export**:
- Add deterministic sorting (`Newest`, `Oldest`, `Largest`, `Smallest`, `Name A–Z`) and size-tier filtering (`All Sizes`, `> 1 MB`, `> 5 MB`, `> 10 MB`) with `UserDefaults` preference persistence (isolated in `--demo` / test runs).
- Display a crisp aggregate summary strip showing matched file count and total size (e.g., `12 files · 18.4 MB`).
- Add a **Select** mode with multi-select checkboxes, Select All / Clear controls, and a **Save Selected…** batch exporter (`AttachmentsHubBatchExportBar`) that opens a native `NSOpenPanel` directory chooser, downloads any uncached attachments via `store.client.downloadAttachment`, writes sanitized collision-safe filenames (`invoice.pdf`, `invoice (2).pdf`) with cancellation & partial-error reporting, and offers a one-click **Reveal in Finder** action on completion.

## User Stories

1. As a user managing disk space and large email deliverables, I want to sort the Attachments Hub by **Largest** or **Smallest**, so that I can immediately spot oversized attachments.
2. As a user hunting for specific receipts or documents, I want to sort by **Newest**, **Oldest**, or **Name A–Z**, so that I can scan files in the order that fits my task.
3. As a user filtering out tiny email signature logos or small icons, I want a **Size Tier** filter (`All Sizes`, `> 1 MB`, `> 5 MB`, `> 10 MB`), so that only substantive files appear in my list.
4. As a user viewing filtered attachments, I want to see the total file count and combined byte size of the current view, so that I know the total footprint before exporting.
5. As a user preparing monthly expense reimbursements, I want to toggle **Select** mode, pick multiple PDF receipts (or click **Select All**), and click **Save to Folder…**, so that all selected attachments export into one folder in a single operation.
6. As a user batch-exporting multiple attachments that share the same filename (such as two emails both attaching `invoice.pdf`), I want Plume to automatically deduplicate filenames (`invoice.pdf`, `invoice (2).pdf`) without overwriting previous files, so that no receipt is ever silently lost.
7. As a security-conscious user, I want batch export to sanitize unsafe filename characters (`..`, `/`, `:`, NUL, control characters) and guarantee every written file stays strictly inside the chosen destination directory, so that malicious attachment filenames can never traverse paths.
8. As a user exporting large files, I want live progress (`Exporting 3 / 8…`), a **Cancel** button that stops cleanly mid-batch, and a clear summary toast with **Reveal in Finder** (plus any skipped/failed count if an item could not be downloaded), so that batch export feels native and reliable.
9. As a returning user, I want my preferred Attachments Hub sort order and size-tier filter remembered across launches (while keeping `--demo` isolated from real `UserDefaults`), so that my workflow stays consistent.
10. As a user inspecting `--demo` mode in Light/Dark and EN/ZH, I want the sort menu, size filter, total size badge, and batch-select controls to render cleanly with zero clipping or overlap.

## Implementation Decisions

- **Pure Deterministic Organizer (`PlumeModels/AttachmentsHubOrganizer.swift`)**:
  - Define `AttachmentSortOrder` (`newest`, `oldest`, `largest`, `smallest`, `nameAsc`) and `AttachmentSizeFilter` (`all`, `over1MB`, `over5MB`, `over10MB` using binary MiB or decimal MB consistently — standardize on `1_048_576`, `5_242_880`, `10_485_760` bytes with clear labels).
  - Implement pure `AttachmentsHubOrganizer.organize(_ items: [IndexedAttachmentItem], sort: AttachmentSortOrder, sizeFilter: AttachmentSizeFilter) -> [IndexedAttachmentItem]` with deterministic tie-breaking by `receivedAtTs DESC` then `id ASC`.
  - Implement `AttachmentsHubOrganizer.summary(for items: [IndexedAttachmentItem]) -> AttachmentCollectionSummary` (`count`, `totalBytes`).
  - Implement `AttachmentsHubOrganizer.sanitizeExportFilename(_ raw: String, fallbackStem: String) -> String` (strips path separators `/`, `\`, `:`, control chars, leading dots / `..`, truncates overly long UTF-8/grapheme stems while preserving extension) and `AttachmentsHubOrganizer.uniqueExportFilename(for sanitized: String, existingLowercased: inout Set<String>) -> String` (case-insensitive collision detection for APFS/macOS: `name.ext`, `name (2).ext`, `name (3).ext`).
  - Implement `AttachmentsHubPreferencesStore` backed by injectable `UserDefaults` (never touching `.standard` when `demoMode` is active).
- **Self-Contained Localization (`PlumeModels/AttachmentsHubOrganizerL10n.swift`)**:
  - Provide 100% EN/ZH key and format-placeholder parity for sort options, size filters, aggregate summary, select/cancel/select-all/clear, export progress, completion summary, partial error summary, and Reveal in Finder — self-contained without touching `Localizable.strings`.
- **Batch Export Action Bar (`PlumeApp/Views/AttachmentsHubBatchExportBar.swift`)**:
  - Compact Atelier bottom/top action bar shown when multi-select mode is active or an export result banner is displayed.
  - Shows selected count + selected total size, Select All / Clear, Save to Folder… button, live progress bar + Cancel button while exporting, and Reveal in Finder button upon completion.
  - Fully respects `accessibilityReduceMotion` and Light/Dark palettes.
- **Attachments Hub View Integration (`PlumeApp/Views/AttachmentsHubView.swift`)**:
  - Add compact Sort menu, Size-Tier filter menu, and Select-mode toggle in `hubHeader` alongside a clean aggregate count & total-size caption.
  - Apply `AttachmentsHubOrganizer.organize(...)` to `store.indexedAttachments` for display.
  - Support multi-select checkboxes on attachment rows when `isSelectionMode` is active; prune stale selection IDs automatically whenever the filtered list changes.
  - Execute batch export asynchronously in a cancellable `Task`: for each selected `IndexedAttachmentItem`, ensure local cached file via `store.client.downloadAttachment(messageId:partId:)` (checking `Task.isCancelled` before each item), write safely into the chosen directory using sanitized unique filenames, and surface completion/partial-failure feedback + `NSWorkspace.shared.activateFileViewerSelecting(...)`.

## Testing Decisions

- **Swift Unit Tests (`AttachmentsHubOrganizerTests.swift`)**:
  - Test all 5 sort orders including deterministic tie-breaking and CJK/case-insensitive filename sorting.
  - Test all 4 size-tier filters at exact byte boundaries (`1_048_575` vs `1_048_576`, `0` bytes).
  - Test `summary(for:)` empty and multi-item totals.
  - Test `sanitizeExportFilename` against path traversal (`../../etc/passwd`, `a/b:c\d.pdf`, `.hidden`, empty/whitespace, control characters, Unicode/CJK filenames) and `uniqueExportFilename` case-insensitive collision resolution (`Invoice.pdf` + `invoice.pdf` -> `invoice (2).pdf`).
  - Test `AttachmentsHubPreferencesStore` persistence with an isolated ephemeral `UserDefaults` suite and `--demo` isolation.
  - Test `AttachmentsHubOrganizerL10n` 100% EN/ZH key and placeholder parity.
- **Visual UI QA**:
  - Zero-Hijack Peekaboo capture of `--view attachments` in `--demo` mode across Light/Dark × EN/ZH verifying header layout, sort/size controls, aggregate size badge, and selection mode bar, scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Modifying Rust backend RPCs or SQLite schema (all attachment metadata and download RPCs already exist).
- Deleting attachments from remote IMAP/Gmail/Graph/JMAP servers.
- Modifying `AppStore.swift` or `Localizable.strings`.
