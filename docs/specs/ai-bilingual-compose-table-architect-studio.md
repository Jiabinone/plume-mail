# AI Bilingual Compose Table Architect & Multilingual Localizer Studio

## Background & Problem
`ComposeTableStudioSheetView` currently lets writers paste TSV/CSV/Markdown or pick static starter templates and edit cells manually. Cross-border professionals routinely need to:
1. Turn unstructured bullet notes, pricing thoughts, or natural-language prompts (e.g., vendor comparisons, milestone schedules, budget breakdowns) into clean, properly aligned email tables.
2. Localize a drafted pricing, timeline, or status table into a recipient's language (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`)—or produce **Bilingual Dual-Header** tables (`Item / 项目`, `Unit Price / 单价`)—without corrupting numbers, currencies, percentages, dates, or SKUs.
3. Append a concise bilingual executive takeaway callout directly beneath the inserted Markdown table.

## Goals
1. **Natural-Language / Prose → Table Architect (Responses API + SQLite Cache)**:
   - Collapsible `ComposeTableAiArchitectDrawerView` inside `ComposeTableStudioSheetView` with prompt presets (e.g., Vendor Quote Comparison, Project Milestone Tracker, Executive KPI Summary, Incident Action Matrix) plus free-text instruction / messy-notes input.
   - Calls Plume's real AI backend (`store.client.aiDraftReply` anchored to an active/recent mailbox message ID, with graceful `store.client.aiTranslateText` fallback when the mailbox has no anchor messages) using strict JSON output and FNV-1a SQLite KV cache (`compose_table_ai:<hash>:<lang>:<mode>`).
   - Displays a preview of the synthesized `ComposeTableDocument` (headers, rows, numeric alignments, optional totals row, and bilingual executive takeaway) with one-click **Apply to Grid** or **Append Rows**.
2. **Multilingual Table Localizer & Bilingual Dual-Header Studio (`ComposeTableAiLocalizerSheetView`)**:
   - Localizes headers and non-numeric text cells into any `TranslationTargetLanguage` (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), supporting three layout modes:
     - `Target Language Only`: translates headers and descriptive cells cleanly.
     - `Bilingual Dual-Header`: formats headers as `Source / Translated` while translating text cells.
     - `Bilingual Dual-Cell`: renders concise `Source / Translated` pairs for text cells while keeping numeric/currency/date cells single-value.
   - Uses `[SEG N]` marker-based batching (`aiTranslateText` / `aiDraftReply`) with automatic glossary injection (when custom glossary terms exist in `TranslationGlossaryStore` or engine rules) and SQLite KV cache (`compose_table_loc:<hash>:<target>:<layout>`).
   - **Numeric & Entity Integrity Guard**: deterministically extracts all numeric literals, currencies (`$`, `€`, `£`, `¥`, `USD`, `CNY`, `EUR`), percentages, ISO dates, and SKU/ticket tokens from source cells and verifies 100% preservation in the localized table, flagging any drift with inline warnings before the user applies or inserts into Compose.
   - **Optional Executive Takeaway Callout**: generates a 1–2 sentence localized or bilingual takeaway summary that can be inserted together with the Markdown table via `onInsertMarkdown`.
3. **Offline `--demo` & AI-Disabled Grace**:
   - In `--demo` mode, provides rich realistic EN/ZH-Hans (and sample JA/DE/FR/KO/ES) offline synthesis and localization fixtures with zero network dependency.
   - Outside `--demo` when cloud AI is disabled, offers deterministic heuristic structuring/fallback plus an inline Settings → AI CTA without dead buttons.

## Architecture & Module Boundaries
- **`PlumeComposeKit` (Pure Swift, `public`, `Sendable`)**:
  - `ComposeTableAiModels.swift`: `ComposeTableAiMode`, `ComposeTableLocalizationLayout`, `ComposeTableAiPreset`, `ComposeTableIntegrityCheck`, `ComposeTableAiSynthesisResult`, `ComposeTableAiLocalizationResult`, `ComposeTableAiCachedEnvelope`.
  - `ComposeTableAiEngine.swift`: FNV-1a cache key builder, prompt builders (Synthesis JSON & `[SEG N]` Localization + Takeaway), resilient JSON/fence parser, `[SEG N]` encoder/decoder, deterministic `verifyNumericAndEntityIntegrity(source:localized:)`, bilingual dual-header/dual-cell merger, Markdown+takeaway composer, heuristic prose-to-table parser, and `--demo` fixtures.
  - `ComposeTableAiL10n.swift`: Complete `en` and `zh-Hans` localized strings with 100% key parity.
- **`PlumeComposeUI` (SwiftUI, `package`)**:
  - `ComposeTableStudioSheetView.swift`: Minimal additions—add optional `package let store: AppStore?` (default `nil` for full backwards compatibility), header toggle button for **AI Architect** and **Localize Table**, and drawer/sheet presentation hooks. Keep well under 800 lines.
  - `ComposeTableStudioSheetView+AiArchitect.swift`: State orchestration, cache read/write (`store.client.getTranslationCache` / `setTranslationCache`), live Responses API calls, `--demo` branch, apply-to-grid and insert-with-takeaway handlers.
  - `ComposeTableAiArchitectDrawerView.swift`: Compact Atelier drawer for prompt/notes input, quick presets, target language picker, generated table preview, integrity badge, and Apply/Append actions.
  - `ComposeTableAiLocalizerSheetView.swift`: Dedicated modal sheet (`760×540`) with source vs localized side-by-side preview, layout selector (`Target Only` / `Dual-Header` / `Dual-Cell`), Numeric Integrity Guard status banner, editable bilingual takeaway callout, and Apply / Insert into Email actions.
- **`PlumeApp`**:
  - `ComposeWindowView.swift`: Pass `store: store` into `ComposeTableStudioSheetView(...)` (1-line wiring change; stays well under 800 lines).

## Constraints & Redlines
- Zero third-party Swift packages; pure SwiftUI + Foundation.
- Every `.swift` file ≤ 800 lines.
- No hardcoded API keys or secrets.
- Full EN & ZH-Hans parity, Light/Dark Atelier theme compliance (`@Environment(\.plumePalette)`), and `accessibilityReduceMotion` respect via `PlumeMotion`.
