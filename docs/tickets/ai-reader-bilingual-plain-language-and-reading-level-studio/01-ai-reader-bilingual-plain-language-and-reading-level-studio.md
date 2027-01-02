# Ticket: ai-reader-bilingual-plain-language-and-reading-level-studio-01

## Goal
Build the **Reader AI Bilingual Plain-Language Simplifier & Reading-Level Adapter Studio** in `PlumeReaderKit`, `PlumeReaderUI`, and `MessageDetailView+Translation.swift`, enabling users to simplify dense foreign emails across 4 reading-level tiers with real Responses API (`ai.complete_text`) glossary-aware synthesis, deterministic Zero-Fact-Loss verification, learner vocabulary glossary locking, and one-click brief handoff.

## Strict Constraints (Fast Dev Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this round (compilation, line-limit checks, and live UI/AI QA are deferred to the batch verification round).
- Keep every new and edited `.swift` file strictly **≤ 800 lines**.
- Zero third-party Swift dependencies; use explicit `import PlumeModels`, `import PlumeAppCore`, `import PlumeReaderKit`, `import PlumeReaderUI` (never `@_exported import`).
- Never hardcode API keys or leave stub/no-op buttons.
- Complete symmetric EN (`en`) and ZH (`zh-Hans`) localization for all UI copy.

## Owned Paths
- `apple/Sources/PlumeReaderKit/ReaderPlainLanguageModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderPlainLanguageL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderPlainLanguageEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderPlainLanguageButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderPlainLanguageCardsView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderPlainLanguageStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift` (edit — minimal hook only)

## Implementation Checklist
1. **Models (`ReaderPlainLanguageModels.swift`)**:
   - Define `ReaderReadingLevelTier: String, CaseIterable, Identifiable, Sendable, Codable` (`executive30s`, `plainEveryday`, `languageLearner`, `structuredTechnical`) with SF Symbols and localized titles/subtitles.
   - Define `ReaderComplexityMetrics`, `ReaderFactAnchorCheck` (`token`, `category`, `isPreserved`), `ReaderPlainParagraphPair` (`index`, `originalText`, `simplifiedText`, `bilingualGloss`, `clarificationNote`), `ReaderLearnerVocabItem` (`term`, `readingOrRegister`, `plainMeaning`, `nativeTranslation`, `exampleContext`), `ReaderPlainLanguageReport`, and an `@MainActor` session cache keyed by `(messageId, targetLanguage, tier, glossaryFingerprint)`.
2. **Localization (`ReaderPlainLanguageL10n.swift`)**:
   - Provide `ReaderPlainLanguageL10n.string(_:localeCode:)` and `format(_:localeCode:_:)` with complete, symmetric `en` and `zh-Hans` tables covering all titles, tier labels, KPI labels, fact-guard badges, vocab lock states, privacy notices, error banners, and copy/handoff toasts.
3. **Engine (`ReaderPlainLanguageEngine.swift`)**:
   - Implement `extractSourceParagraphs(from detail: MessageDetail) -> [String]` (falling back to `EmailTranslationHelper.extractParagraphs` when `textBody` is empty).
   - Implement `computeComplexityMetrics(originalText:simplifiedText:) -> ReaderComplexityMetrics` (word/CJK token count, avg sentence length, estimated reading seconds saved, complexity reduction percentage).
   - Implement `extractFactAnchors(from text: String) -> [String]` (detecting currency amounts, percentages, ISO/localized dates, deadlines, and multi-digit figures) and `verifyFactPreservation(anchors:in simplifiedText:) -> [ReaderFactAnchorCheck]`.
   - Implement `buildPrompt(detail:paragraphs:tier:targetLanguage:uiLocale:glossary:) -> (system: String, prompt: String)` requesting strict JSON (`headline`, `tldrBullets`, `decisionCallout`, `paragraphs`, `vocabItems`, `readabilitySummary`).
   - Implement tolerant JSON extraction/parsing `parseAiResponse(_:detail:paragraphs:tier:targetLanguage:modelLabel:) -> ReaderPlainLanguageReport?` that strips markdown code fences and runs local `computeComplexityMetrics` + `verifyFactPreservation` on the returned text.
   - Implement `buildDemoReport(detail:paragraphs:tier:targetLanguage:localeCode:) -> ReaderPlainLanguageReport` producing realistic, distinct output for each of the 4 tiers in both EN and ZH.
   - Implement `exportMarkdown(report:detail:localeCode:) -> String`.
4. **UI Components (`PlumeReaderUI`)**:
   - `ReaderPlainLanguageButtonView.swift`: Compact `PlumeIconButton` (`text.badge.star`) matching `TranslationFidelityQaTriggerView` styling, showing a subtle indicator dot when source email exceeds density threshold (e.g., ≥ 160 words/CJK chars or complex clauses) or in demo mode, presenting `ReaderPlainLanguageStudioSheetView` in `.sheet` with `.plumeThemeScope()`.
   - `ReaderPlainLanguageCardsView.swift`: Clean Atelier cards for (a) Complexity Audit KPI bar (reading time saved, avg sentence length delta, preserved-facts score), (b) Executive BLUF & Decision Callout card, (c) Zero-Fact-Loss Guard strip showing green/amber badges per numeric/date anchor, (d) Side-by-Side Original ↔ Simplified Bilingual Paragraph Deck with per-paragraph copy, and (e) Learner Vocabulary Gloss cards with one-click **Lock to Glossary** calling `TranslationGlossaryStore.shared.addEntry(source:target:preserveOriginal:false, note:)`.
   - `ReaderPlainLanguageStudioSheetView.swift`: `760×660` sheet with header, 4-tier pill selector, `TranslationTargetLanguage` menu, active glossary count badge, real AI (`store.client.aiCompleteText(..., scenario: "translation", responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)`) vs `--demo` fallback orchestration, task cancellation on disappear/re-trigger, Copy Bilingual Brief button, and **Open Draft with Brief** action.
5. **App Integration (`MessageDetailView+Translation.swift`)**:
   - Mount `ReaderPlainLanguageButtonView` directly alongside `TranslationFidelityQaTriggerView` inside `inlineTranslationCapsule(_:)`, wiring `onOpenComposeWithBrief` to prepare a reply/forward draft in `store.composeState` and call `openWindow(id: "compose")`.

## Definition of Done (No Build/Test Commands)
- All 7 owned files are written/updated cleanly with consistent Swift 6 `package` visibility and imports.
- Real AI mode calls `ai.complete_text` with `TranslationGlossaryStore.shared.rpcGlossaryParams`; `--demo` mode renders complete, tier-specific EN/ZH bilingual output without network calls.
- All files stay strictly ≤ 800 lines and EN/ZH localization keys match 1-to-1.
