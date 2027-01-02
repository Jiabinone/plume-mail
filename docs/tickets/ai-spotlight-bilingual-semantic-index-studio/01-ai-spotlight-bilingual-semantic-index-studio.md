# Ticket 01: AI Bilingual Spotlight Semantic Enrichment & Recall Studio

## Context
Read `docs/specs/ai-spotlight-bilingual-semantic-index-studio.md` and inspect:
- `apple/Sources/PlumeProductivityKit/SpotlightIndexingModels.swift`
- `apple/Sources/PlumeAppCore/Services/SpotlightIndexingService.swift`
- `apple/Sources/PlumeProductivityUI/Views/SpotlightSettingsSectionView.swift`
- `apple/Sources/PlumeClient/PlumeClient+AI.swift`

## Hard Constraints
- **Fast-Dev Zero-Compile Mode**: Do **NOT** write unit tests, and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on writing clean, strictly compilable Swift 6 production code.
- **File Size Redline**: Keep EVERY new or modified `.swift` file ≤ 800 lines.
- **Zero 3rd-Party Packages**: Pure Apple frameworks (`Foundation`, `SwiftUI`, `CoreSpotlight`) + existing Plume targets only.
- **Owned Paths Only**: Modify/create ONLY the files listed in `owned_paths`. Never touch `Models.swift`, `AppStore.swift`, `AskInbox*`, or Rust files.
- **EN/ZH Symmetry & `--demo` Isolation**: 100% EN and ZH-Hans L10n key parity; never write to real `UserDefaults` or real `CSSearchableIndex` when `--demo` is active.
- **Live AI RPC**: Always call `store.client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary:TranslationGlossaryStore.shared.rpcGlossaryParams)` — never send JSON prompts through `ai.translate_text`.

## Implementation Checklist
1. **`apple/Sources/PlumeProductivityKit/SpotlightAiBilingualModels.swift`** (`public` types):
   - Define `SpotlightBilingualLanguagePack`, `SpotlightEnrichmentSource`, `SpotlightBilingualEnrichmentEntry`, `SpotlightAiRecallHit`, `SpotlightAiRecallProbeReport`, and `SpotlightAiEnrichmentStore` (`load`/`save`/`clear` honoring `isDemoMode`).
2. **`apple/Sources/PlumeProductivityKit/SpotlightAiBilingualEngine.swift`** (`public` engine):
   - Implement `buildBatchPrompt`, `parseBatchResponse`, `buildDeterministicFallback`, `applyEnrichments`, `simulateRecall`, and sample bilingual probe queries for both EN and ZH locales.
   - Enforce `privacySubjectAndSenderOnly`: never include message snippets in AI prompts or `bilingualSnippet` / `contentDescription` when privacy mode is enabled.
3. **`apple/Sources/PlumeProductivityKit/SpotlightAiBilingualL10n.swift`** (`public` L10n):
   - Provide complete, symmetrical `en` and `zh-Hans` dictionaries (`spotlight_ai.*`) and `string(_:localeCode:)` / `formatted(_:localeCode:_:)`.
4. **`apple/Sources/PlumeAppCore/Services/SpotlightIndexingService.swift`**:
   - Store `bilingualEnrichmentsById` (loaded via `SpotlightAiEnrichmentStore` with `isDemoMode`), reset it cleanly in `configureForDemoIfNeeded`, merge enrichments via `SpotlightAiBilingualEngine.applyEnrichments` inside `syncMessages` and `reindexNow`, and expose `applyBilingualEnrichments(_:messages:localeCode:)` and `clearBilingualEnrichments(messages:localeCode:)`.
5. **`apple/Sources/PlumeProductivityUI/Views/SpotlightSettingsSectionView.swift` & `SpotlightSettingsSectionView+AiBilingual.swift`**:
   - Add minimal `@State private var showAiBilingualStudio = false` + sheet presentation and mount the compact AI Bilingual Enrichment strip (using `PlumeAtelier` tokens, `plumePalette`, `PlumeTypography`, `PlumeMetrics`).
6. **`apple/Sources/PlumeProductivityUI/Views/SpotlightAiBilingualStudioSheetView.swift` & `SpotlightAiBilingualRecallProbeView.swift`**:
   - Build the `820 × 600` Atelier studio sheet with:
     - Language pack selector, privacy-mode guard badge, "Run AI Enrichment" live RPC action (with graceful deterministic fallback + status banner), and "Apply to Spotlight" CTA;
     - Enriched Entries list with removable keyword chips, bilingual title preview, detected language pill, and source badge (`AI` / `Local`);
     - Interactive Cross-Language Recall Lab (`SpotlightAiBilingualRecallProbeView`) comparing Raw vs. AI-Enriched Spotlight hits side-by-side with clickable bilingual query chips.

## Verification (Code-Level Self-Audit Only — Zero Compile/Test Runs)
- Verify every `import`, `public`/`package` access level, `@MainActor`/`Sendable` conformance, and `AppStore` property (`store.client`, `store.messages`, `store.effectiveLocaleCode`, `store.isDemoMode || store.launchDemoMode`).
- Verify `SpotlightIndexingService.swift` and `SpotlightSettingsSectionView.swift` remain well under 800 lines, and all new files stay ≤ 650 lines.
- Verify EN and ZH-Hans dictionaries in `SpotlightAiBilingualL10n.swift` have identical key sets.
