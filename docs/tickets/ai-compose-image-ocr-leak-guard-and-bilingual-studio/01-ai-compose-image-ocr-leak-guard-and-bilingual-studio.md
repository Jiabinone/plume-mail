# Ticket: Compose Image Attachment Vision OCR Leak Guard & AI Bilingual Clearance Studio (`ai-compose-image-ocr-leak-guard-and-bilingual-studio-01`)

## Spec Reference
- [docs/specs/ai-compose-image-ocr-leak-guard-and-bilingual-studio.md](../../specs/ai-compose-image-ocr-leak-guard-and-bilingual-studio.md)

## Owned Paths (Strict)
- `apple/Sources/PlumeComposeKit/ComposeImageOcrAiModels.swift` (NEW)
- `apple/Sources/PlumeComposeKit/ComposeImageOcrAiEngine.swift` (NEW)
- `apple/Sources/PlumeComposeKit/ComposeImageOcrAiL10n.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeImageOcrAiDrawerView.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeImageOcrAiStudioSheetView.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeImagePrivacyPopoverView+AiOcrGuard.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeImagePrivacyPopoverView.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView.swift`

## Implementation Checklist
1. **Vision OCR & AI Engine (`PlumeComposeKit`)**:
   - Create `ComposeImageOcrAiModels.swift` (`ComposeImageLeakSeverity`, `ComposeImageLeakCategory`, `ComposeImageOcrLine`, `ComposeImageOcrScanResult`, `ComposeImageVisualLeakFinding`, `ComposeImageOcrAuditReport`, `ComposeImageOcrTargetLanguage`).
   - Create `ComposeImageOcrAiEngine.swift`:
     - Pure Apple `Vision` (`VNRecognizeTextRequest`) async multilingual text extraction (`zh-Hans`, `zh-Hant`, `en-US`, `ja-JP`, `ko-KR`, `de-DE`, `fr-FR`).
     - Deterministic secret/PII/URL local pre-scanner with masked secret snippets.
     - `ai.complete_text` JSON prompt builder & tolerant parser for bilingual visual privacy audit + safe-send cover note.
     - `[SEG N]` OCR line translation payload builder & parser for `ai.translate_text`.
     - Deterministic `--demo` bilingual OCR fixture & fallback audit report.
   - Create `ComposeImageOcrAiL10n.swift` with complete symmetric EN / ZH-Hans keys.
2. **Inline Drawer & Full Clearance Studio (`PlumeComposeUI`)**:
   - Create `ComposeImageOcrAiDrawerView.swift` (compact card embedded in `ComposeImagePrivacyPopoverView` showing OCR line count, risk verdict pill, quick scan & open-studio triggers).
   - Create `ComposeImageOcrAiStudioSheetView.swift` (multi-image selector, visual privacy verdict & masked leak cards, side-by-side bilingual OCR transcript with 1-click Glossary-aware translation, redaction checklist, and bilingual Safe-Send Cover Note with Copy & Insert into Draft).
   - Create `ComposeImagePrivacyPopoverView+AiOcrGuard.swift` wiring Vision OCR, `store.client.aiCompleteText(scenario: "analysis", responseFormat: "json")`, `store.client.aiTranslateText(...)`, and `onInsertCoverNote`.
3. **Minimal Host Wiring (`PlumeComposeUI`)**:
   - Update `ComposeImagePrivacyPopoverView.swift` (strictly ≤ 775 lines) to accept `store`, `composeSubject`, `composeBody`, `isShowingDemoPreview`, `loadSourceData`, `onInsertCoverNote`, and mount the OCR AI drawer + sheet.
   - Update `ComposeAttachmentBudgetBarView.swift` (strictly ≤ 745 lines) to pass its already-wired `store`, `composeSubject`, `composeBody`, `onInsertCoverNote`, and `onLoadWatermarkSourceData` into `ComposeImagePrivacyChipButton` without touching `ComposeWindowView.swift`.

## Fast Zero-Compile Dev Mode Constraints
- **Do NOT write unit tests** in this round.
- **Do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA round; focus on clean, compilable production code with every file strictly ≤ 800 lines, zero third-party Swift packages, explicit imports, symmetric EN/ZH-Hans copy, and rich `--demo` behavior.
- Never write real API keys anywhere in code, docs, or fixtures.
