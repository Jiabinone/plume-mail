# Ticket 01: Attachments Hub Vision OCR Bilingual Scanner & Translator Studio

- **ID**: `ai-attachment-ocr-bilingual-scanner-studio-01`
- **Spec**: `docs/specs/ai-attachment-ocr-bilingual-scanner-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Scope & Owned Paths
- `apple/Sources/PlumeAttachmentsKit/AttachmentVisionOCR.swift`
- `apple/Sources/PlumeAttachmentsKit/AttachmentOcrBilingualModels.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/AttachmentOcrBilingualL10n.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/AttachmentOcrBilingualEngine.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentOcrBilingualTriggerView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentOcrBilingualStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+OcrBilingual.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (minimal ≤ 12-line hook only)

## Implementation Requirements
1. **Upgrade `AttachmentVisionOCR.swift`** (keep total ≤ 520 lines):
   - Add `AttachmentOcrLanguagePreset` (`autoMultilingual`, `cjkEnglish`, `japanese`, `korean`, `european`) mapping to Apple Vision BCP-47 language lists (`zh-Hans`, `zh-Hant`, `en-US`, `ja-JP`, `ko-KR`, `de-DE`, `fr-FR`, `es-ES`).
   - Add `AttachmentOcrPageBlock` (`pageNumber`, `text`, `averageConfidence`, `lineCount`) and `AttachmentStructuredOcrResult` (`status`, `pages`, `totalPageCount`, `scannedPageCount`, `combinedText`, `preset`).
   - Add `extractStructuredFromImage(data:preset:...)` and `extractStructuredFromPDF(data:preset:...)` reusing existing image scaling and Vision recognition pipeline while keeping existing `extractFromImage` / `extractFromPDF` APIs untouched.
   - Add `isOcrCandidate(filename:contentType:)` returning `true` for supported images and PDFs.
2. **Domain Models, L10n & Engine (`PlumeAttachmentsKit`)**:
   - `AttachmentOcrBilingualModels.swift`: define `AttachmentOcrStudioTab` (`.bilingual`, `.facts`, `.rawAndQa`), `AttachmentOcrBilingualSegment` (`id`, `pageNumber`, `cleanedOriginal`, `translatedText`, `matchedGlossaryTerms`), `AttachmentOcrStructuredFact` (`id`, `label`, `value`, `translatedValue`, `category`), `AttachmentOcrFactGuardReport` (`checkedTokens`, `missingTokens`, `isAllPreserved`), `AttachmentOcrBilingualReport`, and `AttachmentOcrQaTurn`.
   - `AttachmentOcrBilingualL10n.swift`: provide complete EN and ZH-Hans localization tables with exact 1:1 key parity.
   - `AttachmentOcrBilingualEngine.swift`:
     - Build strict JSON system/user prompts for `ai.complete_text` instructing the model to repair OCR line-wrap/hyphenation noise, detect source language, translate each page/section into target language honoring `TranslationTone` + `TranslationGlossaryEntry` locked terms, and extract structured facts + summary.
     - Implement resilient JSON parser (handles markdown fences or partial responses with graceful fallback).
     - Implement deterministic `verifyFactGuard(sourceText:translatedText:)` checking numbers, currency amounts, ISO/slash dates, emails, and uppercase invoice/reference codes.
     - Implement `exportBilingualMarkdown(report:filename:localeCode:)` and `buildReplyDraftBody(report:filename:localeCode:)`.
     - Implement realistic `--demo` OCR + bilingual fixtures matched to attachment filename/type (PDF quotes/invoices, scanned receipts, images) so demo mode renders full multilingual content immediately.
3. **Studio UI (`PlumeAttachmentsUI`)**:
   - `AttachmentOcrBilingualTriggerView.swift`: Atelier-styled pill trigger button shown for PDF & image attachments with clear tooltip and accessibility label.
   - `AttachmentOcrBilingualStudioSheetView.swift` (keep ≤ 750 lines):
     - Header with attachment filename, detected language badge, Vision local-OCR badge, and AI endpoint privacy badge (respecting local-only privacy setting with an "Open AI Settings" action when blocked).
     - Control strip: OCR language preset picker, target translation language picker, tone picker, and Run / Re-Scan CTA.
     - Automatic local Vision OCR execution on attachment bytes (via `store.loadAttachmentData` / cached download in real mode, or demo fixtures in `--demo` mode) followed by `store.client.aiCompleteText(...)` with `TranslationGlossaryStore.shared` active entries.
     - Tab 1 (`Bilingual Parallel`): page filter pills + aligned Original Cleaned vs. Target Translation cards + matched glossary tags + per-segment copy.
     - Tab 2 (`Facts & Fact-Guard`): document summary card, structured fact grid, action items list, and Fact-Guard parity verification banner.
     - Tab 3 (`Raw OCR & Q&A`): selectable raw/cleaned OCR view + interactive follow-up Q&A prompt bar (`ai.complete_text`) + footer actions: Copy Bilingual Markdown & Open Cross-Language Reply Draft.
4. **AttachmentsHub Integration (`PlumeApp`)**:
   - `AttachmentsHubView+OcrBilingual.swift`: render `AttachmentOcrBilingualTriggerView` and present `AttachmentOcrBilingualStudioSheetView` with compose handoff.
   - `AttachmentsHubView+Detail.swift`: add `@State var ocrBilingualTarget: IndexedAttachmentItem?`, place `ocrBilingualTrigger(for: item)` in `AttachmentFlowLayout`, and attach `.sheet(item: $ocrBilingualTarget)`. Keep total lines strictly ≤ 760.

## Redlines & Zero-Compile Fast Dev Rules
- Every Swift file MUST stay ≤ 800 lines; zero third-party dependencies; Swift 6 `Sendable` / `package` access compliance; explicit imports (`import PlumeAttachmentsKit`, `import PlumeAttachmentsUI`).
- **Fast dev mode**: Do NOT write unit tests, and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on clean, compiling, bug-free production code with symmetric EN/ZH keys and complete `--demo` support, then finish.
