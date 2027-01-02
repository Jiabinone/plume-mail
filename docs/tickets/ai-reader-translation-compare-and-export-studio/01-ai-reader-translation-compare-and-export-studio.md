# Ticket 01: Reader Translation Multi-Register Comparator, Cultural Nuance Decoder & Parallel Bilingual Export Studio

## Objective
Build a dedicated **Translation Register Comparator, Cultural Subtext & Nuance Decoder, One-Click Glossary Term-Lock, and Parallel Bilingual Export Studio** (`PlumeReaderKit` + `PlumeReaderUI`) mounted inside `MessageDetailView+Translation.swift`'s inline translation capsule.

## Scope & Owned Paths
- `docs/specs/ai-reader-translation-compare-and-export-studio.md`
- `docs/tickets/ai-reader-translation-compare-and-export-studio/01-ai-reader-translation-compare-and-export-studio.md`
- `apple/Sources/PlumeReaderKit/TranslationCompareModels.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationCompareEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationCompareL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationCompareTriggerButton.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationCompareStudioSheetView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationCompareNuanceSectionView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift` (edit, keep ≤ 470 lines)

## Implementation Checklist
1. **Domain Kit (`PlumeReaderKit`)**:
   - Create `TranslationCompareModels.swift` defining `TranslationNuanceSeverity`, `TranslationNuanceNote`, `TranslationCandidateTerm`, `TranslationCompareParagraph`, `TranslationCompareReport`, and `BilingualExportStyle` (all `Sendable`, `Equatable`).
   - Create `TranslationCompareL10n.swift` with complete EN and ZH-Hans localization keys (`translation_compare.*`).
   - Create `TranslationCompareEngine.swift`:
     - Extract original paragraphs via `EmailTranslationHelper.extractParagraphs(textBody:fallbackHTML:)` (reusing `store.activeTranslation?.paragraphs` when available);
     - Implement `[SEG N]` payload builder & parser for genuine alternate-register translation via `store.client.aiTranslateText(...)`;
     - Implement `buildDeterministicReport(...)` detecting legal/obligation/hedging/numeric cues and candidate proper-noun/acronym terms not already present in `TranslationGlossaryStore.shared.entries`;
     - Implement `buildNuancePrompt(...)` and `parseNuanceResponse(rawText:fallback:)` for strict JSON output from `store.client.aiCompleteText(...)`;
     - Implement `renderExport(report:detail:style:includeNuanceNotes:localeCode:)` supporting Parallel Markdown Table, Interleaved Bilingual Blocks, and Plain Text Dual export.
2. **Reader UI (`PlumeReaderUI`)**:
   - Create `TranslationCompareTriggerButton.swift` (`package struct`) hosting its own `@State private var showStudio = false`, presenting `TranslationCompareStudioSheetView(store: store, detail: detail)`.
   - Create `TranslationCompareStudioSheetView.swift` (`820 × 600`):
     - Dual register pickers (`primaryTone` defaulting to `store.activeTranslationTone`, `alternateTone` defaulting to `.literal` if primary is `.natural`, else `.natural`);
     - Live AI run executing two clean RPCs in parallel when AI is enabled:
       1. `store.client.aiTranslateText(subject: detail.summary.subject, body: segmentedBody, targetLanguage: targetLang.aiLanguageCode, tone: alternateTone.rawValue, glossary: glossaryParams)` for genuine alternate-register `[SEG N]` translation;
       2. `store.client.aiCompleteText(system:..., prompt: nuancePrompt, scenario: "analysis", outputLanguage: uiAiLang, responseFormat: "json", glossary: glossaryParams)` for structured cultural subtext, nuance notes, and candidate glossary terms;
     - Parallel Register Diff view with "Differences Only" filter and one-click "Apply Register B to Reader" (`store.setTranslationTone(alternateTone, for: detail)`);
     - Export menu: Copy Parallel Markdown Table, Copy Interleaved Bilingual, and Save `.md` file via `NSSavePanel` (`UTType.plainText` / `.markdown`).
   - Create `TranslationCompareNuanceSectionView.swift` displaying tone readout, cultural subtext card, severity-badged nuance hotspots, and candidate glossary terms with one-click **Lock Term** (adding to `TranslationGlossaryStore.shared`) + **Apply & Re-Translate** (`store.applyGlossaryAndRetranslate(for: detail)`).
3. **Minimal Reader Capsule Hook (`MessageDetailView+Translation.swift`)**:
   - Mount `TranslationCompareTriggerButton(store: store, detail: detail)` inside `inlineTranslationCapsule(_ detail: MessageDetail)` alongside the globe menu button (keep file ≤ 470 lines, do NOT touch `AppStore.swift` or `MessageDetailView.swift`).

## Guardrails & Constraints
- **Fast-Dev Zero-Compile Mode**: Do **NOT** write unit tests and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA round.
- Keep every `.swift` file strictly ≤ 800 lines; no third-party dependencies; no `@_exported import`.
- Never include real API keys.
- Use `ai.complete_text` for structured JSON nuance/term extraction and `ai.translate_text` strictly for genuine alternate-register `[SEG N]` translation.
- Ensure complete EN/ZH-Hans localization parity and rich `--demo` showcase behavior.