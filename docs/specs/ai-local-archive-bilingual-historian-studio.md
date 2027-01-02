# 本地 .eml/.mbox 档案 AI 双语史官、即时对照翻译与跨档案问答工作室（Local Archive AI Bilingual Historian, Translator & Cross-Archive Q&A Studio）

## Background & Problem
`LocalArchiveInspectorSheetView` lets users safely inspect offline `.eml` and `.mbox` email archives (e.g., Gmail Takeout exports, legal/project handoffs, historical foreign-vendor archives) with tracker blocking and local search. Currently, however, it has **zero translation and zero AI intelligence**:
1. Opening a foreign-language `.eml` or `.mbox` archive leaves users copying raw text out to external translators paragraph by paragraph.
2. Reviewing a multi-message `.mbox` archive to understand its chronological story, key decisions, financial figures, or dates requires reading every message manually.
3. Users cannot ask cross-language natural-language questions over a loaded `.mbox` archive (e.g., asking in Chinese about an English/Japanese archive) with clickable message citations, nor export a bilingual archive dossier.

## Goals
1. **Selected Archived Message Instant Bilingual Translation & Brief (`LocalArchiveAiDrawerView`)**:
   - Adds a compact ✨ **AI Translate & Brief** toggle and **AI Archive Historian** button inside `LocalArchiveInspectorSheetView` (keeping `LocalArchiveInspectorSheetView.swift` ≤ 765 lines by isolating all AI state/orchestration in `LocalArchiveInspectorSheetView+AiHistorian.swift`).
   - Translates the currently selected `LocalArchiveMessage` subject + paragraphs into any `TranslationTargetLanguage` (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) using `[SEG N]` batching via `store.client.aiTranslateText` with custom glossary injection (`TranslationGlossaryStore.shared`) and FNV-1a SQLite KV cache (`local_archive_tr:<hash>:<lang>`, 24h TTL).
   - Supports side-by-side **Bilingual Paragraph View** (Source + Translated) and **Translated Only** toggle, plus a concise 1–3 bullet AI Executive Brief & Key Facts strip with deterministic **Archive Fact Guard** checking currencies, dates, and reference numbers.
2. **Cross-Archive Bilingual Historian & Cited Q&A Studio (`LocalArchiveAiHistorianSheetView`, `840×600`)**:
   - **Bilingual Archive Dossier & Chronological Story**: compiles up to 16 filtered `LocalArchiveMessage` items into a bounded chronological digest and calls Plume's real Responses API (`store.client.aiDraftReply` anchored to an active/recent mailbox message ID, with graceful `store.client.aiTranslateText` fallback when the mailbox has no messages + FNV-1a SQLite KV cache `local_archive_hist:<hash>:<lang>`).
   - Extracts:
     - Bilingual Executive Overview of the archive,
     - Key Milestones / Decisions Timeline with clickable `[#N]` message citation badges (clicking jumps straight to that archived message inside `LocalArchiveInspectorSheetView` and dismisses/highlights cleanly!),
     - Structured Key Entities & Figures Ledger (amounts, dates, owners, risk flags) verified by deterministic Fact Guard.
   - **Cross-Language Archive Q&A Copilot**: multi-turn in-sheet Q&A over the loaded `.mbox` / `.eml` archive (ask in Chinese, English, Japanese, etc. with quick prompt chips like "Summarize all decisions & amounts", "Find unresolved commitments", "List all senders & roles"), returning concise bilingual answers with clickable `[#N]` archive message citations.
   - **Bilingual Markdown Dossier Export**: one-click **Copy Bilingual Dossier (Markdown)** and **Save Dossier (.md)** via `NSSavePanel`.
3. **Offline `--demo` & AI-Disabled Graceful Degradation**:
   - In `--demo` mode (where `LocalArchiveInspectorSheetView` auto-loads `LocalArchiveParser.sampleDemoArchive`), provides rich, realistic bilingual EN/ZH-Hans (plus sample JA/DE/FR/KO/ES) paragraph translations, historian timeline synthesis, and sample cross-archive Q&A responses completely offline.
   - Outside `--demo` when cloud AI is disabled (`!store.settings.ai.enabled`), provides deterministic local archive timeline/entity heuristics (sender roster, date range, extracted amounts/dates/tracker counts) plus a clear Settings → AI CTA without dead buttons.

## Architecture & Module Boundaries
- **`PlumeAttachmentsKit` (Pure Swift, `public`, `Sendable`)**:
  - `LocalArchiveAiModels.swift`: `LocalArchiveTranslationLayout`, `LocalArchiveBilingualParagraph`, `LocalArchiveMessageAiTranslation`, `LocalArchiveTimelineMilestone`, `LocalArchiveKeyFactItem`, `LocalArchiveFactGuardReport`, `LocalArchiveHistorianDossier`, `LocalArchiveQaTurn`, `LocalArchiveAiCacheEnvelope`.
  - `LocalArchiveAiEngine.swift`: FNV-1a 64-bit cache key builders (message translation & archive dossier), paragraph splitter + `[SEG N]` batch encoder/decoder with `TranslationGlossaryStore.shared` glossary injection, bounded multi-message archive digest builder, strict JSON prompt builders (Archive Historian Dossier & Cross-Archive Cited Q&A), resilient JSON/fence parser, `[#N]` citation extractor, deterministic `verifyArchiveFactGuard(sourceText:generatedText:)`, heuristic offline dossier/Q&A fallback, Markdown bilingual dossier compiler, and rich `--demo` fixtures aligned with `LocalArchiveParser.sampleDemoArchive`.
  - `LocalArchiveAiL10n.swift`: Complete `en` and `zh-Hans` localized strings with 100% key parity.
- **`PlumeAttachmentsUI` (SwiftUI, `package`)**:
  - `LocalArchiveAiDrawerView.swift`: Compact Atelier collapsible bilingual translation & brief card embedded in the right detail pane of `LocalArchiveInspectorSheetView`, featuring target language selector, Bilingual/Translated layout toggle, glossary badge, Fact Guard pill, Copy Translation, and Open Archive Historian button.
  - `LocalArchiveAiHistorianSheetView.swift`: Dedicated `840×600` Atelier sheet with two tabs (`Bilingual Dossier & Timeline` and `Cross-Archive Q&A`), target-language picker, Fact Guard banner, clickable `[#N]` archive citation chips (`onJumpToMessage`), quick Q&A starter chips, Copy Markdown Dossier, and Save `.md` file export.
- **`PlumeApp` (thin host wiring)**:
  - `LocalArchiveInspectorSheetView.swift`: Minimal surgical additions (~30–40 lines; currently 719 lines → stays ≤ 765 lines): add `import PlumeAttachmentsUI`, `@State` bindings for AI drawer/sheet/target language/translation cache map, header ✨ **AI Historian** button, right-pane ✨ **AI Translate** toggle pill + embedded `LocalArchiveAiDrawerView`, and `.sheet` presenting `LocalArchiveAiHistorianSheetView`.
  - `LocalArchiveInspectorSheetView+AiHistorian.swift`: All async orchestration (SQLite KV cache read/write via `store.client.getTranslationCache` / `setTranslationCache`, live `[SEG N]` `aiTranslateText` + Responses API `aiDraftReply`, `--demo` offline branch, citation jump handler, and `.md` dossier `NSSavePanel` export).

## Constraints & Redlines
- Zero third-party Swift packages; pure SwiftUI + Foundation.
- Every `.swift` file ≤ 800 lines (strictly keep `LocalArchiveInspectorSheetView.swift` ≤ 765 lines!).
- Strict Swift 6 concurrency (`Sendable`, `@MainActor`), explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeAttachmentsKit`, `PlumeAttachmentsUI`), never `@_exported import`.
- Zero hardcoded API keys or secrets.
- Full EN & ZH-Hans parity, Light/Dark Atelier palette compliance (`@Environment(\.plumePalette)`), and `accessibilityReduceMotion` support via `PlumeMotion`.