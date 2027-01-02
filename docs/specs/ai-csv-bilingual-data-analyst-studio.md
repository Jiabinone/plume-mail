# Spec: CSV/TSV Bilingual AI Data Analyst & Natural-Language Q&A Studio

## 1. Problem & Opportunity
Cross-border professionals frequently receive CSV/TSV email attachments (vendor quotes, quarterly P&L sheets, logistics manifests, SaaS billing exports, multi-currency expense tables) written in a foreign language. Today `CsvDataExplorerSheetView` provides safe grid preview, column profiling, and OWASP formula-injection auditing, but users must still manually translate foreign column headers, scan hundreds of rows for anomalies/totals, and craft summaries for replies.

This feature adds a native **AI Data Analyst** fourth tab and **Inline Bilingual Column Headers** inside `CsvDataExplorerSheetView`, backed by real `Responses API (/responses)` calls (`ai.draft_reply` for grounded structured analysis/Q&A, `ai.translate_text` with `[SEG N]` preservation for header translation) and persistent SQLite KV caching (`translation.cache_get` / `translation.cache_set`), plus deterministic `--demo` offline fixtures.

## 2. User Experience & Functional Scope

### 2.1 AI Analyst Tab (`CsvExplorerTab.aiAnalyst`)
Mounted as the 4th segmented tab in `CsvDataExplorerSheetView` alongside Data Grid, Column Profile, and Formula Audit:
1. **Controls Bar**:
   - Output language selector (`CsvAiLanguageOption`: `zh-CN`, `en`, `ja`, `ko`, `de`, `fr`, `es`, defaulting to user's `store.settings.ai.targetLanguage` or UI locale).
   - **Analyze Dataset** / **Re-analyze** button (with cache badge when loaded from SQLite cache).
   - **Translate Headers** button + **"Bilingual Grid Headers"** toggle that displays translated column titles underneath original headers inside the Data Grid tab (`Original / 译名`).
   - **Copy Bilingual Brief** button copying a clean Markdown executive brief for pasting directly into an email reply.
2. **Executive Insight & Anomaly Scan Card**:
   - 2–3 sentence executive summary of what the dataset represents and its headline takeaway.
   - **Key Insights** (3–6 structured items with title, metric/value badge, and concise explanation).
   - **Anomalies & Data Quality Flags** (severity badge: `info` / `caution` / `high`, description, and optional `rowIndex` chip — clicking a row chip switches `activeTab` to `.dataGrid`, highlights `highlightedRowIndex`, and scrolls to `scrollTargetRowIndex`).
   - **Recommended Next Actions** (1–3 actionable follow-ups for replying to the sender).
3. **Bilingual Schema Translation Card**:
   - Displays each CSV column header side-by-side (`#`, Original Header, Inferred Type, Translated Header, Sample Value / Note) using `[SEG N]` marker encoding via `store.client.aiTranslateText`.
   - Persists header translations in SQLite cache (`csv_ai_headers:<itemId>:<lang>:<fingerprint>`).
4. **Natural-Language Data Q&A ("Ask this CSV")**:
   - Quick-prompt suggestion chips (e.g., "Summarize totals & highest values", "Check anomalies or missing cells", "Translate key findings for a reply").
   - Multi-turn Q&A input box; answers include cited `rowIndices` (clickable pills that jump directly to the Data Grid row) and a one-click Copy Answer button.

### 2.2 Inline Bilingual Column Headers in Data Grid
- When translated headers exist and `showBilingualHeaders` is enabled, each column header cell in `dataGridTab` renders the original header on line 1 and the translated header subtitle on line 2 (in `palette.accentAi` / compact timestamp font, truncated cleanly).

### 2.3 Real AI Execution & `--demo` Mode
- **Live AI (`store.settings.ai.enabled == true`)**:
  - **Executive Brief & Anomaly Scan**: Calls `store.client.aiDraftReply(messageId: item.messageId, instruction: ..., outputLanguage: lang)` with a token-budgeted grounded dataset digest (filename, delimiter, row/column counts, per-column `CsvColumnProfile` stats, formula-injection finding summary, and up to 28 representative sample rows capped at 6,000 chars) requesting strict JSON output; parsed with resilient code-fence stripping and fallback extraction.
  - **Bilingual Column Headers**: Encodes headers with `[SEG 0]`, `[SEG 1]`, ... and calls `store.client.aiTranslateText(subject: report.filename, body: segmentedBody, targetLanguage: lang)` (routes through `AiScenario::Translation` on `Responses API (/responses)`).
  - **Ask this CSV**: Calls `store.client.aiDraftReply(messageId: item.messageId, instruction: ..., outputLanguage: lang)` with the grounded digest + last 4 Q&A turns + user question, returning structured JSON `{answer, cited_rows, calculation_note}`.
  - Results for Executive Brief and Header Translation are cached via `store.client.getTranslationCache` / `setTranslationCache` (skipping demo-flagged cache entries when live AI is enabled).
- **Demo Mode (`store.isDemoMode || store.launchDemoMode` when live AI disabled)**:
  - Deterministic, dataset-aware offline analysis computed directly from `CsvExplorationReport` stats (column sums/averages, formula findings, currency/numeric columns, localized EN/ZH-Hans insights, bilingual header translations for common business/demo CSV headers, and interactive Q&A answers referencing real row indices).
- **AI Disabled (non-demo)**:
  - Clean empty-state card with an **"Open AI Settings"** button (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## 3. Architecture & File Plan
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystModels.swift` (new): All `public` `Sendable` / `Codable` models (`CsvAiLanguageOption`, `CsvAiAnomalySeverity`, `CsvAiInsightItem`, `CsvAiAnomalyFinding`, `CsvAiHeaderTranslation`, `CsvAiBriefReport`, `CsvAiQaTurn`).
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystEngine.swift` (new): Pure Swift dataset digest builder, prompt builders, resilient JSON + `[SEG N]` parsers, cache key/fingerprint helpers, Markdown export formatter, and deterministic `--demo` generator.
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystL10n.swift` (new): Complete EN and ZH-Hans localization tables with strict key parity.
- `apple/Sources/PlumeAttachmentsKit/CsvDataExplorerModels.swift` (edit): Add `case aiAnalyst = "ai_analyst"` to `CsvExplorerTab`.
- `apple/Sources/PlumeAttachmentsKit/CsvDataExplorerL10n.swift` (edit): Add `csv_explorer.tab.ai_analyst` EN/ZH strings.
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView+Exports.swift` (new): Extract `exportDelimitedOrJson` and `copyMarkdownTable` from `CsvDataExplorerSheetView.swift` so the main sheet stays well under the 800-line redline (~740 lines).
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView+AiAnalyst.swift` (new): Complete AI Analyst tab UI, state orchestration, SQLite cache read/write, row-jump helper, and bilingual header renderer.
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView.swift` (edit): Wire `.aiAnalyst` tab, AI state properties (`internal`), bilingual header subtitle inside `dataGridTab`, and remove extracted export methods.

## 4. Constraints & Non-Goals
- Zero third-party Swift dependencies.
- Keep every modified and new `.swift` file strictly ≤ 800 lines.
- Do not modify Rust daemon or `PlumeApp` / `PlumeAppCore` / `PlumeModels` files.
- Never write real API keys in code or documentation.
