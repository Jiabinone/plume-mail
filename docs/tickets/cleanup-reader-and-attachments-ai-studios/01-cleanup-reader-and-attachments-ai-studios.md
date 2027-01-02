# Ticket: Reader & Attachments AI Studios Cleanup Hardening (`cleanup-reader-and-attachments-ai-studios-01`)

## Objective
Digest 10 queued cleanup items (`[0, 4, 5, 9, 11, 14, 15, 16, 22, 27]`) across `PlumeReaderKit`, `PlumeReaderUI`, `PlumeAttachmentsKit`, and `PlumeAttachmentsUI`.

## Owned Paths (Strictly Stay Within)
- `apple/Sources/PlumeReaderKit/EmailRevisionAiEngine.swift`
- `apple/Sources/PlumeReaderKit/MessageRedactionAiEngine.swift`
- `apple/Sources/PlumeReaderKit/MessageRedactionAiEngine+DemoTemplates.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailTableExtractor.swift`
- `apple/Sources/PlumeReaderKit/EmailTableAiEngine+QaPersistence.swift` (new)
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiModels.swift`
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiEngine.swift`
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiEngine+FactGuard.swift` (new)
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiL10n.swift`
- `apple/Sources/PlumeReaderKit/ReaderImageAiModels.swift`
- `apple/Sources/PlumeReaderKit/ReaderImageAiEngine.swift`
- `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+Streaming.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/CodeInspectorSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/CodeInspectorSheetView+AiDebugger.swift`
- `apple/Sources/PlumeReaderUI/Views/EmailTableExtractorSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/EmailTableExtractorSheetView+AiAnalyst.swift`
- `apple/Sources/PlumeReaderUI/Views/RelatedThreadsAiDrawerView.swift`
- `apple/Sources/PlumeReaderUI/Views/ReaderImageAiDecoderDrawerView.swift`
- `apple/Sources/PlumeReaderUI/Views/ReaderImageLightboxSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/ReaderImageLightboxSheetView+AiDecoder.swift`
- `apple/Sources/PlumeAttachmentsKit/NestedEmlAiEngine.swift`
- `apple/Sources/PlumeAttachmentsKit/NestedEmlAiL10n.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlViewerSheetView+AiDecoder.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/ZipArchiveInspectorSheetView+AiManifest.swift`

## Implementation Checklist
1. **`[0]` Thread Copilot Streaming (`ThreadCopilotSheetView.swift` + `ThreadCopilotSheetView+Streaming.swift`)**:
   - Inspect `store.client.aiDraftReplyStream` signature in `PlumeClient` before wiring.
   - Add streaming state (`streamingDraftText: String`, `isStreamingActive: Bool`) and stream deltas live into a streaming assistant card with a Stop button; finalize into `ThreadCopilotTurn` with `[#N]` citations on stream finish, and fall back to `store.client.aiDraftReply` if the stream fails with empty text.
2. **`[4]` Revision Fact Guard Word-Boundary Tightening (`EmailRevisionAiEngine.swift`)**:
   - Add regex boundary helper for `verifyFactualPreservation` so single-digit or short numeric tokens require `(?<![0-9])` / `(?![0-9])` (and ASCII letter boundaries when alphanumeric), preventing false matches like `5` inside `150`.
3. **`[5]` Safe Forward 7-Language Demo Templates (`MessageRedactionAiEngine.swift` + `MessageRedactionAiEngine+DemoTemplates.swift`)**:
   - Move `buildLocalizedDemoForward` into the new extension and provide idiomatic localized templates for `.ja`, `.ko`, `.fr`, `.de`, `.es` in addition to `.en` and `.zhHans` across all `SafeForwardAudience` cases.
4. **`[9]` Nested `.eml` Multi-Chunk Translation (`NestedEmlAiEngine.swift`, `NestedEmlAiL10n.swift`, `NestedEmlViewerSheetView+AiDecoder.swift`)**:
   - Add `splitParagraphChunks(from:maxParagraphsPerChunk:maxCharsPerChunk:)` so threads beyond 24 paragraphs / 10,000 chars translate across sequential chunks instead of stopping at the fast cap.
   - Update `runAiBilingualTranslation` to iterate chunks, updating `aiTranslation` progressively after each chunk and caching the merged result once complete. Keep `NestedEmlAiEngine.swift` ≤ 800 lines.
5. **`[11]` Code/Log Inspector JSON Pretty-Print Line Alignment (`CodeInspectorSheetView.swift`, `CodeInspectorSheetView+AiDebugger.swift`)**:
   - Store `diagnosedPrettyPrinted: Bool` and `diagnosedLines: [String]` in `CodeInspectorAiUiState` when diagnosis runs.
   - In `jumpToLine(_:)`, if `prettyPrintJson != aiState.diagnosedPrettyPrinted` on a valid JSON block, map the diagnosed line's key/snippet to the corresponding line index in the currently displayed lines before scrolling and highlighting.
6. **`[14]` ZIP Manifest Empty-Mailbox Live AI Fallback (`ZipArchiveInspectorSheetView+AiManifest.swift`)**:
   - In `runAiManifestBrief`, when `isAiLive` is true and `anchorId.isEmpty`, invoke `store.client.aiTranslateText(subject: context.subject.isEmpty ? report.archiveName : context.subject, body: prompt, targetLanguage: lang.aiLanguageCode)` and parse with `ZipArchiveAiEngine.parseManifestBrief(...)`; fall back to `heuristicBrief` only if parsing fails or throws.
7. **`[15]` & `[16]` Email Table Stable Row IDs & Persistent Q&A (`EmailTableExtractor.swift`, `EmailTableAiEngine+QaPersistence.swift`, `EmailTableExtractorSheetView.swift`, `EmailTableExtractorSheetView+AiAnalyst.swift`)**:
   - Add `EmailTableIndexedRow` (`id: Int { sourceIndex }`, `sourceIndex: Int`, `cells: [String]`) and helper projection on `ExtractedEmailTable`; iterate `EmailTableIndexedRow` in `EmailTableExtractorSheetView` so duplicate identical rows keep distinct exact `sourceIndex` values.
   - Add `EmailTableAiEngine+QaPersistence.swift` with FNV-1a table-scoped key (`table_ai_qa:<hash>`) and JSON encode/decode; auto-load persisted `aiQaTurns` when active table changes (non-demo), persist after each turn, and clear cache on Clear Q&A.
8. **`[22]` Related Threads Currency-Unit Shift Guard (`RelatedThreadsAiModels.swift`, `RelatedThreadsAiEngine.swift`, `RelatedThreadsAiEngine+FactGuard.swift`, `RelatedThreadsAiL10n.swift`, `RelatedThreadsAiDrawerView.swift`)**:
   - Add `currencyUnitWarnings: [String] = []` on `RelatedThreadFactGuardResult` (preserving existing init defaults).
   - Extract currency-unit shift detection in `RelatedThreadsAiEngine+FactGuard.swift` so when generated text uses a different currency symbol/code than source amounts (e.g., `USD`/`$` vs `RMB`/`¥`/`EUR`), it populates `currencyUnitWarnings` cleanly and renders a dedicated FX-check pill in `RelatedThreadsAiDrawerView.swift` with EN/ZH keys in `RelatedThreadsAiL10n.swift`.
9. **`[27]` Reader Image Lightbox Synchronized OCR Bounding-Box Overlay (`ReaderImageAiModels.swift`, `ReaderImageAiEngine.swift`, `ReaderImageAiDecoderDrawerView.swift`, `ReaderImageLightboxSheetView.swift`, `ReaderImageLightboxSheetView+AiDecoder.swift`)**:
   - Add `ReaderImageOcrRect` (`x`, `y`, `width`, `height: Double`) and `boundingBox: ReaderImageOcrRect? = nil` on `ReaderImageOcrBlock`.
   - Capture normalized top-left Vision boxes (`y = 1 - obs.boundingBox.origin.y - obs.boundingBox.height`) in `ReaderImageAiEngine.swift` and add demo rects on demo transcripts.
   - Sync `hoveredOcrBlockId` & `selectedOcrBlockId` between drawer block rows and an aspect-fit geometry overlay on the Lightbox image stage, highlighting the active OCR block box cleanly.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Self-check Swift syntax, visibility (`public`/`package`/`internal`), imports, EN/ZH key parity, and ensure every touched `.swift` file stays strictly **≤ 800 lines**.
- Do not add boilerplate `deferred_notes`.
