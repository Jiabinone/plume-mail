# Reader & Attachments AI Studios Cleanup Hardening Spec

## Goal
Resolve 10 queued AI & translation UX/accuracy hardening items across `PlumeReaderKit`, `PlumeReaderUI`, `PlumeAttachmentsKit`, and `PlumeAttachmentsUI` while keeping every production `.swift` file strictly ≤ 800 lines and maintaining EN/ZH localization parity plus `--demo` isolation.

## Scope & Functional Requirements

### 1. Thread Copilot Live Token Streaming (`[0]`)
- Add `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+Streaming.swift` so live AI turns use `store.client.aiDraftReplyStream(messageId:instruction:outputLanguage:)` to stream token-by-token text into an active streaming preview bubble inside `ThreadCopilotSheetView`.
- Provide an inline Stop/Cancel control during streaming, auto-scroll smoothly as tokens arrive, parse `[#N]` citations on completion, and fall back gracefully to `store.client.aiDraftReply(...)` if streaming fails before producing tokens.

### 2. Email Revision Fact Guard Word-Boundary Tightening (`[4]`)
- In `EmailRevisionAiEngine.verifyFactualPreservation`, enforce digit/alphanumeric boundary guards (`(?<![0-9])` / `(?![0-9])` and ASCII word boundaries for single-digit / short tokens) so a single digit like `5` does not falsely match inside `150` or `2025`, while preserving comma/space-normalized matching for amounts, dates, percentages, and units.

### 3. Safe Bilingual Forward 7-Language Offline Demo Templates (`[5]`)
- Create `apple/Sources/PlumeReaderKit/MessageRedactionAiEngine+DemoTemplates.swift` and delegate `buildLocalizedDemoForward(...)` to it.
- Implement native localized offline demo templates for all 7 `TranslationTargetLanguage` options (`en`, `zhHans`, `ja`, `ko`, `fr`, `de`, `es`) across all 4 `SafeForwardAudience` variants while preserving zero-leakage auto-scrubbing.

### 4. Nested `.eml` Progressive Multi-Chunk Translation (`[9]`)
- In `NestedEmlAiEngine.swift`, add chunking helpers (`splitParagraphsInChunks(from:maxParagraphsPerChunk:maxCharsPerChunk:)`, default 20 paragraphs / 8,000 chars per chunk) without truncating long `.eml` threads (>24 paragraphs or >10,000 chars).
- In `NestedEmlViewerSheetView+AiDecoder.swift`, sequentially translate chunks via `store.client.aiTranslateText(...)`, progressively appending translated pairs to `aiTranslation` so the user sees immediate chunk-1 output while remaining chunks finish, with cancellation safety and full-result SQLite caching once complete.

### 5. Code/Log Inspector JSON Pretty-Print Line Alignment (`[11]`)
- In `CodeInspectorSheetView+AiDebugger.swift` and `CodeInspectorSheetView.swift`, record `diagnosedPrettyPrinted: Bool` and the displayed line snapshot used during diagnosis.
- When `prettyPrintJson` is toggled on a valid JSON block after AI findings exist, remap `lineNumber` jumps cleanly across raw vs pretty-printed views (matching the source line's key/value token in the active displayed lines before scrolling) so clicking any finding always highlights the right line.

### 6. ZIP Archive Manifest Empty-Mailbox Live AI Fallback (`[14]`)
- In `ZipArchiveInspectorSheetView+AiManifest.swift`, inside `runAiManifestBrief`, when live AI is enabled and both `item.messageId` and `store.messages` are empty (`anchorId.isEmpty`), call `store.client.aiTranslateText(subject: context.subject.isEmpty ? report.archiveName : context.subject, body: prompt, targetLanguage: lang.aiLanguageCode)` and parse via `ZipArchiveAiEngine.parseManifestBrief(...)` before falling back to local `heuristicBrief`.

### 7. Email Table Stable Row IDs & Persistent AI Q&A (`[15]`, `[16]`)
- In `EmailTableExtractor.swift`, add `EmailTableIndexedRow` (`id: Int`, `sourceIndex: Int`, `cells: [String]`) and `indexedRows` / `filteredAndSortedIndexedRows(searchQuery:sortOrder:)` on `ExtractedEmailTable`. Update `EmailTableExtractorSheetView.swift` and `EmailTableExtractorSheetView+AiAnalyst.swift` to use `indexedRow.sourceIndex` directly instead of `table.rows.firstIndex(of:)`, guaranteeing exact mapping even for duplicate identical rows.
- Add `apple/Sources/PlumeReaderKit/EmailTableAiEngine+QaPersistence.swift` with table-scoped SQLite KV cache key & JSON codec (`qaCacheKey(for:targetLanguage:)`, `encodeQaTurns`, `decodeQaTurns`). Persist and restore `aiQaTurns` via `store.client.getTranslationCache` / `setTranslationCache` on table load/switch (skipping writes in demo mode, clearing cache on Clear Q&A).

### 8. Related Threads Fact Guard Currency-Unit Shift Clarity (`[22]`)
- Add `public let currencyUnitWarnings: [String]` (default `[]` for backwards compatibility) to `RelatedThreadFactGuardResult` in `RelatedThreadsAiModels.swift`.
- Add `apple/Sources/PlumeReaderKit/RelatedThreadsAiEngine+FactGuard.swift` to detect currency-unit shifts (e.g., source `$`/`USD` vs generated `¥`/`RMB`/`CNY`/`EUR`/`GBP`) separately from missing numeric facts, and display a clear bilingual FX-review pill in `RelatedThreadsAiDrawerView.swift` (with symmetric EN/ZH keys in `RelatedThreadsAiL10n.swift`).

### 9. Reader Image Lightbox Synchronized OCR Bounding-Box Overlay (`[27]`)
- Add `ReaderImageOcrRect` (`x`, `y`, `width`, `height` in normalized `[0, 1]` top-left coordinates) and optional `boundingBox: ReaderImageOcrRect? = nil` on `ReaderImageOcrBlock` in `ReaderImageAiModels.swift`.
- Populate `boundingBox` from `VNRecognizedTextObservation.boundingBox` (converting Vision bottom-left origin to top-left `y = 1 - box.origin.y - box.height`) and realistic normalized rects for demo transcripts in `ReaderImageAiEngine.swift`.
- Track `hoveredOcrBlockId` and `selectedOcrBlockId` in `ReaderImageLightboxSheetView.swift` / `+AiDecoder.swift` and `ReaderImageAiDecoderDrawerView.swift`, rendering an animated highlight box over the Lightbox image stage (respecting aspect-fit image frame geometry and `accessibilityReduceMotion`) whenever the user hovers or selects an OCR block in the drawer.

## Constraints
- No third-party Swift dependencies; pure SwiftUI + Foundation + Vision.
- Every `.swift` file must remain strictly ≤ 800 lines.
- Preserve EN/ZH localization key symmetry and never write demo fixtures into SQLite cache.
