# Inbox AI Bilingual Weekly Status Report & Executive Memo Compiler Studio

## Background & User Pain
Every week (or before an executive review, team 1:1, or client check-in), global professionals spend 30–60 minutes digging through dozens of multilingual emails across accounts and threads to assemble a structured **Weekly Progress Report / Executive Memo / Client Status Update** (Completed Wins, In-Progress Workstreams, Blockers & Risks, Key Decisions, Next Week's Plan).

While Plume Mail already offers single-day briefing translation (`DailyBriefingBilingualExecutive`), inbox habit analytics (`InboxInsights`), unread topic clustering (`InboxTopicClusters`), and single-thread dossiers (`ThreadCaseFile`), it lacks an **Inbox-to-Executive-Report Compiler** that synthesizes a user-chosen time window & focus filter of multilingual inbox messages into a **citation-backed, ready-to-send Bilingual or Target-Language Executive Status Memo** with clickable message provenance (`[M1]`, `[M2]`), one-click Compose handoff, Markdown export for Slack/Notion, and `.md` file save.

## Goals
1. **Flexible Scope & Audience Framing**:
   - **Time Window**: `Last 7 Days` (default), `Last 14 Days`, `Last 30 Days`, or `All Visible Messages` in the current mailbox/list.
   - **Optional Project / Keyword Focus**: Instant local filtering by subject/sender/snippet keyword (e.g., `"Q3"`, `"Tokyo"`, `"Acme"`), showing live matched message & language counts before running AI.
   - **Report Template**: `Weekly Executive Update` (Wins / In-Progress / Risks / Next), `Client Progress Memo` (Delivered / Upcoming / Decisions Needed), `Team Handover Brief` (Active Threads / Pending Approvals / Watchlist).
   - **Output Mode**: `Bilingual Parallel (Source + Target)` or `Single Target Language` (English, Simplified Chinese, Japanese, German, French, Spanish, Korean).
2. **Live Responses API Synthesis with Grounded Citations**:
   - Collects up to 30 scoped `MessageSummary` items from `store.messages`, assigns stable citation tags `[M1]..[Mn]`, and invokes `store.client.aiCompleteText(system:prompt:scenario:"briefing", outputLanguage:..., responseFormat:"json")`.
   - Parses structured JSON sections (`completedWins`, `inProgress`, `blockersAndRisks`, `decisionsMade`, `nextActions`), each item carrying `headline`, `bilingualSubtitle`, `ownerOrSender`, `statusTag`, and `citedMessageTags` (`["M1", "M4"]`).
3. **Interactive Provenance & Direct Handoff**:
   - Clicking any `[M#]` citation chip inside a report item immediately jumps to and selects that exact email in Plume Mail (`store.selectMessage(...)`) and dismisses or reveals context.
   - Section visibility toggles let the user include/exclude sections before exporting.
   - **Open as New Email in Compose**: Pre-populates `store.prepareNewCompose()` with localized report subject + clean formatted executive memo body + account signature, then invokes `onOpenCompose()`.
   - **Copy Markdown (Notion / Slack)** via `store.copyWithToast(...)`.
   - **Save `.md` File** via native `NSSavePanel` (`UTType.plainText` / `.md`).
4. **Zero-Latency Local Baseline + Rich `--demo` Fixture**:
   - Before live AI runs (or if AI is disabled), renders a clean deterministic local summary grouped by recent activity, needs-reply items, and starred/VIP threads so the sheet is immediately useful.
   - In `--demo` mode, automatically generates a polished multilingual executive weekly status report citing actual loaded demo messages so every citation jump link works end-to-end.

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (`public`, zero SwiftUI imports, Swift 6 `Sendable`):
  - `InboxStatusReportModels.swift`: Enums (`StatusReportTimeWindow`, `StatusReportTemplate`, `StatusReportOutputMode`, `StatusReportSectionKind`), structs (`StatusReportCitation`, `StatusReportBulletItem`, `StatusReportSection`, `InboxStatusReportResult`, `StatusReportScopeStats`).
  - `InboxStatusReportL10n.swift`: Complete symmetric EN & `zh-Hans` localization dictionary (`string(_:localeCode:)` and `format(_:localeCode:_:)`) with zero missing keys.
  - `InboxStatusReportEngine.swift`:
    - `filterScopedMessages(messages: [MessageSummary], window: StatusReportTimeWindow, keyword: String, now: Date) -> [MessageSummary]`
    - `computeScopeStats(messages: [MessageSummary]) -> StatusReportScopeStats` (count, unique senders, starred/needs-reply counts, detected script/language spread).
    - `buildPrompts(messages: [MessageSummary], template: StatusReportTemplate, outputMode: StatusReportOutputMode, targetLanguage: TranslationTargetLanguage, uiLocaleCode: String, keyword: String) -> (system: String, prompt: String)`
    - `parseAiResponse(_ rawText: String, messages: [MessageSummary], template: StatusReportTemplate, outputMode: StatusReportOutputMode, targetLanguage: TranslationTargetLanguage, uiLocaleCode: String) -> InboxStatusReportResult?` (maps `[M1]..[Mn]` tags back to real `MessageSummary.id`s!).
    - `localBaselineReport(messages: [MessageSummary], template: StatusReportTemplate, outputMode: StatusReportOutputMode, targetLanguage: TranslationTargetLanguage, uiLocaleCode: String) -> InboxStatusReportResult`
    - `demoReport(messages: [MessageSummary], template: StatusReportTemplate, outputMode: StatusReportOutputMode, targetLanguage: TranslationTargetLanguage, uiLocaleCode: String) -> InboxStatusReportResult`
    - `renderMarkdown(report: InboxStatusReportResult, includedSections: Set<StatusReportSectionKind>, localeCode: String) -> String`
    - `renderEmailBody(report: InboxStatusReportResult, includedSections: Set<StatusReportSectionKind>, localeCode: String) -> String`
- **`PlumeTriageUI`** (`package`, SwiftUI + Plume Atelier tokens):
  - `InboxStatusReportButtonView.swift`: Compact `24×22` capsule toolbar trigger (`systemImage: "doc.text.magnifyingglass"` or `"newspaper"` -> use `"doc.richtext"` to stay visually distinct from `InboxTopicClustersButtonView`'s `"rectangle.3.group"` and `InboxInsights`'s chart icon!) opening `InboxStatusReportStudioSheetView`.
  - `InboxStatusReportCardsView.swift`: Executive Headline & KPI summary strip, interactive section cards with include/exclude checkboxes, bullet items with bilingual subtitle & clickable `[M#]` citation pills, and Markdown preview disclosure.
  - `InboxStatusReportStudioSheetView.swift`: `840×640` modal Plume Atelier sheet with scope controls (Time Window, Template, Output Mode, Target Language, optional Keyword filter), live scoped stats pill, `Compile with AI` button (`store.client.aiCompleteText`), section cards, and footer actions (`Save .md`, `Copy Markdown`, `Draft Email in Compose`).
- **`PlumeApp`**:
  - `MessageListView+Toolbar.swift`: Add `InboxStatusReportButtonView(store: store)` inside `filterTools(...)` right alongside `InboxTopicClustersButtonView(store: store)`.

## UX & Design Guardrails
- Preserves `MessageListView+Toolbar.swift`'s 5-tier `ViewThatFits(in: .horizontal)` layout intact (adding one 24×22 capsule button keeps the row ultra-compact and prevents trailing item-count truncation).
- Keep every new file strictly ≤ 800 lines (target 220–560 lines); `MessageListView+Toolbar.swift` grows by ≤ 2 lines (stays ~586 lines).
- Zero third-party dependencies; 100% EN/ZH localization symmetry; `Esc` cancels active AI task and closes sheet.
