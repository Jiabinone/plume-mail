# Reader Paragraph-Level Bilingual Segment Refiner, Selective Re-Translate & Cache Override Studio

## Overview
Add a native Computer-Assisted Translation (CAT) style **Paragraph-Level Bilingual Segment Refiner** directly inside the Reader's inline translation capsule (`MessageDetailView+Translation.swift`). Today, if 90% of a translated email is great but paragraph 3 mistranslates an idiom, legal clause, or product name, the user's only choice is to re-translate the entire email blindly. This studio lets users inspect aligned `(original, translated)` segments, audit per-paragraph numeric/fact parity and glossary hits, selectively re-translate a single stubborn paragraph with a micro-prompt, lock newly spotted terms into `TranslationGlossaryStore.shared` in one click, edit inline with before/after diff, and commit the refined translation directly back into `store.activeTranslation` and SQLite `translation.cache_set`.

## User Stories
- As a bilingual reader, I can click a compact Segment Refiner icon inside the Reader's translation capsule (next to Multi-Register Compare) to open a clean paragraph-by-paragraph bilingual workbench.
- As a legal/finance/engineering reader, I can immediately see which paragraphs have numeric/date/currency drift warnings or active Glossary term locks.
- As a perfectionist reader, I can click any single paragraph, choose a quick refinement mode (`More Literal`, `Executive Polish`, `Plain Language`, `Explain Cultural Nuance`) or type a custom instruction, and re-translate **only that segment** via real `ai.complete_text` (Responses API `/responses` + active Glossary) without losing the rest of the email's translation.
- As a domain expert, I can lock a mistranslated phrase directly from a paragraph into `TranslationGlossaryStore.shared` (preserve verbatim or map to a fixed target term) and immediately re-refine matching segments.
- As a returning reader, I can click **Apply & Save to Cache** to update the live Reader bilingual/translated view immediately and persist the perfected `EmailTranslationResult` in Plume Mail's local SQLite translation cache (`translation.cache_set`).

## Architecture & Module Placement
- **`PlumeReaderKit`** (pure Swift 6 models, L10n, engine; depends only on `PlumeModels`):
  - `TranslationSegmentRefinerModels.swift`:
    - `SegmentRefinementPreset`: `.moreLiteral`, `.executivePolish`, `.plainLanguage`, `.culturalNote`
    - `SegmentFactDrift`: `missingInTranslation: [String]`, `extraInTranslation: [String]`
    - `EditableTranslationSegment`: `id: Int`, `original: String`, `initialTranslated: String`, `currentTranslated: String`, `culturalNote: String?`, `isRefining: Bool`, `isEdited: Bool`, `factDrift: SegmentFactDrift`, `glossaryHits: [String]`
    - `SegmentRefinementResult`: `refinedText: String`, `culturalNote: String?`, `suggestedTerms: [(source: String, target: String, preserveOriginal: Bool)]`
  - `TranslationSegmentRefinerL10n.swift`: Full EN & `zh-Hans` localization strings with strict key parity.
  - `TranslationSegmentRefinerEngine.swift`:
    - Builds initial `[EditableTranslationSegment]` from `EmailTranslationResult` (or falls back to extracting paragraphs from `MessageDetail` + realistic `--demo` bilingual pairs when opened before translation completes).
    - Deterministic per-paragraph `auditFactDrift(original:translated:)` checking exact numbers, currencies, percentages, ISO dates, and ticket/invoice codes, plus `detectGlossaryHits(original:translated:glossary:)`.
    - Prompt builder (`buildSegmentSystemPrompt`, `buildSegmentUserPrompt`) passing previous/next paragraph context (read-only), the target paragraph, current translation, preset or custom micro-instruction, target language, and active `TranslationGlossaryParam` list.
    - Resilient JSON parser (`parseSegmentRefinementResponse`) extracting `refined_translation`, optional `cultural_note`, and optional `suggested_glossary_terms`.
    - Deterministic `--demo` refinement helper (`demoRefineSegment(...)`) for offline/demo evaluation.
    - Helper `buildUpdatedTranslationResult(base:detail:subject:segments:target:engine:)` returning a refreshed `EmailTranslationResult` ready for `store.activeTranslation` and JSON encoding for `client.setTranslationCache(key:contentJson:)`.
- **`PlumeReaderUI`** (SwiftUI views; `package` access, zero edits to `MessageDetailView.swift` or `EmailWebView.swift`):
  - `TranslationSegmentRefinerButtonView.swift`: Compact icon button (`slider.horizontal.below.rectangle` or `text.alignleft`) matching `TranslationCompareTriggerButton`, managing `@State private var showStudio = false` internally so `MessageDetailView.swift` is untouched.
  - `TranslationSegmentRefinerSheetView.swift`: 840x620 two-pane or split-inspector macOS sheet:
    - Top summary bar: Translated Subject editor (optional toggle), total segments, edited count, fact-drift warning filter (`All` / `Needs Attention` / `Edited`), and **Apply & Save to Cache** primary CTA.
    - Left/Main segment list: Aligned source ↔ editable translation cards with paragraph index `#1..#N`, fact-drift badges, glossary-hit chips, Before/After diff pill when modified, and one-click Revert Segment.
    - Right/Active segment AI inspector: Quick preset chips (`More Literal`, `Executive Polish`, `Plain Language`, `Cultural Nuance`), custom micro-prompt field, **Re-Translate Segment** button (calling real `store.client.aiCompleteText(..., scenario: "translation", outputLanguage: ..., responseFormat: "json", glossary: glossaryParams)`), Cultural Nuance note card, and **Quick Lock Term to Glossary** mini-form (`source` -> `target` or `Keep Original`) that writes straight into `TranslationGlossaryStore.shared`.
- **`PlumeApp`**:
  - `MessageDetailView+Translation.swift`: Insert `TranslationSegmentRefinerButtonView(store: store, detail: detail)` inside `inlineTranslationCapsule(_:)` right beside `TranslationCompareTriggerButton(store: store, detail: detail)` (currently 451 lines; diff ~3 lines).

## Technical Constraints
- Strictly NO edits to `MessageDetailView.swift` or `EmailWebView.swift` (occupied by in-flight semantic-find ticket).
- Keep all new and edited files <= 800 lines, Swift 6 `Sendable` compliant, zero third-party packages.
- Persist refined translations via `store.client.setTranslationCache(key: store.translationCacheKey(...), contentJson: ...)` and update `store.activeTranslation` live on `@MainActor`.
- Full EN & `zh-Hans` parity and deterministic `--demo` support.
