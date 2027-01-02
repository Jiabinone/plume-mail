# Reader Synchronized Side-by-Side Bilingual Split Studio

## 1. Problem & Product Goal
Plume Mail's reading pane currently renders bilingual translations in a vertical stacked interlinear flow (`Original` above `Translated`). While great for quick scanning, heavy cross-language readers analyzing contracts, technical RFCs, executive memos, or multi-paragraph Japanese/English/German correspondence strongly prefer a **Synchronized Side-by-Side Dual-Column Bilingual Split Reader** where original and translated text sit horizontally aligned paragraph-by-paragraph (`¶1..¶N`), with interactive cross-highlighting, on-demand sentence-level alignment, and live streaming style refinement.

This feature introduces a dedicated Plume Atelier **Side-by-Side Bilingual Split Studio** launched directly from the Reader translation menu (`MessageDetailView+Translation.swift`), powered by `ai.complete_text_stream` for real-time Responses API reasoning + sentence alignment + per-paragraph streaming re-translation with direct cache write-back.

## 2. Core User Flows & Capabilities

### 2.1 Synchronized Dual-Column Paragraph Deck
- Extracts aligned paragraph pairs (`ParallelSplitParagraphPair`) from `store.activeTranslation` (or falls back to raw message paragraphs + instant "Translate All" / demo bilingual pairs if not yet translated).
- Displays left column (**Original** with detected source language badge) and right column (**Translated** with target language & tone badge) in synchronized horizontal rows (`¶1`, `¶2`, …) with adjustable column ratio (`40/60`, `50/50`, `60/40`) and comfortable reading typography scaling.
- Clicking or hovering any paragraph `¶k` highlights both the original and translated counterparts simultaneously, enables keyboard/toolbar prev/next paragraph stepping, and highlights matched terms from `TranslationGlossaryStore.shared` inline on both sides.
- Includes live bilingual filter search (matches either original or translated text and highlights matching rows).

### 2.2 Streaming Sentence-Level Alignment & Nuance Inspector (`ai.complete_text_stream`)
- Selecting any paragraph `¶k` and clicking **Align Sentences / 句级对照精析** launches a live `ai.complete_text_stream` request (with active SQLite glossary injection and Responses API reasoning trace):
  - Streams collapsible **Model Reasoning / 模型思考过程** + live preview with instant **Stop** (`ai.cancel_stream`);
  - Parses structured sentence pairs (`sourceSentence`, `translatedSentence`, `nuanceNote`, `omissionRisk: none|minor|attention`) so users can verify whether any conditional clause, number, date, or polite softener was dropped or shifted in translation.
  - Rich `--demo` mode provides realistic multi-sentence bilingual alignment & nuance cards immediately without network credentials.

### 2.3 Streaming Single-Paragraph Style Re-Translation & Live Cache Write-Back
- Right inside the Split Studio drawer for the selected paragraph `¶k`, users can pick a register preset (`Literal / 直译核验`, `Executive / 商务精炼`, `Plain / 通俗易懂`, `Diplomatic / 委婉得体`) and stream an alternative translation via `ai.complete_text_stream`.
- Clicking **Apply to Reader & Cache / 应用并写入缓存** updates `store.activeTranslation`, updates in-memory `store.translationCache[cacheKey]`, and persists to the daemon's SQLite translation cache (`client.setTranslationCache`), with a one-click revert to the previous paragraph version.

### 2.4 Parallel Bilingual Export
- One-click copy to clipboard in two clean formats:
  1. **Markdown Parallel Table** (`| # | Original | Translation |`)
  2. **TSV Dual-Column** (ready for Numbers / Excel / Notion)

## 3. Architecture & File Breakdown
- `PlumeReaderKit/ParallelSplitReaderModels.swift`: `ParallelSplitRatio`, `ParallelSplitRegisterPreset`, `ParallelSplitParagraphPair`, `ParallelSentenceAlignmentItem`, `ParallelAlignmentOmissionRisk`, `ParallelParagraphAlignmentReport`, `ParallelSplitExportFormat`.
- `PlumeReaderKit/ParallelSplitReaderEngine.swift`: paragraph pair extraction from `EmailTranslationResult` / `MessageDetail`, glossary term matching helper, `ai.complete_text_stream` prompt builders (sentence alignment + single-paragraph register re-translation), resilient JSON/code-fence parser, Markdown/TSV exporter, and deterministic `--demo` bilingual alignment & retranslation datasets.
- `PlumeReaderKit/ParallelSplitReaderL10n.swift`: complete EN/ZH symmetric localization dictionary.
- `PlumeReaderUI/Views/ParallelSplitReaderRowView.swift`: dual-column paired paragraph row with `¶N` gutter badge, active/hover cross-highlight, glossary chip indicators, and quick action pills.
- `PlumeReaderUI/Views/ParallelSplitAlignmentDrawerView.swift`: streaming drawer hosting collapsible Responses API reasoning trace, live streamed text, cancel button, sentence-by-sentence alignment cards with nuance/omission badges, and streaming register re-translation with Apply/Revert buttons.
- `PlumeReaderUI/Views/ParallelSplitReaderStudioSheetView.swift`: 960×660 Plume Atelier studio shell coordinating ratio picker, filter bar, glossary highlight toggle, synchronized paragraph deck, alignment drawer, and Markdown/TSV export controls.
- `PlumeApp/Views/MessageDetailView+ParallelSplitReader.swift`: lightweight `@MainActor @Observable` presentation bridge + `.parallelSplitReaderSheetHost(...)` modifier + `applyParallelSplitParagraphRevision(...)` cache write-back (leaves `MessageDetailView.swift` and `MessageDetailView+Toolbar.swift` completely untouched).
- `PlumeApp/Views/MessageDetailView+Translation.swift`: add compact ~14 lines exposing the **Side-by-Side Split Reader / 双栏对照精读** menu item inside the existing translation menu and attaching `.parallelSplitReaderSheetHost(...)`.

## 4. Guardrails
- Zero overlap with `MessageDetailView+Toolbar.swift` (occupied) or `MessageDetailView.swift`.
- Zero third-party Swift dependencies; all files strictly ≤ 800 lines; complete EN/ZH parity and `--demo` readiness.
