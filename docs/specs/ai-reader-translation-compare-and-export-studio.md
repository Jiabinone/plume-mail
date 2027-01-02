# Reader Translation Multi-Register Comparator, Cultural Nuance Decoder & Parallel Bilingual Export Studio

## Problem Statement
Plume Mail's reading pane (`MessageDetailView+Translation.swift`) supports streaming paragraph translation, four translation tones (`natural`, `formal`, `technical`, `literal`), and a glossary manager. However, when reading high-stakes cross-language emails (contracts, Japanese keigo negotiations, German technical RFCs, executive memos), a single translated pass still leaves three critical gaps:
1. **No Register Side-by-Side Diff**: Users cannot compare how the same email reads in two different registers (e.g., `Natural` vs `Literal` or `Formal` vs `Technical`) to catch over-paraphrasing or softened obligations ("shall" vs "may").
2. **No Full-Message Cultural Subtext & Ambiguity Decoder**: Subtle diplomatic hedging, cultural politeness formulas, idioms, and potential legal/numeric translation traps across the whole message are invisible without manually highlighting snippets one by one.
3. **No Inline Term-Lock Loop or Parallel Bilingual Export**: Users reading a translated email have no one-click way to lock newly spotted domain terms straight into `TranslationGlossaryStore.shared` and immediately re-translate, nor to export an aligned parallel bilingual Markdown/table dossier (Original ↔ Translation + Cultural Nuance Notes) for colleagues.

## Goals
- Create a pure-Swift translation comparison, nuance decoding, term-extraction, and parallel export engine in `PlumeReaderKit` (`TranslationCompareModels.swift`, `TranslationCompareEngine.swift`, `TranslationCompareL10n.swift`).
- Mount a clean, self-contained `TranslationCompareTriggerButton` inside `inlineTranslationCapsule` (and the globe menu) in `MessageDetailView+Translation.swift` — without modifying `AppStore.swift` or `MessageDetailView.swift`.
- Support **Side-by-Side Register Comparison** (Primary Tone vs Compare Tone, e.g., `Natural` vs `Literal` / `Formal` / `Technical`) powered by `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` using `[SEG N]` aligned paragraph payloads so every paragraph lines up cleanly across Original, Register A, and Register B.
- Support **AI Cultural Subtext, Ambiguity & Term-Lock Decoder** powered by `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary:...)` surfacing:
  - Subtle tone/register cues (politeness level, urgency, hedging vs commitment);
  - Potential ambiguity / nuance hotspots with original phrase, literal meaning, pragmatic intent, and risk level;
  - Candidate glossary terms with one-click **Lock Term in Glossary & Re-Translate** wired directly to `TranslationGlossaryStore.shared` + `store.applyGlossaryAndRetranslate(for: detail)`.
- Support **One-Click Parallel Bilingual Export** (Copy Parallel Markdown Table, Copy Side-by-Side Paragraphs + Nuance Notes, or Save `.md` via `NSSavePanel`).

## Design
### 1. Domain Kit (`PlumeReaderKit`)
- **`TranslationCompareModels.swift`**:
  - `TranslationNuanceSeverity`: `.info`, `.caution`, `.critical`.
  - `TranslationNuanceNote`: `id`, `sourcePhrase`, `literalMeaning`, `pragmaticIntent`, `advice`, `severity`.
  - `TranslationCandidateTerm`: `id`, `sourceTerm`, `suggestedTarget`, `preserveOriginal`, `reason`.
  - `TranslationCompareParagraph`: `id` (segment index), `original`, `primaryTranslated`, `alternateTranslated`, `differsSignificantly: Bool`.
  - `TranslationCompareReport`: `messageId`, `targetLanguage`, `primaryTone`, `alternateTone`, `primarySubject`, `alternateSubject`, `paragraphs: [TranslationCompareParagraph]`, `toneReadout`, `culturalSubtextSummary`, `nuanceNotes: [TranslationNuanceNote]`, `candidateTerms: [TranslationCandidateTerm]`, `source` (`.ai` / `.localFallback`).
  - `BilingualExportStyle`: `.parallelMarkdownTable`, `.interleavedBlocks`, `.plainTextDual`.
- **`TranslationCompareEngine.swift`**:
  - `buildSegmentedPayload(paragraphs: [String]) -> String` and `parseSegmentedOutput(_ text: String, count: Int) -> [String]` for `[SEG N]` alignment when fetching the alternate register pass via `ai.translate_text`.
  - `buildDeterministicReport(detail:activeTranslation:targetLanguage:primaryTone:alternateTone:localeCode:)`: generates realistic aligned paragraphs (reusing `activeTranslation.paragraphs` when present), detects obligation/hedging/numeric/legal cues (`shall`, `must`, `subject to`, `ASAP`, `kindly`, `恐れ入りますが`, `务必`, `原則として`, currencies/dates), extracts capitalized/acronym domain terms not yet in `TranslationGlossaryStore`, and flags paragraphs whose alternate rendering differs.
  - `buildNuancePrompt(detail:targetLanguage:primaryTone:alternateTone:localeCode:)` & `parseNuanceResponse(rawText:fallback:)`: builds strict JSON prompt for `ai.complete_text` (`scenario: "analysis"`, `responseFormat: "json"`) returning `tone_readout`, `cultural_subtext`, `nuance_notes`, and `candidate_terms`.
  - `renderExport(report:detail:style:includeNuanceNotes:localeCode:) -> String`: formats clean Parallel Markdown Table (`| Original | Translation (Tone) |`), Interleaved Bilingual Blocks, or Plain Text Dual export with header metadata and nuance footnotes.
- **`TranslationCompareL10n.swift`**: complete EN & ZH-Hans string dictionary (`translation_compare.*`).

### 2. Reader UI (`PlumeReaderUI` + minimal hook in `MessageDetailView+Translation.swift`)
- **`TranslationCompareTriggerButton.swift`**: self-contained `package struct TranslationCompareTriggerButton: View` taking `store: AppStore` and `detail: MessageDetail`, holding `@State private var showStudio: Bool = false`, rendering a compact icon button (`rectangle.split.2x1` / sparkles) inside `inlineTranslationCapsule` and presenting `TranslationCompareStudioSheetView`.
- **`TranslationCompareStudioSheetView.swift`**: `820 × 600` Atelier studio sheet with:
  - Header with Target Language badge, **Register A** picker (`Natural`/`Formal`/`Technical`/`Literal`) vs **Register B** picker, Run Live AI Compare button, and Export menu (Copy Parallel Markdown Table, Copy Interleaved Bilingual, Save `.md` file);
  - Segmented/tabbed body:
    1. **Parallel Register Diff**: side-by-side aligned cards for Subject + every paragraph showing Original (muted), Register A, and Register B, with a "Differences Only" toggle and "Use Register B in Reader" button (`store.setTranslationTone(alternateTone, for: detail)`);
    2. **Cultural Subtext & Nuance Decoder** (`TranslationCompareNuanceSectionView.swift`): tone readout card, cultural subtext summary, severity-badged nuance hotspot cards, and candidate glossary term chips with one-click **Lock Term** (persists to `TranslationGlossaryStore.shared`) + **Apply & Re-Translate Email** (`store.applyGlossaryAndRetranslate(for: detail)`).
- **`MessageDetailView+Translation.swift`** (currently 449 lines — add ~12 lines mounting `TranslationCompareTriggerButton(store: store, detail: detail)` in `inlineTranslationCapsule`, keeping file ≤ 470 lines).

## Non-Goals
- Do not modify `TranslationGlossarySheetView*`, `AppStore.swift`, `MessageDetailView.swift`, `CodeInspector*`, `EmailTableExtractor*`, `InboxInsights*`, `LinkInspector*`, `Subscription*`, or `ThreadStakeholders*`.
- Do not send structured JSON prompts via `ai.translate_text`.
- Do not write unit tests or run build/test commands in this fast-dev round.