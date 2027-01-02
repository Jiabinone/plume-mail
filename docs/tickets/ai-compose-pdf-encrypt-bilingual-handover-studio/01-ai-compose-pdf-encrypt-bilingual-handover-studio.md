# Ticket: ai-compose-pdf-encrypt-bilingual-handover-studio-01

## Objective
Build the **Compose Encrypted PDF AI Bilingual Cover-Note, Zero-Leak Passcode Handover & Sensitivity Studio** inside `PlumeComposeKit` and `PlumeComposeUI`, wired directly into `ComposePdfEncryptPopoverView` via `ComposeAttachmentBudgetBarView` (zero overlap with `ComposeWindowView+EditorAndActions.swift`).

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-verification round.
- Focus on clean, warning-free, strictly compiling Swift 6 production code, keeping every file ≤ 800 lines, symmetric EN/ZH localization keys, and rich `--demo` support.

## Owned Paths (Do NOT touch files outside this list)
- `apple/Sources/PlumeComposeKit/ComposePdfEncryptAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposePdfEncryptAiL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposePdfEncryptAiEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePdfEncryptAiDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePdfEncryptAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePdfEncryptPopoverView+AiHandover.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePdfEncryptPopoverView.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView.swift`

## Implementation Checklist
1. **Read Reference Files First**:
   - Inspect `apple/Sources/PlumeComposeUI/Views/ComposePdfEncryptPopoverView.swift`, `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView.swift`, `apple/Sources/PlumeComposeKit/PdfEncryptModels.swift`, `apple/Sources/PlumeComposeKit/PdfEncryptEngine.swift`, and `apple/Sources/PlumeClient/PlumeClient+AI.swift` (for exact `aiCompleteText` signature and `AiScenario` / glossary parameters).
   - Check one recent Compose AI Studio (e.g., `ComposeAttachmentAiEngine.swift` or `ComposeImageOcrAiEngine.swift`) to follow exact Plume Atelier visual style and `ai.complete_text` call conventions.
2. **Domain Models & L10n (`PlumeComposeKit`)**:
   - `ComposePdfEncryptAiModels.swift`:
     - `PdfEncryptSensitivityTier` (`contractNda`, `financialTax`, `hrPayroll`, `boardStrategy`, `generalConfidential`)
     - `PdfEncryptHandoverChannel` (`sms`, `whatsapp`, `wechat`, `slack`, `signal`)
     - `PdfEncryptCoverNoteRegister` (`executive`, `politeBusiness`, `concise`)
     - `PdfEncryptTargetLanguage` (`en`, `zhHans`, `ja`, `de`, `fr`, `ko`, `es`)
     - `PdfEncryptZeroLeakCheck` (`passed: Bool`, `flaggedFragments: [String]`, `sanitizedCoverNote: String`)
     - `PdfEncryptAiHandoverReport` (sensitivity tier, risk summary in user locale, recommended `allowPrinting`/`allowCopying`, `coverNoteTarget`, `coverNoteBackTranslation`, `handoverTargetTemplate` using `{{PASSCODE}}` placeholder so the AI never needs to see the real password!, `handoverBackTranslation`, `securityChecklist: [String]`, `usedLiveAi: Bool`, `glossaryTermsApplied: [String]`).
     - **CRITICAL SECURITY DESIGN**: Never send the plaintext PDF password to any cloud AI endpoint! Always instruct the AI to use the literal placeholder `{{PASSCODE}}` in `handoverTargetTemplate`, then locally substitute the real password (or `••••••••` in masked preview) inside `ComposePdfEncryptAiEngine.renderHandoverMessage(template:password:masked:)` and run `verifyZeroLeak(coverNote:activePasswords:)` locally!
   - `ComposePdfEncryptAiL10n.swift`: complete symmetric EN & ZH localization dictionary.
3. **Engine (`ComposePdfEncryptAiEngine.swift`)**:
   - Build structured JSON prompt for `client.aiCompleteText` (`scenario: .compose`, `responseFormat: "json"`, glossary injection).
   - Parse tolerant JSON (stripping code fences, handling partial fields gracefully) and automatically run local `verifyZeroLeak(coverNote:activePasswords:)` to strip/flag any accidental leak.
   - Provide rich, realistic deterministic `--demo` / offline reports across all 7 languages, 5 channels, and 3 registers so `--demo` users get immediate high-craft bilingual cover-notes and handover cards.
4. **UI (`PlumeComposeUI`)**:
   - `ComposePdfEncryptAiDrawerView.swift`: compact Atelier card inside the popover showing sensitivity tier badge, Zero-Leak status pill, quick language selector, 1-click "Generate Bilingual Cover-Note" / "Open Handover Studio" buttons, and quick preview snippet with 1-click "Insert into Draft".
   - `ComposePdfEncryptAiStudioSheetView.swift`: 680×560 Atelier sheet with 3 focused sections/tabs:
     1. **Sensitivity & Permission Audit**: classification badge, risk narrative, 1-click "Apply Recommended Permissions" (updates `allowPrinting`/`allowCopying`), leak-guard verification banner.
     2. **Bilingual Cover-Note**: 7-language + 3-register selector, editable/preview target cover-note, collapsible Back-Translation verification card, glossary lock chips, 1-click "Insert into Draft" & "Copy".
     3. **Out-of-Band Passcode Handover**: channel selector pills (`SMS`, `WhatsApp`, `WeChat`, `Slack`, `Signal`), masked/reveal toggle for the local password substitution, target-language + user-language parallel preview, and 1-click "Copy Handover Message" (copies with real password if set, or placeholder reminder if not yet generated).
   - `ComposePdfEncryptPopoverView+AiHandover.swift`: extension adding `aiHandoverSection` + sheet binding, AND move `permissionBadge` / `encryptionResultCard` helper(s) here if needed so `ComposePdfEncryptPopoverView.swift` drops below 760 lines (strictly ≤ 800 lines!).
   - `ComposePdfEncryptPopoverView.swift` & `ComposeAttachmentBudgetBarView.swift`: wire `store: AppStore?`, `recipientHint: String?`, `onInsertCoverNote: ((String) -> Void)?`, `composeSubject`, `composeBody` cleanly from `ComposeAttachmentBudgetBarView` (line 321) into `ComposePdfEncryptChipButton` -> `ComposePdfEncryptPopoverView`.

## Definition of Done
- Plaintext PDF passwords are NEVER transmitted to AI prompts (`{{PASSCODE}}` local substitution + local Zero-Leak Guard).
- Users can audit PDF sensitivity, generate 7-language cover-notes with back-translation verification, insert directly into the Compose draft, and copy out-of-band handover messages for 5 channels.
- All files strictly ≤ 800 lines (especially `ComposePdfEncryptPopoverView.swift`), symmetric EN/ZH keys, zero third-party packages, and smooth `--demo` UX.
