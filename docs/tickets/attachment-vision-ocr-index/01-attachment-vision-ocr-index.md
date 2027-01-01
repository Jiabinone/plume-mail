# Ticket: On-Device Apple Vision OCR for Scanned PDFs & Image Attachments

- **ID**: `attachment-vision-ocr-index-01`
- **Spec**: `docs/specs/attachment-vision-ocr-index.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)
- **Blocking Edges**: None (strictly orthogonal to all in-flight and queued tickets)

## Owned Paths
- `apple/Sources/PlumeModels/AttachmentVisionOCR.swift`
- `apple/Sources/PlumeModels/AttachmentContentExtractor.swift`
- `apple/Sources/PlumeModels/AttachmentContentIndexModels.swift`
- `apple/Sources/PlumeModels/AttachmentContentIndexL10n.swift`
- `apple/Sources/PlumeApp/State/AppStore+AttachmentContentIndex.swift`
- `apple/Sources/PlumeApp/Views/AttachmentContentSnippetView.swift`
- `apple/Tests/PlumeModelsTests/AttachmentVisionOCRTests.swift`

## Acceptance Criteria
1. `AttachmentVisionOCR.swift` performs 100% local `VNRecognizeTextRequest` OCR (`zh-Hans`, `zh-Hant`, `en-US`, `.accurate`, `usesLanguageCorrection = true`) on raster images and rendered PDF pages with strict caps (`<= 12` PDF pages, `<= 2048px` max edge, `<= 15 MiB` input, cancellation check, zero force-unwraps).
2. `AttachmentContentExtractor.extract` remains source-compatible with existing callers (`enableVisionOCR: Bool = true` default), automatically falls back to Vision OCR for image-only/near-empty PDFs, handles image attachments when enabled, and populates `extractionMethod` (`.nativeText` / `.visionOCR`) and `ocrPageCount`.
3. `AttachmentContentRecord` decodes legacy JSON lacking `extractionMethod` / `ocrPageCount` cleanly without data loss.
4. `AttachmentContentSnippetView.swift` and `AttachmentExtractedContentCardView` display the subtle `OCR` provenance badge + page count when `extractionMethod == .visionOCR`, and provide an EN/ZH-Hans `OCR` toggle persisted outside `--demo` (in-memory during `--demo`).
5. `AttachmentContentIndexL10n.swift` maintains 100% EN / ZH-Hans key and placeholder parity.
6. All targeted Swift tests (`AttachmentVisionOCRTests` + existing `AttachmentContentIndexTests`), `swift build --package-path apple`, and `bash scripts/check-file-lines.sh` pass with zero errors and every touched file stays `<= 800` lines (`<= 1,000` for tests).
