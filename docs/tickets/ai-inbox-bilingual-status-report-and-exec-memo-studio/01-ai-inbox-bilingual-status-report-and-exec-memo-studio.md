# Ticket: ai-inbox-bilingual-status-report-and-exec-memo-studio-01

## Objective
Implement the **Inbox AI Bilingual Weekly Status Report & Executive Memo Compiler Studio** end-to-end across `PlumeTriageKit`, `PlumeTriageUI`, and `MessageListView+Toolbar.swift`.

## Strict Fast-Mode & Hygiene Constraints
- **极速零编译模式**：严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。专注一次写出高质量、可编译、符合 Swift 6 严格并发的生产代码。
- **文件行数红线**：每个新建 `.swift` 文件严格控制在 220–600 行（严禁超过 800 行）；`MessageListView+Toolbar.swift` 仅新增 ≤ 2 行入口代码。
- **零第三方依赖**：仅使用 Apple 原生框架及现有 `PlumeModels` / `PlumeClient` / `PlumeAppCore` / `PlumeTriageKit` / `PlumeTriageUI`。
- **严禁写入真实 API Key**：所有 AI 请求统一走 `store.client.aiCompleteText(...)`。

## Owned Paths (Do Not Edit Outside These Files)
1. `apple/Sources/PlumeTriageKit/InboxStatusReportModels.swift` (new)
2. `apple/Sources/PlumeTriageKit/InboxStatusReportL10n.swift` (new)
3. `apple/Sources/PlumeTriageKit/InboxStatusReportEngine.swift` (new)
4. `apple/Sources/PlumeTriageUI/Views/InboxStatusReportButtonView.swift` (new)
5. `apple/Sources/PlumeTriageUI/Views/InboxStatusReportCardsView.swift` (new)
6. `apple/Sources/PlumeTriageUI/Views/InboxStatusReportStudioSheetView.swift` (new)
7. `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift` (edit: add button inside `filterTools(...)`)

## Implementation Plan

### 1. `PlumeTriageKit` Models, Localization & Engine (`public`, `Sendable`)
- **`InboxStatusReportModels.swift`**:
  - `public enum StatusReportTimeWindow: String, CaseIterable, Codable, Sendable, Identifiable` — `last7Days`, `last14Days`, `last30Days`, `allVisible`.
  - `public enum StatusReportTemplate: String, CaseIterable, Codable, Sendable, Identifiable` — `weeklyExecutive`, `clientMemo`, `teamHandover`.
  - `public enum StatusReportOutputMode: String, CaseIterable, Codable, Sendable, Identifiable` — `bilingualParallel`, `singleTarget`.
  - `public enum StatusReportSectionKind: String, CaseIterable, Codable, Sendable, Identifiable` — `completedWins`, `inProgress`, `blockersAndRisks`, `decisionsMade`, `nextActions` (with SF Symbol names & accent style tokens).
  - `public struct StatusReportCitation: Codable, Sendable, Identifiable, Equatable` — `id` (tag `"M1"`), `messageId`, `senderName`, `subject`.
  - `public struct StatusReportBulletItem: Codable, Sendable, Identifiable, Equatable` — `id`, `headline`, `bilingualSubtitle`, `ownerOrSender`, `statusLabel`, `citationTags`.
  - `public struct StatusReportSection: Codable, Sendable, Identifiable, Equatable` — `kind`, `items`.
  - `public struct StatusReportScopeStats: Sendable, Equatable` — `messageCount`, `uniqueSenderCount`, `needsReplyCount`, `starredCount`, `scriptTags`.
  - `public struct InboxStatusReportResult: Codable, Sendable, Equatable` — `reportTitle`, `reportSubtitle`, `executiveSummary`, `executiveSummarySecondary`, `template`, `outputMode`, `targetLanguageCode`, `sections`, `citations`, `analyzedMessageCount`, `isAiGenerated`, `isDemoData`, `generatedAt`.
- **`InboxStatusReportL10n.swift`**:
  - Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) dictionaries covering toolbar tooltip/a11y, scope/template/output/target controls, section titles, empty/baseline/AI-disabled states, citation jump tooltip, and copy/export/compose toasts.
- **`InboxStatusReportEngine.swift`**:
  - `filterScopedMessages(...)` & `computeScopeStats(...)`: Filters `store.messages` by time window (`dateTs`) and optional keyword across subject, sender name/address, and snippet, capping AI prompt context at the 30 most recent relevant messages.
  - `buildPrompts(...)`: Formats `[M1]..[Mn]` message digest entries and prompts Responses API (`scenario: "briefing"`, `responseFormat: "json"`) to synthesize structured executive sections grounded strictly in the provided messages, with exact citation tags and optional bilingual parallel subtitles.
  - `parseAiResponse(...)`: Tolerant JSON parser stripping code fences, mapping `[M#]` tags to real `StatusReportCitation` records with real `messageId`s so citations are clickable.
  - `localBaselineReport(...)` & `demoReport(...)`: Deterministic local grouping fallback and polished bilingual demo executive report wired to real loaded demo message IDs.
  - `renderMarkdown(...)` & `renderEmailBody(...)`: Clean Markdown export (Slack/Notion ready, honoring `includedSections`) and clean plain-text/structured email body for Compose handoff.

### 2. `PlumeTriageUI` Views (`package`, Plume Atelier design)
- **`InboxStatusReportButtonView.swift`**:
  - Follows the exact `24×22` capsule pattern of `InboxTopicClustersButtonView.swift` (`systemImage: "doc.richtext"`, `.accessibilityIdentifier("list.toolbar.statusReport")`, `.sheet(isPresented: $showStudio)` with `.plumeThemeScope()`).
- **`InboxStatusReportCardsView.swift`**:
  - Executive Headline & Scope KPI Card (report title, subtitle, bilingual executive summary, analyzed message/sender/needs-reply metrics).
  - Section Card with include/exclude toggle checkbox, section badge, bullet list with primary headline + bilingual parallel subtitle (when `bilingualParallel`), owner/status pill, and clickable `[M#]` citation buttons (`onSelectCitation: (StatusReportCitation) -> Void`).
  - Collapsible Markdown Preview Card showing the exact rendered Markdown output.
- **`InboxStatusReportStudioSheetView.swift`**:
  - `840×640` modal sheet with header bar, compact filter/configuration toolbar (Time Window picker, Template picker, Output Mode picker, Target Language picker, optional keyword `TextField`), live scope stats + `Compile with AI` button (`store.client.aiCompleteText(system:prompt:scenario:"briefing", outputLanguage:targetLanguage.rawValue, responseFormat:"json")`), scrollable report cards, and footer bar (`Save .md` via `NSSavePanel`, `Copy Markdown` via `store.copyWithToast(...)`, and primary `Draft Email in Compose` using `store.prepareNewCompose()` + `store.composeState.subject = ...` + `ComposeSignatureHelper.applyInitialSignature(...)` + `dismiss()` + `onOpenCompose()`).
  - Clicking a citation selects the corresponding message (`store.selectedMessageId = citation.messageId`, `Task { await store.loadDetail(for: summary) }` when found in `store.messages`) and dismisses the sheet so the user lands right on the source email.

### 3. `PlumeApp` Integration
- **`apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`**:
  - Inside `filterTools(compactUnread:compactFilter:compactTranslate:)`, add `InboxStatusReportButtonView(store: store)` right next to `InboxTopicClustersButtonView(store: store)`.

## Acceptance Criteria (Verified in Next QA Round)
- Unified Inbox middle-pane toolbar renders the compact `24×22` Status Report button cleanly alongside Topic Clusters without clipping the trailing item count across regular and narrow widths.
- Opening the studio sheet in `--demo` mode immediately renders a rich bilingual executive status report grounded in actual loaded demo emails in both `--lang zh-Hans` and `--lang en` (light & dark mode).
- Switching Time Window / Template / Output Mode / Target Language or entering a keyword updates scoped counts and lets users compile live reports via `ai.complete_text` (Responses API).
- Clicking any `[M#]` citation jumps to the source message; `Draft Email in Compose` opens Compose pre-filled with the compiled executive memo; `Copy Markdown` and `Save .md` export clean Markdown.
