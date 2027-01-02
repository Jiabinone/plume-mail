# Spec: Attachments Hub Vision OCR Bilingual Scanner & Translator Studio

## Problem & Motivation
Cross-border teams constantly receive scanned PDFs, customs/invoice photos, Japanese/German/French/Korean contract screenshots, and receipt scans in the Attachments Hub (`--view attachments`). Currently `AttachmentVisionOCR` only recognizes `["zh-Hans", "zh-Hant", "en-US"]` as a flat background search string, leaving users with no interactive OCR document scanner, no multilingual CJK+European Vision OCR presets, no AI OCR-artifact repair (broken wraps, hyphenation, garbled tables), no side-by-side bilingual document translation with Glossary lock & Fact-Guard, and no structured key-value extraction or reply handoff inside Attachments Hub.

## Goals
1. **Multilingual & Page-Aware Apple Vision OCR (`AttachmentVisionOCR.swift`)**:
   - Extend `AttachmentVisionOCR` with selectable language presets (`autoAll`, `cjkEnglish`, `european`, `japanese`, `korean`, `germanFrenchSpanish`) covering `zh-Hans`, `zh-Hant`, `en-US`, `ja-JP`, `ko-KR`, `de-DE`, `fr-FR`, `es-ES`.
   - Add page-aware extraction (`extractStructuredFromImage` / `extractStructuredFromPDF`) returning per-page blocks (`pageNumber`, `rawText`, `averageConfidence`, `lineCount`) without breaking existing `extractFromImage` / `extractFromPDF` signatures.
2. **AI OCR Artifact Cleanup, Bilingual Parallel Translation & Fact-Guard (`PlumeAttachmentsKit`)**:
   - Clean raw OCR breaks/artifacts and produce aligned bilingual segments (original cleaned paragraph + idiomatic target-language translation) via `store.client.aiCompleteText(...)` (`AiScenario` translation/general) with active `TranslationGlossaryStore` locked terms injected.
   - Extract structured document facts (`documentType`, `issuer`, `documentDate`, `referenceNumbers`, `monetaryAmounts`, `actionItems`, `confidenceNote`) and run deterministic Fact-Guard parity verification on numbers, currencies, dates, emails, and reference IDs.
   - Provide rich `--demo` multilingual scanned-document presets (e.g., Tokyo supplier scanned PDF quote in Japanese, Berlin freight/customs invoice scan in German, San Francisco NDA scan in English) so `--view attachments --demo` works instantly without external network.
3. **Atelier Interactive Studio UI (`PlumeAttachmentsUI` + `AttachmentsHubView`)**:
   - Surface a compact **"OCR 双语扫描 / OCR Bilingual Scan"** action pill inside `AttachmentsHubDetailView` for image and PDF attachments (delegated to `AttachmentsHubView+OcrBilingual.swift` so `AttachmentsHubView+Detail.swift` grows by ≤ 12 lines).
   - Studio sheet (`AttachmentOcrBilingualStudioSheetView`, ~980×680) with:
     - Top control bar: OCR language preset picker, target translation language picker, tone/register selector (`natural` / `formal` / `technical`), privacy badge (local Vision OCR vs. cloud/local AI host + local-only privacy block guard), and Run/Re-Scan CTA.
     - 3-tab workbench:
       1. **Bilingual Parallel View (双语对照)**: Page selector pills + aligned original cleaned OCR & idiomatic translation cards with glossary hit chips and per-segment copy.
       2. **Key Facts & Fact-Guard (关键字段与事实守卫)**: Structured metadata cards (issuer, date, reference IDs, amounts, action items) + deterministic Fact-Guard badge showing preserved/drifted tokens.
       3. **Raw OCR & Follow-Up (原始识别与追问)**: Editable/copyable cleaned OCR text, one-click follow-up Q&A input powered by `ai.complete_text`, Copy Bilingual Markdown, and **Open Cross-Language Reply Draft** handing off directly to `store.openReplyDraft(...)` / compose state.

## Non-Goals
- No third-party Swift dependencies (pure Apple Vision + PDFKit + SwiftUI).
- Does not touch `MessageDetailView*` or `PlumeReaderUI` (inline email images remain owned by `ReaderImageLightboxSheetView`).
- Does not modify `.file-size-baseline.json` or grow any file beyond 800 lines.

## Architecture & Module Boundaries
- **`PlumeAttachmentsKit`** (depends only on `PlumeModels`):
  - `AttachmentVisionOCR.swift`: add `AttachmentOcrLanguagePreset`, `AttachmentOcrPageBlock`, `AttachmentStructuredOcrResult`, `extractStructuredFromImage`, `extractStructuredFromPDF`.
  - `AttachmentOcrBilingualModels.swift`: request/result models, `AttachmentOcrBilingualSegment`, `AttachmentOcrStructuredFact`, `AttachmentOcrFactGuardReport`, `AttachmentOcrQaTurn`, `AttachmentOcrStudioTab`.
  - `AttachmentOcrBilingualL10n.swift`: full EN + ZH-Hans symmetric localization dictionary + helper.
  - `AttachmentOcrBilingualEngine.swift`: prompt builders (strict JSON schema + glossary lock + OCR cleanup rules), tolerant JSON parser, deterministic Fact-Guard verifier, Markdown exporter, and rich `--demo` fixtures.
- **`PlumeAttachmentsUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeAttachmentsKit`):
  - `AttachmentOcrBilingualTriggerView.swift`: Atelier trigger button & badge for supported image/PDF attachments.
  - `AttachmentOcrBilingualStudioSheetView.swift`: full interactive OCR scan + AI bilingual studio sheet with local-only privacy enforcement, AI settings deep-link, follow-up Q&A, Markdown copy, and compose handoff.
- **`PlumeApp`**:
  - `AttachmentsHubView+OcrBilingual.swift`: sheet presenter and helper methods on `AttachmentsHubDetailView`.
  - `AttachmentsHubView+Detail.swift`: minimal hook (`@State var ocrBilingualTarget`, button placement in `AttachmentFlowLayout`, `.sheet(item: $ocrBilingualTarget)`).
