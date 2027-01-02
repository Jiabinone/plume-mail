# Ticket: ai-reader-image-ocr-bilingual-decoder-studio-01

## Goal
Implement the **Reader Image OCR & AI Bilingual Visual Decoder Studio** inside `ReaderImageLightboxSheetView`, combining on-device Apple Vision OCR (`VNRecognizeTextRequest`) with Plume's Responses API (`aiDraftReply` + `aiTranslateText` + SQLite KV cache) for instant bilingual image decoding, structured fact extraction, OCR Fact Guard verification, and cross-language reply handoff.

## Strict Fast-Dev Constraints (MUST FOLLOW)
- **Zero-Compile / Zero-Test Mode**: Do **NOT** write unit tests and do **NOT** run `cargo check`, `cargo test`, `swift build`, `swift test`, or `scripts/check-file-lines.sh`.
- Self-verify with static inspection and `wc -l` that every new/modified file is strictly **≤ 800 lines**, Swift 6 concurrency-safe (`Sendable`, `@MainActor`, explicit module imports, no `@_exported import`), and has **100% EN/ZH-Hans L10n key parity**.
- Never write any real API key or secret into any file.
- Only touch files listed in `owned_paths`.

## Owned Paths
- `apple/Sources/PlumeReaderKit/ReaderImageAiModels.swift` (create)
- `apple/Sources/PlumeReaderKit/ReaderImageAiEngine.swift` (create)
- `apple/Sources/PlumeReaderKit/ReaderImageAiL10n.swift` (create)
- `apple/Sources/PlumeReaderUI/Views/ReaderImageAiDecoderDrawerView.swift` (create)
- `apple/Sources/PlumeReaderUI/Views/ReaderImageAiReplySheetView.swift` (create)
- `apple/Sources/PlumeReaderUI/Views/ReaderImageLightboxSheetView+AiDecoder.swift` (create)
- `apple/Sources/PlumeReaderUI/Views/ReaderImageLightboxSheetView.swift` (modify — minimal hook ≤ 40 lines)

## Implementation Checklist
1. **`PlumeReaderKit/ReaderImageAiModels.swift`** (`public` types, `Sendable`, `Codable`, `Equatable`):
   - `ReaderImageOcrBlock` (`id`, `index`, `text`, `confidence: Float`) & `ReaderImageOcrTranscript` (`blocks`, `rawText`, `detectedLanguageHint`, `isDemoTranscript`).
   - `ReaderImageVisualKind`: `screenshotUi`, `receiptInvoice`, `posterFlyer`, `chartSlide`, `errorLog`, `documentScan`, `general`.
   - `ReaderImageExtractedFact` (`id`, `category`, `label`, `value`, `verifiedInOcr: Bool`).
   - `ReaderImageTranslatedBlock` (`id`, `index`, `originalText`, `translatedText`).
   - `ReaderImageFactGuardReport` (`checkedTokens: [String]`, `missingTokens: [String]`, `inventedTokens: [String]`, `isClean: Bool`).
   - `ReaderImageAiDecodeReport` (`imageKey`, `visualKind`, `detectedSourceLanguage`, `targetLanguage`, `headline`, `summary`, `keyTakeaways: [String]`, `facts: [ReaderImageExtractedFact]`, `blocks: [ReaderImageTranslatedBlock]`, `factGuard: ReaderImageFactGuardReport`, `generatedAtTs: Int64`, `fromCache: Bool`, `isDemo: Bool`).
   - `ReaderImageReplyIntent` (`acknowledgeConfirm`, `clarifyDetail`, `reportScreenshotError`, `shareBilingualSummary`), `ReaderImageReplyTone` (`warmProfessional`, `executiveCrisp`, `technicalConcise`, `politeFormal`), `ReaderImageReplyDraft` (`subject`, `body`, `backTranslation`, `targetLanguage`, `factGuard`, `isDemo`).
   - `ReaderImageAiCacheEnvelope` (24h TTL = `86_400` seconds) and `ReaderImageAiDecoderState` (bundled struct holding drawer visibility, loading/OCR flags, targetLanguage, displayMode `bilingual/original/translated`, per-image cached OCR transcripts & reports, error message, reply sheet presentation & draft state).

2. **`PlumeReaderKit/ReaderImageAiEngine.swift`**:
   - `import Vision`, `import CoreGraphics`, `import Foundation`, `import PlumeModels`.
   - `recognizeText(from cgImage: CGImage) async throws -> ReaderImageOcrTranscript`: runs `VNRecognizeTextRequest` off the main actor (`Task.detached(priority: .userInitiated)`), sets `recognitionLevel = .accurate`, `usesLanguageCorrection = true`, `recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR", "fr-FR", "de-DE", "es-ES"]`, sorts observations top-to-bottom (descending Vision `boundingBox.midY` bucketed by line height, ascending `minX`), merges adjacent lines into readable blocks capped at 28 blocks / 8,000 chars.
   - `cacheKey(messageId:partId:ocrHash:targetLanguage:uiLocale:glossaryFingerprint:) -> String` using deterministic 64-bit FNV-1a (`img_ai:<16hex>`).
   - `buildVisualDecodePrompt(filename:emailSubject:senderName:ocrTranscript:targetLanguage:uiLocale:glossaryLines:) -> String` and tolerant JSON parser `parseVisualDecodeResponse(_:ocrTranscript:imageKey:targetLanguage:)`.
   - `encodeSegmentedBlocks(_:)` and tolerant `parseSegmentedTranslation(_:sourceBlocks:)` for `[SEG N]` batch translation via `aiTranslateText`.
   - `evaluateOcrFactGuard(ocrText:outputText:) -> ReaderImageFactGuardReport` verifying numbers/amounts/dates/URLs/emails/error-codes with comma/whitespace normalization.
   - `buildReplyPrompt(...)` & `parseReplyDraftResponse(...)` for `ReaderImageAiReplySheetView`.
   - `exportBilingualMarkdown(filename:report:localeCode:) -> String`.
   - Rich `--demo` offline fixtures (`demoOcrTranscript(for:emailSubject:localeCode:)`, `demoDecodeReport(...)`, `demoReplyDraft(...)`) producing realistic multi-block bilingual output for EN and ZH-Hans (and other 5 languages).

3. **`PlumeReaderKit/ReaderImageAiL10n.swift`**:
   - Complete `en` and `zh-Hans` dictionaries covering all toolbar, drawer, visual-kind, filter, Fact Guard, reply studio, empty/error, and copy/export strings with 100% key parity.

4. **`PlumeReaderUI/Views/ReaderImageAiDecoderDrawerView.swift`**:
   - 340pt Atelier right-hand side panel with calm hierarchy:
     - Header (visual-kind pill, target language Menu across 7 languages, Regenerate button, Close drawer button).
     - Privacy badge ("Local Vision OCR · Text-only AI").
     - Loading state distinguishing "Running Vision OCR..." vs "AI Decoding & Translating...".
     - Empty OCR state (with hint to rotate upside-down scans and re-scan) and AI-disabled state (still showing raw local OCR blocks + Copy OCR + Settings -> AI CTA).
     - Decoded report sections: Executive Brief card, Fact Guard verification pill, Extracted Key Facts chips (tap-to-copy value), Segmented OCR view (`Bilingual` / `Original` / `Translated` segmented control) with per-block copy, and sticky footer bar (**Copy Markdown** + **Draft Reply**).

5. **`PlumeReaderUI/Views/ReaderImageAiReplySheetView.swift`**:
   - 780×560 Atelier sheet: Intent pills, 7-language target selector, tone selector, optional user guidance field, Generate / Regenerate CTA, editable Subject & Target-Language Body, side-by-side Back-Translation Verification card, OCR Fact Guard banner, Copy Reply, and **Open in Compose** handoff button.

6. **`PlumeReaderUI/Views/ReaderImageLightboxSheetView+AiDecoder.swift` & `ReaderImageLightboxSheetView.swift`**:
   - Keep `ReaderImageLightboxSheetView.swift` edits ≤ 40 lines:
     - Add `@State var aiDecoderState = ReaderImageAiDecoderState()`.
     - Add `@Environment(\.openWindow) var openWindow`.
     - Expose `currentItem`, `currentPayload`, `localeCode`, `feedbackMessage`, `feedbackIsError`, `rotationDegrees` as internal (remove `private`) for the sibling extension.
     - Add compact **AI Decode** pill button in `headerToolbar` next to `exportControls`.
     - Wrap `stageCanvas` in an `HStack(spacing: 0)` that shows `ReaderImageAiDecoderDrawerView` on the trailing edge when `aiDecoderState.isDrawerOpen` is true (widening frame smoothly or fitting neatly within `980×640` / `920×640` without cramping the image stage).
     - Attach `.sheet(isPresented: $aiDecoderState.isReplySheetPresented) { aiReplySheetView }`.
     - When `currentItem?.id` changes, sync/load cached decode state or trigger decode if drawer is already open.
   - In `+AiDecoder.swift`:
     - Handle CGImage extraction from `currentPayload.image` (applying `rotationDegrees` if user rotated a sideways scan!).
     - Check SQLite KV cache (`store.client.getTranslationCache`) before calling live AI (`store.client.aiDraftReply` + `store.client.aiTranslateText`), persist non-demo results (`store.client.setTranslationCache`).
     - Compose handoff: `store.prepareReply(detail: detail, replyAll: false)`, set `store.composeState.subject` & `store.composeState.body`, call `openWindow(id: "compose")`.

## Done Criteria (Zero-Compile Mode)
- All 7 owned files created/updated cleanly; every file verified `<= 800` lines via `wc -l`.
- `ReaderImageAiL10n` has 100% EN/ZH-Hans key parity.
- Works offline in `--demo` mode (zero network requests, zero `UserDefaults` writes) and wires live Responses API calls + 24h SQLite KV cache when AI is enabled.
- Explicit imports only (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`, `Vision`, `SwiftUI`, `AppKit`); no third-party dependencies.
