# Ticket: Nested `.eml` Forwarded Email AI Bilingual Forensic Decoder & Cross-Language Escalation Studio

- **ID**: `ai-nested-eml-bilingual-decoder-and-reply-studio-01`
- **Spec**: `docs/specs/ai-nested-eml-bilingual-decoder-and-reply-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Fast-Dev Zero-Compile Contract (MANDATORY)
- **DO NOT** write unit test files (`*Tests.swift`).
- **DO NOT** run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.
- Focus on clean, warning-free, Swift 6–strict production code.
- Keep EVERY created or modified file strictly **<= 750 lines** (hard redline is 800). Verify with `wc -l` on your owned files before committing.
- Never write any real API key or private endpoint URL anywhere in code, comments, or fixtures.

## Owned Paths (Strictly Bounded)
Create / modify ONLY these 7 files:
1. `apple/Sources/PlumeAttachmentsKit/NestedEmlAiModels.swift` (new)
2. `apple/Sources/PlumeAttachmentsKit/NestedEmlAiL10n.swift` (new)
3. `apple/Sources/PlumeAttachmentsKit/NestedEmlAiEngine.swift` (new)
4. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlViewerSheetView.swift` (edit)
5. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlViewerSheetView+AiDecoder.swift` (new)
6. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlAiDecoderDrawerView.swift` (new)
7. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlAiEscalationSheetView.swift` (new)

## Implementation Checklist

### Step 1: Pure-Swift Domain Models, L10n & Engine (`PlumeAttachmentsKit`)
- [ ] **`NestedEmlAiModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
  - Define `NestedEmlAiRiskLevel` (`safe`, `caution`, `highRisk`, `critical`), `NestedEmlAiFactCategory` (`amount`, `deadline`, `commitment`, `identity`, `security`, `attachment`), `NestedEmlAiExtractedFact`, `NestedEmlAiForensicBrief`, `NestedEmlBilingualParagraph`, `NestedEmlBilingualTranslation`, `NestedEmlAiDrawerTab` (`brief`, `bilingual`), `NestedEmlBilingualDisplayMode` (`interleaved`, `translationOnly`), `NestedEmlEscalationIntent` (`replyOriginal`, `internalEscalation`, `securityReport`, `requestClarification`), `NestedEmlEscalationTone` (`executive`, `diplomatic`, `firm`, `legalFormal`), `NestedEmlFactGuardItem`, `NestedEmlFactGuardResult`, and `NestedEmlEscalationDraft`.
- [ ] **`NestedEmlAiL10n.swift`**:
  - Provide `public enum NestedEmlAiL10n: Sendable` with `string(_ key: String, localeCode: String)` and `format(_ key: String, localeCode: String, _ args: CVarArg...)`.
  - Guarantee 100% 1:1 key parity between `en` and `zhHans` dictionaries covering all drawer headers, tabs, risk badges, fact categories, bilingual display modes, escalation intents/tones, fact-guard pills, empty/error/loading states, and AI-disabled CTA.
- [ ] **`NestedEmlAiEngine.swift`**:
  - Import `Foundation`, `NaturalLanguage`, `PlumeModels`.
  - Implement deterministic FNV-1a 64-bit `contentFingerprint(for inspection: NestedEmlInspection) -> String`, `briefCacheKey(...)`, `translationCacheKey(..., glossaryFingerprint:)`, plus JSON encode/decode helpers.
  - Implement `detectSourceLanguage(for inspection: NestedEmlInspection) -> TranslationTargetLanguage` using `NLLanguageRecognizer` over `subject + sanitizedPreviewText`.
  - Implement `splitParagraphs(from inspection: NestedEmlInspection, maxParagraphs: Int = 24, maxChars: Int = 10_000) -> (paragraphs: [String], wasTruncated: Bool)`.
  - Implement `[SEG N]` marker encoding/decoding (`encodeSegmentedBody`, `parseSegmentedTranslation`) plus glossary directive builder using `[TranslationGlossaryEntry]` so preserved terms stay verbatim and custom terms map consistently.
  - Implement `buildForensicPrompt(inspection:, targetLanguage:)` & resilient JSON extraction/decoding (`parseForensicBrief(raw:, inspection:, targetLanguage:)` falling back gracefully to `buildHeuristicBrief`).
  - Implement `buildEscalationPrompt(...)`, `parseEscalationDraft(...)`, and `verifyEvidenceFacts(draftSubject:, draftBody:, inspection:, selectedFacts:) -> NestedEmlFactGuardResult` validating numbers/amounts, dates, sender email addresses, and referenced Message-ID fragments.
  - Implement `exportBilingualMarkdown(inspection:, brief:, translation:, localeCode:) -> String`.
  - Implement rich offline `--demo` builders (`demoForensicBrief`, `demoBilingualTranslation`, `demoEscalationDraft`) that adapt accurately to both `en` and `zh-Hans` UI/target languages.

### Step 2: Sheet Integration & Async Orchestration (`PlumeAttachmentsUI`)
- [ ] **`NestedEmlViewerSheetView.swift`** (keep total <= 705 lines!):
  - Review visibility of existing properties needed by `NestedEmlViewerSheetView+AiDecoder.swift`: change ONLY the needed properties (`stack`, `currentInspection`, `localeCode`, `isDemoActive`, `feedbackMessage`, `feedbackIsError`, `palette`, `reduceMotion`) from `private` to `internal` (do NOT leave anything `private` that the sibling `+AiDecoder.swift` accesses!).
  - Add `internal` `@State` properties for AI Decoder (`showAiDrawer`, `aiDrawerTab`, `aiBilingualMode`, `aiTargetLanguage`, `aiBrief`, `aiTranslation`, `isRunningAiBrief`, `isRunningAiTranslation`, `aiErrorMessage`, `selectedFactIds`, `showAiEscalationSheet`, `aiBriefTask`, `aiTranslationTask`).
  - Add a compact `aiDecoderToggleButton` in `headerBar` (sparkles icon + localized "AI Decoder" label, tinted `palette.accentAi` when open).
  - Wrap the main inspection content in an `HStack(spacing: 0)` that shows `aiDecoderDrawerPane(inspection)` (`width: 348`) on the trailing edge when `showAiDrawer` is true, expanding the sheet frame smoothly (`width: showAiDrawer ? 1140 : 820, height: 600`).
  - Attach `.sheet(isPresented: $showAiEscalationSheet)` presenting `NestedEmlAiEscalationSheetView`.
  - Call `resetAiStateForFrameChange()` in `loadInitial()`, `drillIntoNestedAttachment(...)`, `popNestedFrame()`, and cancel AI tasks in `.onDisappear`.
- [ ] **`NestedEmlViewerSheetView+AiDecoder.swift`**:
  - Implement `aiDecoderToggleButton`, `aiDecoderDrawerPane(_ inspection:)`, `toggleAiDrawer()`, `runAiForensicBrief(forceRefresh:)`, `runAiBilingualTranslation(forceRefresh:)`, `resetAiStateForFrameChange()`, `copyAiBilingualMarkdown()`.
  - Configure `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)` before reading `enabledEntries` and `glossaryFingerprint`.
  - Check SQLite cache via `store.client.getTranslationCache(key:)` / `setTranslationCache(key:contentJson:)` ONLY when `!isDemoActive`.
  - In Live AI mode (`store.settings.ai.enabled && !isDemoActive`), call `store.client.aiDraftReply(messageId: item.messageId, instruction: ..., outputLanguage: aiTargetLanguage.aiLanguageCode)` for forensic brief, and `store.client.aiTranslateText(subject: ..., body: ..., targetLanguage: aiTargetLanguage.aiLanguageCode)` for `[SEG N]` bilingual paragraph translation.
  - When `!isDemoActive && !store.settings.ai.enabled`, populate `NestedEmlAiEngine.buildHeuristicBrief` immediately and display the AI Settings CTA.
- [ ] **`NestedEmlAiDecoderDrawerView.swift`**:
  - Build a clean, refined Plume Atelier drawer (`PlumeMetrics`, `PlumeTypography`, `PlumePalette`, `PlumePressButtonStyle`, `PlumeMotion`) with:
    - Top bar: AI Decoder title + `TranslationTargetLanguage` picker + Refresh icon button + Close button.
    - Segmented switcher: `Forensic Brief` vs `Bilingual Reader`.
    - Brief view: Risk verdict pill + plain-language authentication/spoof explanation card, Executive Headline & Summary, checkable Key Facts cards, Recommended Actions list, Copy Markdown button, and primary **"Draft Bilingual Reply / Escalation"** button.
    - Bilingual Reader view: Interleaved / Translation Only segmented toggle, active Glossary terms badge, translated subject block, paragraph-by-paragraph bilingual cards (or translation-only cards), truncation banner if `wasTruncated`, and Copy Bilingual Markdown button.
    - AI-disabled informational banner with `@Environment(\.openSettings)` button.
- [ ] **`NestedEmlAiEscalationSheetView.swift`**:
  - Build a 740×580 modal sheet using `store: AppStore`, `item: IndexedAttachmentItem`, `inspection: NestedEmlInspection`, `brief: NestedEmlAiForensicBrief?`, `preselectedFactIds: Set<String>`.
  - Provide Intent chips (`replyOriginal`, `internalEscalation`, `securityReport`, `requestClarification`), Tone chips (`executive`, `diplomatic`, `firm`, `legalFormal`), Target Language menu (defaults to detected counterparty language for `replyOriginal` and UI language for `internalEscalation`), and evidence fact chip toggles.
  - Call `store.client.aiDraftReply(messageId: item.messageId, ...)` in live mode (with back-translation JSON fields, falling back to `aiTranslateText` if back-translation omitted), or `NestedEmlAiEngine.demoEscalationDraft` in `--demo` mode / heuristic scaffold when AI disabled.
  - Render editable Recipient / Subject / Body fields alongside a collapsible/side-by-side **Native Back-Translation Verification** card and **Evidence Fact Guard** badges (green check for preserved facts, amber warning for missing facts).
  - Wire **"Open in Compose"** to populate `store.composeState` (using `ComposeSignatureHelper.applyInitialSignature`), clear `store.lastComposeError`, invoke `@Environment(\.openWindow)` (`openWindow(id: "compose")`), and dismiss.

## Static Pre-Commit Checks (No Build/Test Commands)
1. Check `wc -l` on all 7 owned files — every single file must be **<= 750 lines**.
2. Verify every `NestedEmlAiL10n.string(...)` / `.format(...)` key exists in BOTH `en` and `zhHans` tables.
3. Verify every Swift 6 access level (`public` in `PlumeAttachmentsKit`, `internal`/`package` across `NestedEmlViewerSheetView.swift` and `+AiDecoder.swift`) and explicit imports (`PlumeModels`, `PlumeAppCore`, `PlumeClient`, `PlumeAttachmentsKit`, `SwiftUI`, `AppKit`, `NaturalLanguage`).
4. Verify zero hardcoded API keys or private endpoints.
