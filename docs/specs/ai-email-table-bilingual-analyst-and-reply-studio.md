# Email Table AI Bilingual Translator, Executive Analyst & Cross-Language Inquiry Studio

## 1. Background & Problem
Cross-border business emails frequently embed structured HTML or Markdown tables—vendor pricing quotes, SaaS tier matrices, shipping manifests, SLA schedules, quarterly KPIs, and approval sign-off grids—in foreign languages (English, Japanese, German, Simplified Chinese, etc.).

`EmailTableExtractorSheetView` currently parses, filters, sorts, computes numeric stats, and exports extracted tables as CSV/TSV/Markdown/JSON, but stops short of AI intelligence and bilingual translation:
- Users cannot translate foreign headers and descriptive cells inline while guaranteeing that numbers, currencies, dates, percentages, and SKUs remain untouched.
- Users must manually scan large tables to spot hidden surcharges, unit mismatches, missing cells, or best-value tiers, and cannot ask natural-language questions against the extracted table.
- Following up with the sender about a flagged row or pricing discrepancy requires switching out of the table inspector, manually transcribing numbers, translating the inquiry, and risking factual drift.

## 2. Goals & Non-Goals
### Goals
1. **Glossary-Aware Bilingual Table Translation with Numeric Shield**:
   - Batch-translate table headers and non-numeric text cells into any `TranslationTargetLanguage` using `[SEG N]` markers via `store.client.aiTranslateText`, honoring `TranslationGlossaryStore.shared.enabledEntries`.
   - Skip pure numeric/currency/percent/date/placeholder cells from translation (saving tokens and guaranteeing zero numeric mutation), and run inline token verification on translated text cells.
   - Support 3 live display modes in the data grid: **Original**, **Translated**, and **Bilingual Stacked** (translated text on top, muted original beneath), plus **Copy Bilingual Markdown** and **Export Translated CSV**.
   - Persist translations in SQLite via `translation.cache_get` / `translation.cache_set` (`tbl_ai_trans:<fnv1a>:<lang>:<glossaryFingerprint>`, 24h TTL).
2. **Collapsible AI Table Executive Analyst & Anomaly Radar Drawer**:
   - Expand `EmailTableExtractorSheetView` smoothly (`780 → 1060` width) with a trailing AI Analyst drawer toggled from the header bar.
   - Run Responses API structured JSON analysis via `store.client.aiDraftReply` (anchored to `messageId ?? store.messages.first?.id`, with graceful `aiTranslateText` + deterministic local fallback when empty) cached under `tbl_ai_brief:<fnv1a>:<lang>` (24h TTL).
   - Output: bilingual executive headline & summary, key computed takeaways with clickable row citations (`rowIndex` highlights and scrolls/focuses the row in the grid), and anomaly/risk findings (`high` / `medium` / `low` severity, e.g., hidden fee, outlier price jump, missing cell, currency/unit mismatch) with multi-select checkboxes for follow-up.
3. **Interactive Natural-Language Table Q&A**:
   - Inside the Analyst drawer's **Q&A** tab, let users ask free-form questions in Chinese or English plus 3 one-click starter chips (*Compare options & best value*, *Spot hidden fees or missing cells*, *Summarize deadlines & owners*), returning concise answers citing exact row numbers and values.
4. **Cross-Language Clarification & Negotiation Inquiry Studio**:
   - Dedicated modal sheet (`EmailTableAiInquirySheetView`) pre-populated with user-selected anomalies or highlighted table rows.
   - Supports 4 intents (*Clarify Pricing / Anomaly*, *Request Revision / Discount*, *Confirm & Approve*, *Ask Missing Cell Details*), 3 tones (*Diplomatic*, *Direct*, *Executive*), and auto-detected or selectable recipient language.
   - Generates target-language subject + body alongside an automatic **Back-Translation** in the user's UI language, verified by a **Cell & Numeric Fact Guard** that checks every referenced currency amount, percentage, date, and row identifier against the source table before one-click **Open in Compose** handoff.
5. **100% `--demo` Offline Fidelity & EN/ZH-Hans Parity**:
   - Deterministic, high-craft offline demo datasets in both EN and ZH-Hans for translation, executive brief, anomaly radar, Q&A answers, and bilingual inquiry drafts.

### Non-Goals
- No Rust daemon RPC changes or SQLite schema migrations (reuses `ai.draft_reply`, `ai.translate_text`, `translation.cache_get`, `translation.cache_set`).
- No third-party Swift packages.

## 3. Architecture & File Layout
- **Pure Domain Logic (`PlumeReaderKit`)**:
  - `EmailTableAiModels.swift`: `EmailTableAiDisplayMode`, `EmailTableAiDrawerTab`, `EmailTableAiSeverity`, `EmailTableTranslationResult`, `EmailTableAiTakeaway`, `EmailTableAiAnomaly`, `EmailTableAiBrief`, `EmailTableAiQaTurn`, `EmailTableAiInquiryIntent`, `EmailTableAiInquiryTone`, `EmailTableAiFactGuardResult`, `EmailTableAiInquiryDraft`, `EmailTableAiCacheEnvelope`.
  - `EmailTableAiEngine.swift`:
    - FNV-1a 64-bit deterministic fingerprint of table headers + rows + subject for cache keys (`tbl_ai_trans:...`, `tbl_ai_brief:...`).
    - Cell translatability classifier (skips pure numbers/currencies/percents/dates/empty/placeholders; caps batch segments cleanly at e.g. 90 unique strings to stay fast and bounded).
    - `[SEG N]` batch prompt builder & resilient parser + Glossary directive builder + Bilingual Markdown & Translated CSV exporters.
    - Compact table digest builder (respecting token budget), Responses API JSON prompt & resilient fenced/prose JSON recovery parser for `EmailTableAiBrief`, Q&A prompt builder, and Inquiry prompt builder.
    - `verifyCellFactGuard(draftBody:referencedRows:table:)`: extracts amounts, percentages, dates, and key row labels from referenced rows and verifies verbatim preservation (with comma/whitespace normalization).
    - Deterministic local heuristic analyzer + offline `--demo` generator for EN and ZH-Hans.
  - `EmailTableAiL10n.swift`: Complete EN & ZH-Hans bilingual dictionary (100% key parity) with `string(_:localeCode:)` and `format(_:localeCode:_:)`.
- **Native SwiftUI Layer (`PlumeReaderUI`)**:
  - `EmailTableExtractorSheetView.swift`: Add optional backward-compatible init parameters (`store: AppStore? = nil`, `messageId: String? = nil`, `senderName: String? = nil`, `senderEmail: String? = nil`), minimal `@State` properties, header AI Analyst toggle + Display Mode switcher pill, inline translated/bilingual cell rendering + anomaly row highlight ring, trailing drawer mount, and `.sheet` mount for `EmailTableAiInquirySheetView`. Keep file strictly `<= 780` lines.
  - `EmailTableExtractorSheetView+AiAnalyst.swift`: All AI orchestration (`runAiTableTranslation`, `runAiTableBrief`, `runAiTableQuestion`, cache read/write with `skipDemoEntries`, table-switch reset, glossary integration, bilingual Markdown / translated CSV export helpers, Compose handoff).
  - `EmailTableAiAnalystDrawerView.swift`: 310pt trailing Atelier drawer with segmented tabs (**Insights**, **Bilingual**, **Q&A**), target language picker, cache badge + Refresh button, clickable row takeaways, selectable anomaly cards, Q&A starter chips + chat input, and bottom CTA (*Draft Cross-Language Inquiry*).
  - `EmailTableAiInquirySheetView.swift`: 760×560 modal sheet with selected row/anomaly chips, intent/tone/language controls, live editable target-language Subject & Body, side-by-side Back-Translation verification card, Cell & Numeric Fact Guard pill strip, Copy & **Open in Compose** handoff, and AI-disabled CTA to Settings → AI.
- **Host Integration (`PlumeApp`)**:
  - `MessageDetailView+TableExtractor.swift`: Pass `store: store`, `messageId: detail.summary.id`, `senderName: detail.summary.senderName`, `senderEmail: detail.summary.senderEmail` into `EmailTableExtractorSheetView`.

## 4. Visual & Interaction Polish
- Native Atelier styling (`plumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumeMotion.snappy`, `accessibilityReduceMotion`).
- When AI is disabled outside `--demo`, show clear inline guidance with a direct button to open Settings → AI while still allowing deterministic local table stats & heuristic anomaly checks.
- Clicking any takeaway or anomaly row citation highlights the corresponding row in the left table grid with a subtle accent border.
