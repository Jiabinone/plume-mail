# Ticket: Reader Paragraph-Level Bilingual Segment Refiner, Selective Re-Translate & Cache Override Studio

## Objective
Implement the Reader Paragraph-Level Bilingual Segment Refiner Studio as specified in `docs/specs/ai-reader-bilingual-segment-refiner-studio.md`.

## Strict Execution Mode (Fast Zero-Compile Dev Round)
- **DO NOT write unit tests** in this round.
- **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this round.
- Focus 100% on writing clean, Swift 6 (`Sendable` + `package` access) compilable production code, keeping every file strictly `<= 800` lines, maintaining complete EN/ZH localization parity, and providing high-craft `--demo` support.

## Owned Paths (Do NOT touch files outside this list)
- `apple/Sources/PlumeReaderKit/TranslationSegmentRefinerModels.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationSegmentRefinerL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationSegmentRefinerEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationSegmentRefinerButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationSegmentRefinerSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift` (edit — add `TranslationSegmentRefinerButtonView` next to `TranslationCompareTriggerButton`)

## Implementation Steps
1. **`PlumeReaderKit/TranslationSegmentRefinerModels.swift`**:
   - Define `SegmentRefinementPreset`, `SegmentFilterMode` (`.all`, `.driftWarnings`, `.edited`), `SegmentFactDrift`, `SuggestedGlossaryTerm`, `EditableTranslationSegment`, and `SegmentRefinementResult` (all `Sendable`, `Equatable`).
2. **`PlumeReaderKit/TranslationSegmentRefinerL10n.swift`**:
   - Add complete EN and `zh-Hans` strings for trigger tooltip, sheet header, filter pills, preset chips, fact-drift alerts, glossary quick-lock form, diff/revert labels, save-to-cache confirmation, and error states.
3. **`PlumeReaderKit/TranslationSegmentRefinerEngine.swift`**:
   - Implement `buildSegments(from:detail:target:glossary:isDemo:localeCode:)` creating aligned `EditableTranslationSegment` items with per-segment `auditFactDrift` and `detectGlossaryHits`.
   - Implement `auditFactDrift(original:translated:)` comparing normalized numeric tokens, currency figures, percentages, dates, and alphanumeric IDs (`#123`, `INV-2026`, `SLA-99.9%`).
   - Implement `buildSegmentSystemPrompt` and `buildSegmentUserPrompt` with surrounding paragraph context (read-only), active glossary rules, preset directive, and optional user instruction.
   - Implement `parseSegmentRefinementResponse(_:fallbackOriginal:)` stripping code fences and parsing JSON (`refined_translation`, `cultural_note`, `suggested_terms`), with plain-text fallback if model omits JSON wrapper.
   - Implement `demoRefineSegment(...)` for `--demo` / AI-disabled fallback.
   - Implement `buildUpdatedTranslationResult(...)` producing an updated `EmailTranslationResult` (preserving `translatedHtml` clearance or regenerating clean `paragraphs` so bilingual & translated views reflect all edits immediately) and JSON encoder helper for `translation.cache_set`.
4. **`PlumeReaderUI/Views/TranslationSegmentRefinerButtonView.swift`**:
   - Mirror `TranslationCompareTriggerButton.swift`: compact `PlumeIconButton` inside the inline translation capsule with its own `@State private var showStudio = false` presenting `TranslationSegmentRefinerSheetView`.
5. **`PlumeReaderUI/Views/TranslationSegmentRefinerSheetView.swift`**:
   - Build an 840x620 Plume Atelier studio sheet:
     - Top header: Subject quick-edit field, KPI badges (Total Segments, Drift Warnings, Edited), filter segmented bar, and **Apply & Save to Cache** button.
     - Master list (left/center): Selectable paragraph cards showing `#N`, original excerpt, inline `TextEditor` / editable translated text, Before/After toggle when modified, fact-drift warning pills, glossary-hit pills, and Revert button.
     - Inspector rail (right): Quick refinement preset chips (`More Literal`, `Executive Polish`, `Plain Language`, `Cultural Nuance`), custom instruction field, **Re-Translate Selected Segment** button calling real `store.client.aiCompleteText(system:prompt:scenario: "translation", outputLanguage: ..., responseFormat: "json", glossary: glossaryParams)`, Cultural Nuance disclosure box, and **Quick Lock Term to Glossary** card that persists straight into `TranslationGlossaryStore.shared` (`addOrUpdate` / `upsert` — check exact `TranslationGlossaryStore` API in `PlumeModels/TranslationGlossaryModels.swift` before calling!).
     - On **Apply & Save to Cache**: update `store.activeTranslation = updated`, set `store.translationDisplayMode = store.translationDisplayMode == .original ? .bilingual : store.translationDisplayMode`, and call `try? await store.client.setTranslationCache(key: cacheKey, contentJson: json)` using `store.translationCacheKey(messageId:engine:target:tone:)`.
6. **`PlumeApp/Views/MessageDetailView+Translation.swift`**:
   - Place `TranslationSegmentRefinerButtonView(store: store, detail: detail)` right next to `TranslationCompareTriggerButton(store: store, detail: detail)` inside `inlineTranslationCapsule(_:)`.

## Done Criteria
- Inline translation capsule cleanly displays the Segment Refiner button without overflowing or touching `MessageDetailView.swift`.
- Users can audit per-paragraph fact drift, selectively re-translate single paragraphs via real `ai.complete_text` (or `--demo` fallback), lock terms into the persistent Glossary, and apply/save refined translations back into both the live Reader and SQLite translation cache.
- Zero changes outside `owned_paths`, zero real API keys, zero third-party packages.
