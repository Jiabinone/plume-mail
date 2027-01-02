# Deep AI Structured Extraction Studio: Commitments, Deadlines, Costs, Contract Clauses & Tracking Numbers

## 1. Problem & Goal
Plume Mail currently has regex-only extraction for 3 rigid templates (`StructuredEntityExtractor` for basic bills/parcels/flights) and flat `ai.extract_todos` strings. Real-world multilingual business emails (vendor quotes, legal agreements, project schedules, international logistics, invoice negotiations) contain nuanced commitments, hard deadlines, multi-currency costs, risky contract clauses, and reference/tracking IDs buried in prose across English, Chinese, Japanese, or European languages.

This feature adds a one-click **Deep AI Structured Extraction Studio** directly into the Reader AI workflow that uses the real Responses API backend (`store.client.aiDraftReply` with strict structured JSON prompt) plus SQLite persistence (`translation.cache_get`/`set`) to extract, translate, verify, and act upon 5 structured fact dimensions.

## 2. Capabilities & Data Model

### 2.1 Five Structured Fact Dimensions (`PlumeReaderKit/AiStructuredFactsModels.swift`)
`AiStructuredFactsReport` (Codable, Sendable, Equatable):
- `messageId: String`, `outputLanguage: String`, `sourceLanguage: String`, `executiveBrief: String`, `generatedAtTs: Int64`, `isDemoFallback: Bool`
- `commitments: [AiCommitmentItem]` — `id`, `owner`, `counterparty`, `summary`, `status` (`pending` / `confirmed` / `atRisk`), `dueHint`, `sourceQuote`
- `deadlines: [AiDeadlineItem]` — `id`, `title`, `dateText`, `isoDateHint`, `urgency` (`high` / `medium` / `low`), `owner`, `sourceQuote`
- `costs: [AiCostFactItem]` — `id`, `label`, `amountDisplay`, `currency`, `category` (`invoice` / `quote` / `budget` / `fee` / `refund`), `dueHint`, `sourceQuote`
- `contractClauses: [AiContractClauseItem]` — `id`, `title`, `clauseType` (`renewal` / `liability` / `payment` / `termination` / `confidentiality` / `sla` / `other`), `severity` (`high` / `medium` / `low`), `plainExplanation`, `sourceQuote`
- `trackingIdentifiers: [AiTrackingIdentifierItem]` — `id`, `kind` (`parcel` / `order` / `contract` / `ticket` / `invoice` / `reference`), `code`, `carrierOrSystem`, `statusHint`, `sourceQuote`

### 2.2 Prompt Engine, Resilient Parser & SQLite Cache (`PlumeReaderKit/AiStructuredFactsEngine.swift`)
- Strict JSON-only instruction builder tailored for Responses API (`deepseek-v4.1-flash` and OpenAI-compatible models) that requests output strictly in the user's selected output language while preserving verbatim `source_quote` snippets from the original email for traceability.
- Resilient JSON decoder that strips markdown code fences, extracts the outermost `{ ... }` JSON object if preamble/epilogue text is present, and gracefully defaults missing arrays/fields without failing the whole report.
- Deterministic SQLite cache key: `ai_facts:<messageId>:<normalizedOutputLang>` persisted via `store.client.getTranslationCache` / `store.client.setTranslationCache`.
- Rich Markdown export (`exportMarkdownBrief(report:subject:sender:localeCode:)`) producing a clean, bilingual-ready structured brief for Notion/Obsidian/Slack sharing.
- Deterministic `--demo` offline fixture generator analyzing actual message subject/body keywords so every demo email (and EN/ZH/JA sample messages) produces rich, realistic structured facts even when AI is disabled.

### 2.3 Controller & Native macOS UI (`PlumeReaderUI` + `MessageDetailView+AI.swift`)
- `AiStructuredFactsController` (`@MainActor @Observable`, `static let shared` singleton in `PlumeReaderUI/Views/AiStructuredFactsController.swift`):
  - Holds per-message cached `reportsByMessageId`, `loadingMessageIds`, `errorsByMessageId`, `expandedMessageIds`, and `activeSheetMessageId`.
  - `loadCachedIfAvailable(for:store:)` checks SQLite cache silently when opening a message.
  - `extract(detail:store:forceRefresh:)` runs live AI via `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` when `store.settings.ai.enabled` is true, or falls back cleanly to demo engine in `--demo` mode (and surfaces actionable settings prompt if AI is disabled outside demo).
- `AiStructuredFactsCardView`:
  - Compact, collapsible Atelier glass card rendered inside `MessageDetailView+AI.swift`'s AI result area whenever a report exists, is loading, or errored.
  - Displays 5 color-coded category count pills (Commitments / Deadlines / Costs / Clauses / Tracking), concise executive brief, top 3 high-priority items inline with 1-click Copy / Add to Action Tasks, Re-extract button, and **"Open Full Extraction Studio"** button.
- `AiStructuredFactsSheetView` (780×580 Studio Sheet):
  - Header with email subject, detected source language -> output language badge, Re-extract button, Copy Markdown Brief button.
  - Filter tabs (`All` + 5 dimensions with live counts) + search filter.
  - Rich cards per dimension with verbatim `sourceQuote` toggleable evidence strip, contract risk severity badge, 1-click **Add to Action Tasks** (via callback closure wired in `MessageDetailView+AI.swift` to `activeActionTasksStore().addTask(...)`), 1-click **Snooze Until Deadline** (parsed from `isoDateHint` or tomorrow 9:00 AM fallback via `store.snoozeMessage`), and 1-click **Copy Value** (`store.copyWithToast`).
- `MessageDetailView+AI.swift` (currently 700 lines — keep additions ≤ 45 lines so it stays ≤ 750 lines):
  - Add compact `"Facts"` / `"结构化"` pill button inside `aiAnalysisButtons(compact:)` right beside Summarize & Todos.
  - Render `AiStructuredFactsCardView` inside `aiResultCard(_:)` (and include structured facts presence in `shouldShowAiResultCard` or render cleanly when active), plus `.sheet` presenting `AiStructuredFactsSheetView` wired to `activeActionTasksStore().addTask(...)` and `store.snoozeMessage(...)`.

## 3. Redlines & Constraints
- Respect `Package.swift` module boundaries: `PlumeReaderUI` must NOT import `PlumeProductivityKit`; pass action-task creation as a closure from `MessageDetailView+AI.swift`.
- Zero third-party Swift packages; all files strictly ≤ 800 lines; 100% EN/ZH symmetric copy in `AiStructuredFactsL10n.swift`.
- Fast development mode: do NOT write or run unit tests; validate with `check-file-lines.sh` and fast Swift compilation.
