# Spec: Compose Clarity AI Executive Brevity & Cross-Cultural Rewriter Studio

## Problem & Product Opportunity
`ComposeClarityPopoverView` currently provides local heuristic readability metrics (estimated reading time, word/CJK count, dense paragraphs, subject length) and a single rule-based paragraph splitter. Heavy cross-language office users drafting important emails still have to leave the clarity popover or manually rewrite verbose, overly blunt, or idiom-heavy drafts when writing to international executives, Japanese/German/Chinese formal stakeholders, or multilingual teams.

## Goals
1. Upgrade the Compose Clarity workflow with an **AI Bilingual Clarity & Executive Rewriter Studio** accessible directly from `ComposeClarityPopoverView` (without adding clutter to `ComposeWindowView+Header.swift`).
2. Offer 4 high-leverage cross-language clarity & executive rewrite modes powered by Plume Mail's Responses API (`ai.translate_text` with structured `tone` + `TranslationGlossaryStore` glossary injection):
   - **Executive BLUF (Cut ~40%)**: Restructures into Bottom-Line-Up-Front + crisp bullet asks.
   - **Cross-Cultural Diplomacy**: Softens abrupt phrasing into culturally appropriate high-context polite business register (supporting all 7 `TranslationTargetLanguage` options).
   - **Plain Global Language**: Replaces idioms, nested passive voice, and jargon with crisp, unambiguous international business prose.
   - **Bilingual Parallel Mirror**: Produces both a tightened primary-language draft and a side-by-side target-language executive mirror.
3. Provide real-time **Before vs After Clarity Telemetry** (re-running `ComposeClarityEngine.analyze` on the rewritten draft to show word/CJK delta %, reading-time saved, and grade improvement), **Fact Guard** (verifying all numbers, currency amounts, dates, URLs, and email addresses survive intact), and **Back-Translation Confidence Verification** when rewriting into another language.
4. Support **1-click Apply to Draft**, **Insert Bilingual Parallel**, and **Undo** restoring the pre-apply snapshot, plus 6-hour SQLite KV caching (`translation.cache_get` / `translation.cache_set`) in non-demo live mode and rich deterministic `--demo` previews.

## Architecture & Module Boundaries
- **`PlumeComposeKit`** (depends only on `PlumeModels`):
  - `ComposeClarityAiModels.swift`: `ComposeClarityAiPreset` (`.executiveBluf`, `.crossCulturalDiplomacy`, `.plainGlobal`, `.bilingualMirror`), `ComposeClarityAiFactGuard`, `ComposeClarityAiRewriteResult`, `ComposeClarityAiCacheEnvelope`.
  - `ComposeClarityAiEngine.swift`: Prompt builder instructing Responses API to return structured JSON (`rewritten_subject`, `rewritten_body`, `parallel_translation`, `clarity_changes`, `jargon_notes`, `cultural_tip`), resilient JSON/markdown parser, Fact Guard token extractor & verifier (numbers, currency, ISO/slash dates, URLs, email addresses), FNV-1a SQLite KV cache key builder (`clarity_ai_v1:<hash>`), and deterministic offline/demo generator covering all 4 presets and target languages.
  - `ComposeClarityAiL10n.swift`: Complete symmetric EN/ZH-Hans localization table.
- **`PlumeComposeUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`):
  - `ComposeClarityPopoverView.swift`: Adds optional `onOpenAiClarityStudio: (() -> Void)? = nil` on `ComposeClarityPillButton` and `ComposeClarityPopoverView`, rendering a polished Atelier CTA row at the bottom of the popover ("AI Clarity & Bilingual Rewriter").
  - `ComposeMarkdownToolbarView.swift`: Adds optional `onOpenAiClarityStudio: (() -> Void)? = nil` and forwards it to `ComposeClarityPillButton`.
  - `ComposeClarityAiRewriterSheetView.swift`: Focused Atelier modal sheet with preset segmented bar, target language selector (`TranslationTargetLanguage`), glossary lock badge count, before/after `ComposeClarityEngine` score delta strip, Fact Guard status badge, editable rewritten subject/body, optional bilingual parallel + back-translation verification strip, and Apply / Insert Bilingual / Copy / Undo controls.
- **`PlumeApp`**:
  - `ComposeWindowView.swift`: Minimal state & hook (`@State var showClarityAiStudio = false`, pass `onOpenAiClarityStudio`, attach `.composeClarityAiSheet(...)`) keeping file strictly ≤ 800 lines.
  - `ComposeWindowView+ClarityAi.swift`: Sheet modifier wiring live `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` (with `TranslationGlossaryStore.shared` params), SQLite KV cache (gated on `!store.isDemoMode`), back-translation pass, and draft apply + undo state.

## Non-Goals & Guardrails
- Zero third-party Swift packages.
- Do not touch `ComposeWindowView+Header.swift` or `ComposeDeliverability*` (in-flight).
- Never persist SQLite KV cache during `--demo` mode.
- Every `.swift` file strictly ≤ 800 lines.
