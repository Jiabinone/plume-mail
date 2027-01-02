# Ticket: Email Table AI Bilingual Translator, Executive Analyst & Cross-Language Inquiry Studio

- **Ticket ID**: `ai-email-table-bilingual-analyst-and-reply-studio-01`
- **Spec**: `docs/specs/ai-email-table-bilingual-analyst-and-reply-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Owned Paths (Strict — Do Not Touch Files Outside This List)
- `apple/Sources/PlumeReaderKit/EmailTableAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailTableAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailTableAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailTableExtractorSheetView.swift` (modify — keep strictly `<= 780` lines)
- `apple/Sources/PlumeReaderUI/Views/EmailTableExtractorSheetView+AiAnalyst.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailTableAiAnalystDrawerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailTableAiInquirySheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+TableExtractor.swift` (modify)

## Fast Zero-Compile Delivery Rules (Mandatory)
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`！**
- 编译、测试、行数红线检查与实景 UI/AI 验收统一延迟到每 3 轮的集中验收轮。
- 请专注交付**零语法错误、Swift 6 严格并发安全（`Sendable` / `@MainActor`）、完整功能、无占位 stub** 的生产代码；用 `wc -l` 确认每个生产文件 `<= 800` 行，并静态核对 EN / ZH-Hans L10n 字典键 100% 一致。
- 严禁写入任何真实 API Key 或外部依赖。

## Implementation Steps

### Step 1: Domain Models, Pure Engine & L10n (`PlumeReaderKit`)
1. Inspect `EmailTableExtractor.swift`, `EmailTableExporter.swift`, `PlumeModels/TranslationSupport.swift`, and `PlumeModels/TranslationGlossaryModels.swift` to match exact public APIs (`ExtractedEmailTable`, `EmailTableColumn`, `TranslationTargetLanguage`, `TranslationGlossaryEntry`).
2. Create `EmailTableAiModels.swift` (`public` + `Sendable` + `Codable` where cached):
   - `EmailTableAiDisplayMode`: `.original`, `.translated`, `.bilingual`
   - `EmailTableAiDrawerTab`: `.insights`, `.bilingual`, `.qa`
   - `EmailTableAiSeverity`: `.high`, `.medium`, `.low`
   - `EmailTableTranslationResult`: `targetLanguage`, `translatedHeaders: [String]`, `translatedRows: [[String]]`, `skippedNumericCount: Int`, `glossaryTermsApplied: Int`, `generatedAt: Date`, `fromCache: Bool`
   - `EmailTableAiTakeaway`: `id`, `title`, `detail`, `citedRowIndex: Int?`, `metricHighlight: String?`
   - `EmailTableAiAnomaly`: `id`, `title`, `detail`, `severity: EmailTableAiSeverity`, `rowIndex: Int?`, `columnIndex: Int?`, `quotedValue: String?`
   - `EmailTableAiBrief`: `headline`, `summary`, `recommendedAction`, `detectedSourceLanguage`, `takeaways: [EmailTableAiTakeaway]`, `anomalies: [EmailTableAiAnomaly]`, `generatedAt: Date`, `fromCache: Bool`
   - `EmailTableAiQaTurn`: `id`, `question`, `answer`, `citedRows: [Int]`, `createdAt: Date`
   - `EmailTableAiInquiryIntent`: `.clarifyPricing`, `.requestRevision`, `.confirmApprove`, `.askMissingDetails`
   - `EmailTableAiInquiryTone`: `.diplomatic`, `.direct`, `.executive`
   - `EmailTableAiFactGuardItem` & `EmailTableAiFactGuardResult` (`verifiedTokens`, `missingTokens`, `isAllVerified`)
   - `EmailTableAiInquiryDraft`: `targetLanguage`, `recipientEmail`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `factGuard: EmailTableAiFactGuardResult`
3. Create `EmailTableAiEngine.swift`:
   - Stable FNV-1a 64-bit hash for table signature (`tbl_ai_trans:<hash>:<lang>:<glossaryFp>`, `tbl_ai_brief:<hash>:<lang>`) + JSON envelope encode/decode with 24h TTL validation.
   - `shouldTranslateCell(_ text: String, columnType: EmailTableColumnType) -> Bool`: returns `false` for empty strings, placeholders (`-`, `N/A`, `TBD`), and pure numeric/currency/percentage/date tokens so numbers are never altered or billed.
   - `[SEG N]` batch builder & tolerant parser (handles `[SEG 0]`, `[SEG 0]:`, stray whitespace, glossary instructions via `TranslationGlossaryEntry`) deduplicating repeated cell strings and capping at 90 unique segments per table.
   - `exportBilingualMarkdown(table:translation:displayMode:)` and `exportTranslatedCSV(table:translation:neutralizeFormulas:)`.
   - Compact Markdown/TSV table digest builder (max ~60 rows / 6,000 chars) + Responses API structured JSON prompts for `EmailTableAiBrief`, Q&A, and `EmailTableAiInquiryDraft`, with tolerant markdown-fence stripping and fallback decoding.
   - `verifyCellFactGuard(draftText:selectedAnomalies:selectedRowIndices:table:)`: checks currency amounts, percentages, dates, and quoted anomaly values with comma/space-normalized matching.
   - Local deterministic `heuristicBrief(table:subject:localeCode:)` (detects missing/empty cells, high variance numeric outliers using `EmailTableExtractor.allNumericStats`, mixed currency symbols) and rich offline `--demo` fixtures for EN & ZH-Hans (`demoTranslation`, `demoBrief`, `demoQaAnswer`, `demoInquiryDraft`).
4. Create `EmailTableAiL10n.swift` with 100% key parity between EN and ZH-Hans (all drawer tabs, display modes, intents, tones, Q&A starter chips, fact-guard labels, empty/disabled states, copy/export feedback).

### Step 2: Sheet Integration & AI Views (`PlumeReaderUI` + `PlumeApp`)
1. Update `EmailTableExtractorSheetView.swift` minimally (keep strictly `<= 780` lines):
   - Extend `package init` with default values:
     ```swift
     package init(
         tables: [ExtractedEmailTable],
         subject: String,
         localeCode: String,
         store: AppStore? = nil,
         messageId: String? = nil,
         senderName: String? = nil,
         senderEmail: String? = nil
     )
     ```
   - Add minimal `@State` hooks for drawer visibility (`showAiDrawer`), active drawer tab, display mode (`aiDisplayMode`), target language (`aiTargetLanguage`), translation result, brief result, Q&A history, highlighted row index (`highlightedRowIndex`), selected anomaly/row IDs, inquiry sheet visibility (`showAiInquirySheet`), and active async tasks.
   - In `headerBar`, mount `aiAnalystHeaderControls` (defined in `+AiAnalyst.swift`) with a compact AI Analyst toggle button and (when translated) a segmented Original / Translated / Bilingual pill.
   - In `dataGridArea` / header cells / data row cells, render translated/bilingual cell text via helper methods in `+AiAnalyst.swift`, highlight `highlightedRowIndex` with a soft accent tint + border, and allow toggling row selection for inquiry when the AI drawer is open.
   - Mount `aiAnalystDrawerPane(table)` beside the table area with smooth sheet width (`showAiDrawer ? 1060 : 780`) and `.sheet(isPresented: $showAiInquirySheet)` for `EmailTableAiInquirySheetView`.
   - Cancel active AI tasks in `onDisappear` and reset AI state when `selectedTableIndex` changes.
2. Create `EmailTableExtractorSheetView+AiAnalyst.swift`:
   - `runAiTableTranslation(forceRefresh:)`: checks `--demo` -> SQLite cache (`getTranslationCache`) -> live `store.client.aiTranslateText` with `[SEG N]` + glossary -> caches result (`setTranslationCache`, skipping demo entries) -> switches `aiDisplayMode` to `.bilingual` on first success.
   - `runAiTableBrief(forceRefresh:)`: checks `--demo` -> SQLite cache -> live `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLang)` with graceful fallback to `aiTranslateText` / `heuristicBrief`.
   - `runAiTableQuestion(_ question:)`: appends Q&A turn using `--demo` or live `aiDraftReply` with full table digest + prior Q&A context (last 4 turns).
   - Bilingual Markdown copy & Translated CSV export helpers + Settings → AI shortcut (`store.selectedSettingsTab = .ai; dismiss(); openSettings()`).
3. Create `EmailTableAiAnalystDrawerView.swift`:
   - Clean 310pt trailing drawer (`Insights` / `Bilingual` / `Q&A` tabs), target language menu (`TranslationTargetLanguage.allCases`), cache/demo pill + Refresh button, clickable takeaway cards (sets `highlightedRowIndex`), selectable anomaly cards with severity badges, Q&A starter chips + send bar, and bottom **Draft Cross-Language Inquiry** CTA.
4. Create `EmailTableAiInquirySheetView.swift`:
   - 760×560 sheet allowing users to pick intent, tone, recipient language (auto-inferred from table/subject), add optional custom note, generate target-language email + Back-Translation (re-verifying Fact Guard dynamically as user edits), copy bilingual draft, or click **Open in Compose** (`store.prepareNewCompose()`, populating `to`, `subject`, `body`, `suggestedTranslateLanguage`).
5. Update `apple/Sources/PlumeApp/Views/MessageDetailView+TableExtractor.swift` to pass `store: store`, `messageId: detail.summary.id`, `senderName: detail.summary.senderName`, and `senderEmail: detail.summary.senderEmail`.

## Acceptance Criteria (Static & Structural Self-Check Only)
- Every file in `owned_paths` exists, is clean Swift 6 code, and has `<= 800` lines (`wc -l`).
- Zero files modified outside `owned_paths`; zero unit tests added; zero build/test commands run.
- `EmailTableAiL10n.swift` has 100% EN / ZH-Hans key parity.
- Works seamlessly in `--demo` (EN & ZH-Hans, Light & Dark) and with live Responses API endpoints via `store.client`.
