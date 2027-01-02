# Ticket: Inbox AI Cross-Language Topic Clusters & Bilingual Storyboard Studio

- **ID**: `ai-inbox-bilingual-topic-clusters-studio-01`
- **Spec**: `docs/specs/ai-inbox-bilingual-topic-clusters-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeTriageKit/InboxTopicClustersModels.swift` (new)
- `apple/Sources/PlumeTriageKit/InboxTopicClustersL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/InboxTopicClustersEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/InboxTopicClustersButtonView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/InboxTopicClustersCardsView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/InboxTopicClustersStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift` (modify)

## Fast-Dev Mode Rules (Mandatory)
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收由验收轮统一集中执行）。
- 严格自检：每个新增与修改的 `.swift` 文件务必保持 **≤ 800 行**（建议单文件控制在 350–650 行），严禁引入第三方依赖，严禁修改 `MessageListView.swift` 或 `MessageListView+Row.swift`，严格使用 Swift 6 `package` 访问控制与 `Sendable` 类型，保证 EN / `zh-Hans` 双语键 100% 对称。

## Implementation Plan

### 1. `PlumeTriageKit` — Models, Localization & Engine
1. **`InboxTopicClustersModels.swift`**:
   - Define `package enum TopicClusterUrgency: String, CaseIterable, Identifiable, Codable, Sendable` (`critical`, `actionNeeded`, `fyi`, `noise`) with `sortOrder`, `sfSymbol`, and `localizedTitle(localeCode:)`.
   - Define `package enum TopicClusterFilterMode: String, CaseIterable, Identifiable, Sendable` (`all`, `crossLanguage`, `critical`, `actionNeeded`, `noise`).
   - Define `package struct TopicClusterCitedMessage: Identifiable, Equatable, Codable, Sendable`: `id` (messageId), `subject`, `senderLabel`, `snippet`, `languageBadge`, `isUnread`, `date`.
   - Define `package struct InboxTopicCluster: Identifiable, Equatable, Codable, Sendable`: `id`, `title`, `secondaryTag`, `urgency`, `languageBadges: [String]`, `isCrossLanguage: Bool`, `executiveSummary`, `recommendedAction`, `stakeholders: [String]`, `citedMessages: [TopicClusterCitedMessage]`, `unreadCount: Int`.
   - Define `package struct InboxTopicClustersReport: Equatable, Codable, Sendable`: `headline`, `totalMessagesAnalyzed`, `crossLanguageClusterCount`, `clusters: [InboxTopicCluster]`, `isAiEnriched: Bool`, `generatedAt: Date`.
2. **`InboxTopicClustersL10n.swift`**:
   - Complete `en` and `zh-Hans` string tables covering toolbar help/accessibility label, sheet header, KPI badges, urgency tiers, filter pills, cross-language badge, cluster action buttons (Mark Read / Star / Archive / Copy Brief / Draft Update), empty/loading/error states, and toast feedback. Guarantee 100% EN/ZH key parity.
3. **`InboxTopicClustersEngine.swift`**:
   - `detectLanguageBadge(subject: String, snippet: String) -> String`: lightweight Unicode script + keyword detector (`ZH`, `JA`, `KO`, `DE`, `FR`, `ES`, `EN`, `MULTI`).
   - `buildLocalPreClusters(messages: [MessageSummary], localeCode: String) -> InboxTopicClustersReport`:
     - Analyzes up to 60 messages, groups by normalized subject stem (stripping `Re:`/`Fwd:`/`回复:`/`转发:`) + shared sender domain or category (`promotions`/`newsletters`), computes language mix & `isCrossLanguage`, and produces an immediate zero-latency cluster preview sorted by urgency & unread count.
   - `buildAiPrompt(messages: [MessageSummary], uiLocaleCode: String) -> (system: String, prompt: String)`:
     - Serializes up to 45 visible messages compactly (`id`, `sender`, `subject`, `snippet`, `lang`, `unread`, `category`) and instructs the model to output strict JSON merging semantically related cross-language emails into 3–7 `clusters`, citing only exact provided `messageIds`.
   - `parseAiResponse(_ rawText: String, sourceMessages: [MessageSummary], localeCode: String) -> InboxTopicClustersReport?`:
     - Strips markdown fences, decodes outermost `{...}`, strictly validates every `messageId` against a lookup map of `sourceMessages` (dropping hallucinated IDs), hydrates `TopicClusterCitedMessage` metadata from real `MessageSummary` items, recomputes `languageBadges`, `isCrossLanguage`, and `unreadCount` deterministically, and marks `isAiEnriched = true`.
   - `formatClusterBrief(_ cluster: InboxTopicCluster, localeCode: String) -> String`:
     - Formats a clean bilingual executive brief suitable for Clipboard copy or Compose body pre-fill.
   - `buildDemoReport(messages: [MessageSummary], localeCode: String) -> InboxTopicClustersReport`:
     - Builds a vivid multilingual storyboard mapped to real `store.messages` IDs (so clicking any cited message in `--demo` genuinely opens that real demo email in the Reader and cluster triage actions genuinely work!).

### 2. `PlumeTriageUI` — Toolbar Button, Cards & Studio Sheet
1. **`InboxTopicClustersButtonView.swift`**:
   - Compact 24×22 capsule icon button (`systemImage: "rectangle.3.group"`) styled identically to `inboxInsightsButton` / `actionItemsHubButton` in `MessageListView+Toolbar.swift`, with `@Environment(\.openWindow) private var openWindow` so the studio can open Compose directly when drafting a cluster update!
   - Opens `InboxTopicClustersStudioSheetView` via `.sheet(isPresented: $showStudio)` with `.plumeThemeScope()`.
2. **`InboxTopicClustersCardsView.swift`**:
   - `InboxTopicClusterCardView`:
     - Urgency left accent stripe + urgency pill + bilingual title + language-mix pills (`EN`, `JA`, `ZH`) + highlighted `Cross-Language` badge when `cluster.isCrossLanguage`.
     - Executive cross-language synthesis paragraph + recommended next-action callout row + stakeholder chips.
     - Collapsible / scrollable list of cited messages (showing unread dot, language pill, sender, subject) where clicking a row invokes `onJumpToMessage(cited.id)`.
     - Bottom cluster action strip: `Mark Read` (disabled when `unreadCount == 0`), `Star`, `Archive`, `Copy Brief`, and `Draft Update`.
3. **`InboxTopicClustersStudioSheetView.swift`**:
   - Modal sheet (`minWidth: 740, minHeight: 560`) containing:
     - Header: title, analyzed message count badge, cross-language cluster count badge, and `Run AI Clustering` / `Refresh` button (with loading indicator & task cancellation).
     - Urgency & cross-language filter bar (`All`, `Cross-Language`, `Critical`, `Action`, `Noise`).
     - Scrollable list of `InboxTopicClusterCardView` items.
     - Real AI invocation: calls `TranslationGlossaryStore.shared.configureForDemoIfNeeded(...)` and `store.client.aiCompleteText(system: ..., prompt: ..., scenario: "triage", outputLanguage: store.effectiveLocaleCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)` when AI is enabled; gracefully falls back to `buildDemoReport(...)` in `--demo` mode or `buildLocalPreClusters(...)` when AI is disabled.
     - Wires cluster actions directly to `AppStore`:
       - Jump to message: `store.selectSingleMessage(msgId); dismiss(); Task { await store.loadMessageDetail(id: msgId, allowRemote: false) }`.
       - Mark cluster read: iterates unread matching `MessageSummary` items calling `await store.toggleRead(msg)` and updates local cluster state + toast.
       - Star cluster: `await store.toggleStar(matchingSummaries)`.
       - Archive cluster: `await store.archiveMessages(matchingSummaries)` and removes archived cluster from visible list.
       - Draft update: `store.prepareNewCompose()`, populates `store.composeState.subject` & `store.composeState.body` with `InboxTopicClustersEngine.formatClusterBrief(...)`, dismisses sheet, and calls `openWindow(id: "compose")`.

### 3. `PlumeApp` — Minimal Integration in `MessageListView+Toolbar.swift`
- In `filterTools(compactUnread:compactFilter:compactTranslate:)`, add `InboxTopicClustersButtonView(store: store)` right next to `actionItemsHubButton`.
- Because `InboxTopicClustersButtonView` is a compact 24×22 icon pill, verify the `ViewThatFits(in: .horizontal)` fallback cascade in `searchAndFilterHeader` stays clean and responsive (optionally add a narrowest fallback omitting nothing critical so the trailing count never clips).
- Keep `MessageListView+Toolbar.swift` strictly ≤ 800 lines (currently 583 lines → ~588 lines).

## Acceptance Criteria (Code-Review Ready; Defer Compile/Test to QA Round)
- All 6 new Swift files exist in `PlumeTriageKit` / `PlumeTriageUI`, use explicit module imports and Swift 6 `package` visibility, and stay ≤ 800 lines.
- Only `MessageListView+Toolbar.swift` is modified in `PlumeApp` (zero overlap with in-flight tickets or Ticket 1/2).
- EN and `zh-Hans` keys in `InboxTopicClustersL10n` are 100% symmetric.
- Cited message IDs are strictly validated against `store.messages`; clicking any cited message jumps cleanly to the Reader, and cluster batch triage & Compose draft handoff work end-to-end in both real AI and `--demo` modes.
