# Ticket: Deep AI Structured Extraction & Commitments Studio (`ai-structured-extraction-and-commitments-studio-01`)

## Objective
Implement a 5-dimension **Deep AI Structured Extraction Studio** (Commitments, Deadlines, Costs/Invoices, Contract Clauses & Risks, Tracking/Reference Identifiers) accessible with one click from the Reader AI capsule, powered by the real Responses API backend (`ai.draft_reply` JSON extraction) with SQLite cache persistence, verbatim source quotes, and 1-click action-task / snooze / Markdown export workflows.

## Strict Guardrails
- **Owned paths ONLY** (do NOT edit `MessageDetailView.swift`, `AppStore.swift`, `Package.swift`, Rust crates, or any file outside `owned_paths`).
- **Module boundaries**: `PlumeReaderKit` depends only on `PlumeModels`; `PlumeReaderUI` depends only on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit` (do NOT import `PlumeProductivityKit` in `PlumeReaderUI` — pass `onAddActionTask` and `onSnoozeDeadline` closures from `MessageDetailView+AI.swift`).
- **Fast dev mode**: Do **NOT** write unit tests and do **NOT** run `cargo test` or `swift test`.
- **Line limits**: Every modified or created `.swift` file MUST remain **≤ 800 lines** (`MessageDetailView+AI.swift` is 700 lines — keep total lines ≤ 760).
- **Security**: Never hardcode API keys or private endpoints.

## Implementation Plan

### 1. Domain Models, Engine & L10n (`apple/Sources/PlumeReaderKit/`)
- Create `AiStructuredFactsModels.swift`:
  - `AiStructuredFactsReport`, `AiCommitmentItem`, `AiDeadlineItem`, `AiCostFactItem`, `AiContractClauseItem`, `AiTrackingIdentifierItem`, `AiFactSeverity`, `AiCommitmentStatus`, `AiFactCategory` (`all`, `commitments`, `deadlines`, `costs`, `clauses`, `tracking`).
  - Computed `totalFactCount`, `highRiskCount`, and `isEmpty` helpers.
- Create `AiStructuredFactsEngine.swift`:
  - `cacheKey(messageId:outputLanguage:)` -> `"ai_facts:\(messageId):\(normalizedLang)"`.
  - `buildExtractionPrompt(detail:outputLanguage:localeCode:)`: crafts a strict JSON schema prompt instructing the model to extract all 5 categories, write summaries/explanations in the resolved output language, preserve verbatim `source_quote` in original language, and return valid JSON with no markdown prose.
  - `parseReport(rawResponse:messageId:outputLanguage:defaultSourceLanguage:)`: resilient JSON extraction (strip fenced blocks, locate first `{` to last `}`, parse with lenient defaults so partial/missing fields never crash).
  - `parseDeadlineDate(isoHint:dateText:now:)`: parses ISO-8601 `YYYY-MM-DD` (setting 09:00 local time) or common date tokens for 1-click snooze.
  - `exportMarkdownBrief(report:subject:sender:localeCode:)`: clean Markdown summary covering all 5 sections.
  - `demoReport(for detail:outputLanguage:localeCode:)`: rich, content-aware offline `--demo` fixture generator that inspects subject/body (currency symbols, dates, tracking/order IDs, contract/SLA keywords, action verbs) plus tailored realistic defaults so every demo email showcases structured extraction cleanly.
- Create `AiStructuredFactsL10n.swift`:
  - Complete EN and `zh-Hans` lookup dictionary with symmetric keys for buttons, tabs, empty states, risk badges, status badges, tooltips, and toast messages.

### 2. Controller & Native SwiftUI Views (`apple/Sources/PlumeReaderUI/Views/`)
- Create `AiStructuredFactsController.swift` (`@MainActor @Observable`, `package static let shared = AiStructuredFactsController()`):
  - Tracks `reportsByMessageId: [String: AiStructuredFactsReport]`, `loadingMessageIds: Set<String>`, `errorsByMessageId: [String: String]`, `sheetDetail: MessageDetail?`.
  - `loadCachedIfNeeded(for detail: MessageDetail, store: AppStore)` reads SQLite cache via `store.client.getTranslationCache(key:)`.
  - `extract(detail: MessageDetail, store: AppStore, forceRefresh: Bool = false)`:
    - Resolves target output language from `store.settings.ai.outputLanguage` / `store.settings.ai.targetLanguage` / `store.effectiveLocaleCode`.
    - Checks memory & SQLite cache unless `forceRefresh`.
    - When `store.settings.ai.enabled`: calls `store.client.aiDraftReply(messageId: detail.summary.id, instruction: prompt, outputLanguage: resolvedLang)`, parses JSON via `AiStructuredFactsEngine.parseReport`, caches JSON via `store.client.setTranslationCache(key:contentJson:)`.
    - When AI disabled and `store.isDemoMode || store.launchDemoMode`: generates deterministic demo report via `AiStructuredFactsEngine.demoReport`.
    - Otherwise sets clear localized configuration error.
- Create `AiStructuredFactsCardView.swift`:
  - Compact collapsible inline card designed to sit inside the Reader AI result card cleanly: shows 5 category count chips, executive brief, top highlighted items (up to 3) with quick copy / add-to-task actions, Refresh button, and "Open Studio" button.
- Create `AiStructuredFactsSheetView.swift`:
  - 780×580 Atelier Studio Sheet with header bar (subject, source->output language badge, Re-extract, Copy Markdown, Close), category filter segmented pills with counts, search bar, and structured detail sections for Commitments, Deadlines (with 1-click Add Task & Snooze Until Deadline), Costs (with 1-click Copy Amount), Contract Clauses (with High/Medium/Low risk pill & plain-language bilingual explanation), and Tracking/Reference IDs (with 1-click Copy Code). Each card offers a toggleable verbatim `sourceQuote` evidence line.

### 3. Reader Integration (`apple/Sources/PlumeApp/Views/MessageDetailView+AI.swift`)
- Add `import PlumeReaderKit` and `import PlumeReaderUI` at the top of `MessageDetailView+AI.swift`.
- In `aiAnalysisButtons(compact:)`: add a 3rd compact pill button `"Facts"` / `"结构化"` (`doc.text.magnifyingglass` icon) that opens `store.showAiPanel = true` and invokes `AiStructuredFactsController.shared.extract(detail: detail, store: store)`.
- Update `shouldShowAiResultCard` (or render `AiStructuredFactsCardView` right inside `aiResultCard(_:)` when report/loading/error exists for `detail.summary.id`) and attach `.sheet(item: $factsController.sheetDetail)` (or sheet bound via controller) presenting `AiStructuredFactsSheetView` with closures:
  - `onAddActionTask`: appends directly to `activeActionTasksStore()` and refreshes `cachedActionTasks` + shows copy/added toast.
  - `onSnoozeDeadline`: calls `Task { await store.snoozeMessage(detail.summary, until: date) }`.
  - `onCopy`: calls `store.copyWithToast(value:label:)`.
- Trigger silent cache warm-up via `.task(id: detail.summary.id)` inside `AiStructuredFactsCardView` or `inlineAiCapsule`.

## Verification (Fast Dev Mode — No Tests)
1. `bash scripts/check-file-lines.sh` (all modified/created files ≤ 800 lines)
2. `swift build --package-path apple --disable-index-store -debug-info-format none`
