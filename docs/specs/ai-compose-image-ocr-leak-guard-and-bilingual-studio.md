# Compose Image Attachment Vision OCR Leak Guard & AI Bilingual Clearance Studio

## Problem Statement
When users attach screenshots of dashboards, invoices, chat threads, terminal logs, or IDs in Compose, `ComposeImagePrivacyPopoverView` currently only inspects and strips EXIF/GPS metadata. Sensitive text baked directly into the image pixels — API tokens, passwords, customer PII, internal revenue figures, staging URLs, or foreign-language contract terms — slips out completely unchecked, and recipients or senders working across languages cannot quickly verify or translate text embedded inside outgoing screenshots.

## Goals
1. **100% On-Device Apple Vision OCR Pre-Send Scan**: Use Apple's built-in `Vision` framework (`VNRecognizeTextRequest`, zero third-party dependencies) to extract multilingual text lines (`zh-Hans`, `zh-Hant`, `en-US`, `ja-JP`, `ko-KR`, `de-DE`, `fr-FR`) from every attached compose image locally before sending, paired with a deterministic regex pre-scanner for secrets/tokens/PII.
2. **AI Visual Privacy & Leak Clearance Audit (`ai.complete_text`)**: Send only the locally extracted OCR transcript (plus safe filename/metadata context — never raw image pixels) to `ai.complete_text` (scenario `"analysis"`, `responseFormat: "json"`) to produce a structured bilingual privacy verdict (`Safe` / `Caution` / `High Risk`), categorized leak findings (Credentials, PII, Financial/NDA, Internal URL), and concrete redaction recommendations.
3. **Foreign-Language Screenshot Text Translation (`ai.translate_text`)**: One-click bilingual translation of extracted OCR lines into the user's preferred language (with active Glossary support), displayed side-by-side (original OCR line ↔ translated line) so the sender can verify foreign-language screenshots before hitting Send.
4. **Bilingual Safe-Send Cover Note Handoff**: Generate a concise, polite bilingual cover note / context disclaimer (e.g., summarizing the redacted/cleared screenshot for an external recipient in the recipient's language + back-translation) with 1-click **Insert into Draft** (using the existing `onInsertCoverNote` callback already present on `ComposeAttachmentBudgetBarView` — zero edits to `ComposeWindowView.swift`!) or **Copy**.
5. **Rich `--demo` Fixture**: When `PLUME_DEMO_ATTACHMENTS=budget` is active in `--demo` mode, provide a realistic bilingual demo screenshot OCR scan (containing a staging API token pattern, internal Q4 revenue metric, Japanese/English UI snippet, and GPS warning) so every card, finding, translation, and cover-note action works immediately out of the box.

## Architecture & Design

### 1. Domain Models, Vision OCR & AI Engine (`PlumeComposeKit`)
- **`apple/Sources/PlumeComposeKit/ComposeImageOcrAiModels.swift` (NEW)**:
  - `ComposeImageLeakSeverity`: `.safe`, `.caution`, `.highRisk`.
  - `ComposeImageLeakCategory`: `.credential`, `.pii`, `.financial`, `.internalUrl`, `.confidential`, `.other`.
  - `ComposeImageOcrLine`: `id`, `index`, `text`, `confidence`, `detectedLanguageTag`, `translatedText: String?`, `flaggedCategory: ComposeImageLeakCategory?`.
  - `ComposeImageOcrScanResult`: `attachmentId`, `filename`, `lines: [ComposeImageOcrLine]`, `detectedLanguages: [String]`, `localFindings: [ComposeImageVisualLeakFinding]`, `scannedAt`.
  - `ComposeImageVisualLeakFinding`: `id`, `category`, `severity`, `matchedSnippet` (masked for secrets), `lineIndex`, `explanation`, `redactionAction`.
  - `ComposeImageOcrAuditReport`: `attachmentId`, `filename`, `verdict: ComposeImageLeakSeverity`, `executiveSummary`, `findings: [ComposeImageVisualLeakFinding]`, `redactionChecklist: [String]`, `safeCoverNoteSubjectHint`, `safeCoverNoteBody`, `safeCoverNoteBackTranslation`, `targetLanguage`, `isAiGenerated`.
  - `ComposeImageOcrTargetLanguage`: `.auto`, `.zhHans`, `.en`, `.ja`, `.ko`, `.de`, `.fr`.
- **`apple/Sources/PlumeComposeKit/ComposeImageOcrAiEngine.swift` (NEW)**:
  - `extractTextLines(from data: Data) async -> [ComposeImageOcrLine]` using `Vision` (`VNImageRequestHandler` + `VNRecognizeTextRequest` with `.accurate`, `usesLanguageCorrection = true`, multilingual recognition languages) on a background detached task; gracefully returns `[]` on unsupported/empty image data.
  - `detectLocalVisualLeaks(in lines: [ComposeImageOcrLine], localeCode: String) -> [ComposeImageVisualLeakFinding]` catching common secret/token shapes (`sk-`, `ghp_`, `Bearer `, `password=`), email/phone/ID patterns, IBAN/card patterns, and internal staging hosts, masking secret tails before display.
  - `buildAuditPrompt(filename:ocrLines:exifSummary:composeSubject:composeBody:targetLanguage:localeCode:) -> String` & tolerant `parseAuditResponse(_:attachmentId:filename:fallbackFindings:targetLanguage:localeCode:) -> ComposeImageOcrAuditReport`.
  - `[SEG N]` OCR line batch translation payload builder & parser (`buildOcrTranslationPayload`, `parseOcrTranslationResult`) for `ai.translate_text`.
  - `makeDemoScanResult(attachment:localeCode:)` & `makeFallbackAuditReport(...)` for instant offline / `--demo` parity.
- **`apple/Sources/PlumeComposeKit/ComposeImageOcrAiL10n.swift` (NEW)**:
  - Complete symmetric EN / ZH-Hans dictionary covering OCR scan states, leak categories, severity pills, translation controls, cover-note composer, and actions.

### 2. Modular UI Components (`PlumeComposeUI`)
- **`apple/Sources/PlumeComposeUI/Views/ComposeImageOcrAiDrawerView.swift` (NEW)**:
  - Compact Atelier inline card rendered inside `ComposeImagePrivacyPopoverView`: shows on-device Vision OCR status, extracted line count, highest leak severity badge (`Safe` / `Caution` / `High Risk`), top flagged snippet preview, and two crisp buttons: **Run OCR + AI Guard** and **Open Full Studio**.
- **`apple/Sources/PlumeComposeUI/Views/ComposeImageOcrAiStudioSheetView.swift` (NEW)**:
  - Spacious Atelier sheet (`640×540` min) with:
    - Attachment selector strip (when multiple images are attached) + target language picker + **Re-Scan & Audit** button.
    - **Visual Privacy Verdict Banner** (`Safe` / `Caution` / `High Risk`) with AI executive summary and structured leak finding cards (masked snippets + concrete redaction guidance).
    - **Bilingual OCR Transcript Panel**: side-by-side original OCR lines and 1-click translated lines (`ai.translate_text` with active Glossary) with highlighted risk lines.
    - **Safe-Send Cover Note & Redaction Advisory Card**: editable/copyable bilingual cover note + back-translation verification + **Insert into Draft** button wired to `onInsertCoverNote`.

### 3. Popover & Budget Bar Wiring (`PlumeComposeUI`)
- **`apple/Sources/PlumeComposeUI/Views/ComposeImagePrivacyPopoverView+AiOcrGuard.swift` (NEW)**:
  - `@MainActor` extension on `ComposeImagePrivacyPopoverView` orchestrating on-device Vision OCR scan (falling back to `makeDemoScanResult` in demo mode when the demo photo has no rendered text), `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")`, `store.client.aiTranslateText(...)` for OCR line bilingual translation, and `onInsertCoverNote` handoff.
- **`apple/Sources/PlumeComposeUI/Views/ComposeImagePrivacyPopoverView.swift`** (currently 719 lines):
  - Add optional parameters (`store: AppStore?`, `composeSubject: String`, `composeBody: String`, `isShowingDemoPreview: Bool`, `loadSourceData: ((ComposeAttachment) -> Data?)?`, `onInsertCoverNote: ((String) -> Void)?`) and mount `ComposeImageOcrAiDrawerView` + `.sheet(isPresented: $showOcrAiStudio)` (keeping file strictly ≤ 775 lines).
- **`apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView.swift`** (currently 731 lines):
  - Forward the existing `store`, `composeSubject`, `composeBody`, `onInsertCoverNote`, and `onLoadWatermarkSourceData` into `ComposeImagePrivacyChipButton` (~6 lines added, keeping file strictly ≤ 745 lines; zero changes needed in `ComposeWindowView.swift`).

## Non-Goals
- Do not touch `ComposeWindowView.swift` or `ComposeLinkSanitizer*` (owned by sibling in-flight ticket).
- Do not modify `ImageMetadataInspectorSheetView` in `PlumeAttachmentsUI` or `ReaderImageLightboxSheetView` in `PlumeReaderUI`.
- Do not upload raw image bytes to external APIs; only locally OCR-extracted text is sent to `ai.complete_text` / `ai.translate_text`.

## Acceptance Criteria
1. Opening the Image Privacy popover in Compose (`--demo --open-compose` with `PLUME_DEMO_ATTACHMENTS=budget`) displays the inline Vision OCR & AI Leak Guard card and lets the user launch the full Bilingual Visual Clearance Studio sheet.
2. Real attached PNG/JPEG screenshots are scanned locally via Apple `Vision` (`VNRecognizeTextRequest`), pre-flagged for secrets/PII, and audited via `ai.complete_text` (scenario `"analysis"`) with structured bilingual findings.
3. Foreign-language text extracted from screenshots can be translated in one click via `ai.translate_text` (preserving Glossary terms) into side-by-side original ↔ translated lines.
4. Generated bilingual Safe-Send Cover Note inserts cleanly into the Compose draft via `onInsertCoverNote` or copies to the pasteboard.
5. Every file stays strictly ≤ 800 lines, uses zero third-party Swift packages, and preserves 100% EN/ZH-Hans localization parity.
