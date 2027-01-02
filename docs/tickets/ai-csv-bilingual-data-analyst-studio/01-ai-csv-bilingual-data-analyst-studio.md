# Ticket: ai-csv-bilingual-data-analyst-studio-01

## Goal
Upgrade `CsvDataExplorerSheetView` with a native **CSV/TSV Bilingual AI Data Analyst & Natural-Language Q&A Studio** (`PlumeAttachmentsKit` + `PlumeAttachmentsUI`) supporting grounded executive insight/anomaly scanning, `[SEG N]` bilingual column header translation (with inline Data Grid subtitles), clickable row-jump citations, SQLite cache persistence, and multi-turn "Ask this CSV" Q&A.

## Spec Reference
- `docs/specs/ai-csv-bilingual-data-analyst-studio.md`

## Owned Paths (Strictly Stay Within These Paths)
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystModels.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystEngine.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystL10n.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/CsvDataExplorerModels.swift` (modify)
- `apple/Sources/PlumeAttachmentsKit/CsvDataExplorerL10n.swift` (modify)
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView.swift` (modify)
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView+Exports.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView+AiAnalyst.swift` (new)

## Zero-Compile Fast Dev Mode Contract (STRICT)
- **DO NOT write unit tests.**
- **DO NOT run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.**
- Compilation, line-count redline enforcement, and live UI/AI QA are batched in the scheduled verification round.
- Carefully self-review all Swift 6 types, `Sendable` conformances, `public`/`package`/`internal` access control, imports, `PlumePalette`/`PlumeTypography`/`PlumeMetrics` symbols, and keep EVERY `.swift` file strictly **≤ 800 lines**.

## Implementation Checklist

1. **Models (`PlumeAttachmentsKit/CsvAiAnalystModels.swift` & `CsvDataExplorerModels.swift`)**
   - Add `case aiAnalyst = "ai_analyst"` to `CsvExplorerTab` in `CsvDataExplorerModels.swift`.
   - Define `public` `Sendable` `Codable` models in `CsvAiAnalystModels.swift`:
     - `CsvAiLanguageOption` (`zhCN = "zh-CN"`, `en = "en"`, `ja = "ja"`, `ko = "ko"`, `de = "de"`, `fr = "fr"`, `es = "es"`), with `defaultFor(settingsTarget:localeCode:)` and localized display label helper.
     - `CsvAiAnomalySeverity` (`info`, `caution`, `high`).
     - `CsvAiInsightItem` (`id`, `title`, `metric`, `detail`).
     - `CsvAiAnomalyFinding` (`id`, `severity`, `title`, `detail`, `rowIndex: Int?` — 0-based data row index matching `CsvExplorationReport.rows`).
     - `CsvAiHeaderTranslation` (`columnIndex: Int`, `originalHeader: String`, `translatedHeader: String`, `inferredType: CsvColumnType`).
     - `CsvAiBriefReport` (`summary`, `insights: [CsvAiInsightItem]`, `anomalies: [CsvAiAnomalyFinding]`, `nextActions: [String]`, `outputLanguage: String`, `isDemoFallback: Bool`, `generatedAt: Date`).
     - `CsvAiQaTurn` (`id`, `question`, `answer`, `citedRows: [Int]`, `calculationNote: String?`, `isDemoFallback: Bool`).

2. **Engine (`PlumeAttachmentsKit/CsvAiAnalystEngine.swift`)**
   - `datasetFingerprint(report: CsvExplorationReport) -> String`: stable lightweight FNV-1a / hex digest of filename + rowCount + columnCount + headers + first 5 rows for cache busting on delimiter re-parse.
   - `briefCacheKey(itemId:language:fingerprint:)` (`csv_ai_brief:...`) and `headersCacheKey(itemId:language:fingerprint:)` (`csv_ai_headers:...`), plus JSON encode/decode helpers.
   - `buildGroundedDigest(report: CsvExplorationReport, maxRows: Int = 28, maxChars: Int = 6000) -> String`: formats metadata, per-column stats (`CsvColumnProfile`), formula findings count, and bounded sample rows with 1-based row numbers (`Row 1`, `Row 2`, ...).
   - `buildExecutiveBriefInstruction(report:outputLanguage:) -> String` & `parseBriefResponse(_ raw: String, outputLanguage: String, report: CsvExplorationReport) -> CsvAiBriefReport`: resilient JSON parser stripping markdown code fences, mapping 1-based row numbers from AI safely into 0-based `rowIndex` clamped within `0..<report.rowCount`, with clean prose fallback if model returns non-JSON.
   - `buildHeaderSegmentationBody(headers: [String]) -> String` & `parseHeaderTranslations(_ translatedBody: String, report: CsvExplorationReport) -> [CsvAiHeaderTranslation]`: encodes `[SEG N]\n<header>` for `store.client.aiTranslateText` and parses `[SEG N]` markers back reliably.
   - `buildAskInstruction(report:question:history:outputLanguage:) -> String` & `parseAskResponse(_ raw: String, question: String, maxRowCount: Int) -> CsvAiQaTurn`.
   - `formatBilingualBriefMarkdown(report:brief:headerTranslations:localeCode:) -> String` for clipboard copy.
   - Deterministic `--demo` generators: `demoBrief(report:outputLanguage:)`, `demoHeaderTranslations(report:outputLanguage:)`, `demoAskAnswer(report:question:outputLanguage:)` using real numbers/columns/formula findings from `report` with bilingual EN/ZH support.

3. **Localization (`CsvAiAnalystL10n.swift` & `CsvDataExplorerL10n.swift`)**
   - Add `"csv_explorer.tab.ai_analyst"` to both `en` and `zhHans` in `CsvDataExplorerL10n.swift`.
   - Create `CsvAiAnalystL10n.swift` with 100% EN and ZH-Hans key parity for all tab controls, cards, quick-question chips, badges, empty states, toasts, and error messages.

4. **UI & Line-Count Hygiene (`CsvDataExplorerSheetView.swift`, `+Exports.swift`, `+AiAnalyst.swift`)**
   - Move `exportDelimitedOrJson(_:)` and `copyMarkdownTable()` into `CsvDataExplorerSheetView+Exports.swift` (changing only the minimal needed properties in `CsvDataExplorerSheetView.swift` from `private` to `internal` so extensions compile cleanly). Keep `CsvDataExplorerSheetView.swift` strictly **≤ 770 lines**.
   - In `CsvDataExplorerSheetView.swift`:
     - Add `@Environment(\.openSettings) var openSettings` and compact AI state (`aiLanguage`, `aiBrief`, `aiBriefFromCache`, `isLoadingAiBrief`, `aiBriefError`, `headerTranslations`, `isTranslatingHeaders`, `showBilingualHeaders`, `aiQaTurns`, `aiQuestionInput`, `isAskingAi`, `aiAskError`).
     - Render `.aiAnalyst` in `tabAndControlsBar` (with `sparkles` icon) and `switch activeTab`.
     - In `dataGridTab` column header cells, when `showBilingualHeaders` is true and a translation exists for `colIdx` (and differs from the original header), show the translated header as a compact second line in `palette.accentAi`.
   - In `CsvDataExplorerSheetView+AiAnalyst.swift`:
     - Implement the complete AI Analyst workspace (Controls strip, Executive Insight & Anomaly card with clickable `Row N` jump pills that set `activeTab = .dataGrid`, `highlightedRowIndex = row`, `scrollTargetRowIndex = row`, Bilingual Schema Translation grid, and Multi-turn "Ask this CSV" Q&A panel with 3 quick-prompt chips).
     - Wire real Responses API calls (`store.client.aiDraftReply` and `store.client.aiTranslateText`), SQLite cache (`getTranslationCache`/`setTranslationCache`), `--demo` fallback, and AI-disabled empty state with "Open AI Settings" action.

## Acceptance Criteria (Verified in Scheduled Verification Round)
- Clean compilation across `PlumeAttachmentsKit`, `PlumeAttachmentsUI`, and `PlumeApp`.
- Every touched/created file ≤ 800 lines; 100% EN/ZH L10n key parity.
- In `--demo` mode (`--lang en` and `--lang zh-Hans`, Light/Dark), opening Attachments Hub -> CSV attachment -> Data Explorer -> AI Analyst tab shows instant demo insights, clickable anomaly row jumps, bilingual column headers reflected in Data Grid, and interactive CSV Q&A.
- With real Responses API configured, Analyze Dataset, Translate Headers, and Ask this CSV invoke live endpoints and cache results in SQLite.
