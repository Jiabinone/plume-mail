# On-Device Apple Vision OCR for Scanned PDFs & Image Attachments

## Problem Statement

Plume Mail's `attachment-content-search-index-01` extracts selectable text from native PDFs and text-like files, but explicitly leaves scanned image-only PDFs (common for Chinese electronic invoices / 扫描件发票, signed contracts, bank statements) and image attachments (PNG/JPEG/HEIC/TIFF/WebP screenshots, photographed receipts, boarding passes) unsearchable with a `"No selectable text"` badge. This follow-up closes that gap completely on-device using macOS 15's built-in `Vision` framework — zero cloud calls, zero third-party dependencies, and full Chinese + English (`zh-Hans`, `zh-Hant`, `en-US`) accuracy on Apple Silicon Neural Engine.

## Goals

1. **Pure Apple `Vision` OCR engine (`AttachmentVisionOCR.swift`)**:
   - Recognize text from image data (`png`, `jpg`, `jpeg`, `heic`, `heif`, `tif`, `tiff`, `webp`, `bmp`) and rendered scanned-PDF pages using `VNRecognizeTextRequest` (`.accurate` level, `usesLanguageCorrection = true`, `recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]`).
   - Strict safety & performance budgets: max `12` OCR pages per scanned PDF, max `2048px` longest edge rasterization per page, max `15 MiB` input payload (reusing `AttachmentContentLimits.maxInputBytes`), confidence filter (`>= 0.25`), clean line reading-order sort (top-to-bottom, left-to-right), and cancellation check between pages.
2. **Seamless fallback inside `AttachmentContentExtractor`**:
   - For PDFs: first attempt fast native `PDFKit` `page.string` extraction. Only if trimmed native PDF text is empty (or fewer than `12` non-whitespace chars across a non-empty PDF, indicating a scanned/image-only PDF), invoke `AttachmentVisionOCR.extractFromPDF(data:maxPages:maxExtractedChars:)`.
   - For supported image attachments: invoke `AttachmentVisionOCR.extractFromImage(data:maxExtractedChars:)`.
   - Record provenance via optional `extractionMethod: AttachmentExtractionMethod?` (`nativeText` | `visionOCR`) and optional `ocrPageCount: Int?` on `AttachmentContentRecord` (backward-compatible `Codable` so existing JSON index files continue decoding seamlessly).
3. **Clear UI provenance & toggle**:
   - In `AttachmentContentSnippetView.swift`, display a crisp subtle `OCR` badge (`viewfinder` icon) on both inline match snippets and the `AttachmentExtractedContentCardView` detail header whenever `record.extractionMethod == .visionOCR`, plus a clear caption indicating scanned-page count (e.g. `OCR · 2 pages` / `OCR · 2 页`).
   - Support an on-device **OCR toggle** (`enableVisionOCR`, persisted in `UserDefaults` under `plume.attachment_index.vision_ocr_enabled`, isolated in-memory in `--demo`, defaulting to `true`) inside `AppStore+AttachmentContentIndex.swift` so users can opt out on low-battery laptops without touching Rust or `AttachmentsHubView.swift`.
4. **Demo isolation & parity**:
   - Maintain 100% EN / ZH-Hans key and format-placeholder parity in `AttachmentContentIndexL10n.swift`.
   - Keep `--demo` index seeding isolated in `attachment-content-index-demo.json`; attach `extractionMethod: .visionOCR` metadata to at least one demo record (or an OCR-capable helper) when demo indexing runs so the badge is visually verifiable in Light/Dark and EN/ZH-Hans without remote IMAP.

## Non-Goals

- No edits to `AttachmentsHubView.swift`, `AttachmentsHubView+Detail.swift`, `AttachmentContentIndexStore.swift`, or any Rust crate.
- No cloud OCR endpoints or third-party Swift packages.
- No handwriting-specialized model training or layout table reconstruction (handled by `reader-table-extractor-csv-01`).

## Design

### 1. Models (`AttachmentContentIndexModels.swift`, backward-compatible)
- Add `public enum AttachmentExtractionMethod: String, Codable, Sendable, Equatable, Hashable { case nativeText = "native_text"; case visionOCR = "vision_ocr" }`.
- Add optional `public var extractionMethod: AttachmentExtractionMethod?` and `public var ocrPageCount: Int?` to `AttachmentContentRecord` (defaulting to `nil` in `init` for source compatibility with existing callers/tests).
- Add OCR budget constants to `AttachmentContentLimits`: `maxOcrPdfPages = 12`, `maxOcrImageDimension = 2048`, `minOcrConfidence: Float = 0.25`.

### 2. OCR Engine (`AttachmentVisionOCR.swift`)
- Pure `Foundation` + `Vision` + `CoreGraphics` + `ImageIO` + `PDFKit` (all built-in macOS 15 frameworks).
- `isImageSupported(filename: String, contentType: String) -> Bool`.
- `extractFromImage(data: Data, maxExtractedChars: Int, minConfidence: Float) -> Result`: decodes via `CGImageSource`, optionally downscales longest edge to `<= 2048px`, runs `VNRecognizeTextRequest` synchronously on background thread, sorts observations by descending `midY` (row bucketed) then ascending `minX`, joins lines cleanly.
- `extractFromPDF(data: Data, maxPages: Int, maxExtractedChars: Int, minConfidence: Float) -> Result`: opens `PDFDocument(data:)`, renders up to `min(pageCount, maxPages)` pages to white-backed RGBA `CGContext` at `<= 2048px` max edge, runs `VNRecognizeTextRequest` per page with `Task.isCancelled` guard, aggregates text with `\n\n`, returns `ocrPageCount` and `.indexed` (or `.noText` if truly blank).
- Zero force unwraps; malformed/corrupt bytes cleanly return `.failed`.

### 3. Extractor Integration (`AttachmentContentExtractor.swift`)
- Update `isSupported(filename:contentType:)` to accept supported raster image formats (delegating to `AttachmentVisionOCR.isImageSupported`).
- Add `enableVisionOCR: Bool = true` parameter (defaulting to `true` so existing callers remain source-compatible) to `extract(...)` and add `extractionMethod: AttachmentExtractionMethod? = nil` and `ocrPageCount: Int? = nil` to `ExtractionResult`.
- PDF branch: try native `PDFKit` text first; if trimmed text has `< 12` non-whitespace scalars and `enableVisionOCR == true`, fall back to `AttachmentVisionOCR.extractFromPDF`.
- Image branch: when `enableVisionOCR == true`, call `AttachmentVisionOCR.extractFromImage`; otherwise return `.skippedUnsupported`.

### 4. AppStore & UI (`AppStore+AttachmentContentIndex.swift`, `AttachmentContentSnippetView.swift`)
- Add `isVisionOCREnabled` (backed by `UserDefaults` key `plume.attachment_index.vision_ocr_enabled`, in-memory isolated during `--demo`) on `AttachmentContentIndexRuntime` and pass it into `AttachmentContentExtractor.extract`.
- Persist `extractionMethod` and `ocrPageCount` on `AttachmentContentRecord`.
- In `AttachmentContentSnippetView.swift`: render a subtle compact `OCR` pill (`viewfinder` icon) when `record?.extractionMethod == .visionOCR`, show OCR page count when present, and show a compact inline `OCR` toggle inside `AttachmentExtractedContentCardView` header/footer for supported image or scanned-PDF items.

### 5. Testing (`AttachmentVisionOCRTests.swift`)
- Render a high-contrast synthetic English text image (`CGContext` + `CoreText`) and verify `AttachmentVisionOCR.extractFromImage` returns `.indexed` with expected text (guarding gracefully if headless sandbox reports Vision unavailable, while still asserting non-crash behavior).
- Render a scanned image-only PDF (embed rasterized `CGImage` into a `CGContext` PDF with zero text layer) and verify `AttachmentContentExtractor.extract` automatically falls back to Vision OCR and sets `extractionMethod == .visionOCR` and `ocrPageCount == 1`.
- Verify `enableVisionOCR: false` skips image OCR cleanly and leaves native text PDFs as `.nativeText`.
- Verify backward-compatible JSON decoding of legacy `AttachmentContentRecord` without `extractionMethod`/`ocrPageCount`.
- Verify corrupt image bytes return `.failed` safely and oversized data returns `.skippedTooLarge`.
- Verify 100% EN / ZH-Hans parity for all new `AttachmentContentIndexL10n` keys.
