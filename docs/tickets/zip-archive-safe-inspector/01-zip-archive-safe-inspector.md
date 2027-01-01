# Ticket: zip-archive-safe-inspector-01

## Goal
Implement a zero-dependency pure-Swift ZIP archive contents & safety inspector integrated into `AttachmentsHubView+Detail.swift`, mirroring the existing `PdfPrivacyInspectorSheetView` pattern.

## Owned Files
- `apple/Sources/PlumeModels/ZipArchiveInspectorModels.swift` (new)
- `apple/Sources/PlumeModels/ZipArchiveInspectorEngine.swift` (new)
- `apple/Sources/PlumeModels/ZipArchiveInspectorL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ZipArchiveInspectorSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (minimal ~24-line wiring)
- `apple/Tests/PlumeModelsTests/ZipArchiveInspectorTests.swift` (new)

## Implementation Requirements
1. **Models (`ZipArchiveInspectorModels.swift`)**:
   - `ZipRiskSeverity`: `safe`, `caution`, `high` (`Comparable` ordering).
   - `ZipRiskKind`: `zipSlipPath`, `absolutePath`, `nullByteOrControl`, `zipBombRatio`, `oversizedUncompressed`, `encryptedEntry`, `dangerousExecutable`, `doubleExtensionLure`, `nestedArchive`, `tooManyEntries`.
   - `ZipCompressionMethod`: `stored`, `deflate`, `other(UInt16)`.
   - `ZipEntryInfo`: `id` (index), `entryPath`, `displayName`, `isDirectory`, `compressionMethod`, `compressedSize`, `uncompressedSize`, `crc32`, `isEncrypted`, `localHeaderOffset`, `compressionRatio`, `findings: [ZipRiskKind]`, `highestSeverity`.
   - `ZipArchiveInspectionReport`: `filename`, `archiveSizeBytes`, `entryCount`, `directoryCount`, `totalCompressedBytes`, `totalUncompressedBytes`, `overallRatio`, `overallSeverity`, `isZip64`, `isTruncated`, `isDemoSample`, `entries`, `summaryFindings`.
   - `ZipExtractionError`: typed errors for encrypted entry, unsafe path, unsupported method, size limit exceeded, malformed header, decompression failed.
2. **Engine (`ZipArchiveInspectorEngine.swift`)**:
   - Pure bounds-checked Central Directory parser supporting EOCD search with trailing comment, UTF-8/fallback decoding, DOS timestamp conversion, ZIP64 detection, and hard cap (5,000 entries).
   - Security analyzer evaluating every entry for all `ZipRiskKind` rules without decompressing untrusted payloads.
   - `extractSingleEntry(from:entry:maxBytes:)` supporting `Stored` (method 0) and raw `Deflate` (method 8 via Apple `Compression` framework `COMPRESSION_ZLIB`). Rejects encrypted entries, traversal paths, directories, and outputs exceeding `maxBytes` (default 50 MB). Returns sanitized leaf filename + `Data`.
   - `exportMarkdownReport(report:localeCode:)` generating clean copyable Markdown report.
   - `makeDemoArchive()` helper returning a deterministic valid in-memory multi-entry ZIP (safe docs + nested zip + simulated high-risk entry optional for tests/demo) and `buildStoredZip(entries:)` test/demo utility.
   - `isZipAttachment(filename:contentType:)` checking `.zip` suffix or `application/zip` / `application/x-zip-compressed`.
3. **L10n (`ZipArchiveInspectorL10n.swift`)**:
   - Complete EN and ZH-Hans tables covering header, verdict badges, KPI pills, filter chips, risk labels, extract errors, buttons, feedback, and Markdown report labels.
4. **UI (`ZipArchiveInspectorSheetView.swift`)**:
   - 760×540 Atelier sheet styled with `PlumePalette`, `PlumeMetrics`, `PlumeTypography`, and `PlumeGlassCard` matching `PdfPrivacyInspectorSheetView`.
   - Loads bytes via `store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)`.
   - Search field + filter chips (`All`, `Risky`, `Executables`, `Nested`, `Folders`), entry list with method/size/ratio/risk badges, safe single-file **Extract Selected…** (`NSSavePanel` with sanitized filename), and **Copy Safety Report (Markdown)**.
   - Demo banner shown only if `report.isDemoSample == true`; real `Q4-Release-Assets.zip` in `--demo` parses cleanly directly from daemon bytes!
5. **Wiring (`AttachmentsHubView+Detail.swift`)**:
   - Add `@State private var zipInspectorTarget: IndexedAttachmentItem?`.
   - Add `.sheet(item: $zipInspectorTarget) { ZipArchiveInspectorSheetView(item: $0, store: store) }`.
   - Show **Inspect Archive** pill button next to the PDF privacy button when `ZipArchiveInspectorEngine.isZipAttachment(filename:contentType:)`.

## Acceptance Criteria & Tests
- `ZipArchiveInspectorTests.swift`:
  - Parse valid multi-entry `Stored` ZIP and verify sizes, directory flag, entry count, safe verdict.
  - Detect `zipSlipPath` (`../evil.sh`), `absolutePath` (`/etc/passwd`), backslash traversal (`..\\win.cmd`), `dangerousExecutable`, `doubleExtensionLure` (`invoice.pdf.exe`), `nestedArchive` (`sub.zip`), `encryptedEntry` (bit 0 set), and `zipBombRatio` (synthetic central directory header claiming 200 MB uncompressed / 100 KB compressed).
  - Gracefully return `nil` on truncated/non-ZIP bytes.
  - Verify `extractSingleEntry` extracts clean `Stored` file, rejects encrypted/traversal/directory entries, and enforces `maxBytes`.
  - Verify `ZipArchiveInspectorL10n` 100% EN/ZH-Hans key and format-placeholder parity.
  - Verify `exportMarkdownReport` contains filename, verdict, and entry names.
- All production files ≤ 800 lines, test file ≤ 1,000 lines (`bash scripts/check-file-lines.sh`).
- Build passes (`swift build --package-path apple --build-tests --disable-index-store`) and targeted `ZipArchiveInspectorTests` pass.
