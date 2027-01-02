# Inbox AI Cross-Language Topic Clusters & Bilingual Storyboard Studio

## Background & Problem
A busy international professional's inbox mixes dozens of fragmented threads across multiple languages (`ZH`, `EN`, `JA`, `DE`, etc.) and different subject lines that are actually about the **same underlying project, incident, or negotiation** (e.g., a Japanese supplier shipping email, an English customs alert, and a Chinese internal status note). Chronological message lists force users to context-switch across languages and hunt for related pieces manually.

## Goals
1. **Zero-Latency Deterministic Pre-Clustering (`PlumeTriageKit`)**:
   - Scan up to 60 currently loaded messages in `store.messages` (respecting the active mailbox/smart view).
   - Detect each message's language badge (`ZH`, `EN`, `JA`, `KO`, `DE`, `FR`, `ES`, `OTHER`), normalize subject stems and sender domains, and group messages into instant local heuristic clusters with unread count, language-mix badges, and cross-language story indicator (`isCrossLanguage`).
2. **Deep AI Cross-Language Semantic Clustering & Bilingual Storyboard Synthesis (`PlumeClient.aiCompleteText`)**:
   - Call `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` with `scenario: "triage"`, `responseFormat: "json"`, and `TranslationGlossaryStore.shared.rpcGlossaryParams` to semantically merge related messages across **different subjects and different languages** into 3–7 crisp **Bilingual Topic Clusters**.
   - Each cluster provides:
     - **Bilingual Title** (primary title in user's UI language + original/secondary thematic tag)
     - **Urgency Tier** (`critical`, `actionNeeded`, `fyi`, `noise`)
     - **Language Mix Pills** (e.g., `EN · JA · ZH`) and `Cross-Language Story` highlight badge when >1 language is merged
     - **Executive Bilingual Synthesis** (concise cross-language summary synthesizing what happened across all emails in the cluster)
     - **Open Decision / Recommended Next Action**
     - **Key Stakeholders** and **Exact Cited Messages** (validated against actual `store.messages` IDs so zero hallucinated IDs ever appear!)
3. **Actionable Cluster-Level Triage & Reader/Compose Handoff (`PlumeTriageUI` + `MessageListView+Toolbar.swift`)**:
   - Clicking any cited message inside a cluster immediately jumps to and opens it in the main Reader (`store.selectSingleMessage(id)` + `Task { await store.loadMessageDetail(id: id, allowRemote: false) }`) and dismisses the sheet.
   - Cluster-level one-click triage actions:
     - **Mark Cluster Read** (marks unread messages in the cluster as read via `store.toggleRead(...)`)
     - **Star Cluster** (`store.toggleStar(clusterMessages)`)
     - **Archive Cluster** (especially fast for `noise` / `fyi` clusters via `store.archiveMessages(clusterMessages)`)
     - **Copy Bilingual Cluster Brief** (`store.copyWithToast(...)`)
     - **Draft Bilingual Update Email** (prepares a new compose draft pre-filled with the bilingual cluster synthesis & action items, then opens Compose).
   - Mount `InboxTopicClustersButtonView(store: store)` cleanly as a compact 24×22 toolbar icon button inside `MessageListView+Toolbar.swift`'s `filterTools(...)` (right beside `inboxInsightsButton` and `actionItemsHubButton`), preserving the existing `ViewThatFits` responsive fallback cascade without breaking narrow-width layout or clipping the trailing item count.
   - Provide rich `--demo` multilingual cluster storyboard data so demo launches immediately showcase cross-language clustering (e.g. `EN + JA + ZH` supplier launch cluster, billing/ops cluster, newsletter noise cluster) while real AI clustering runs whenever AI is enabled.

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (depends only on `PlumeModels`):
  - `InboxTopicClustersModels.swift`: `TopicClusterUrgency`, `TopicClusterCitedMessage`, `InboxTopicCluster`, `InboxTopicClustersReport`, `TopicClusterFilterMode`.
  - `InboxTopicClustersL10n.swift`: 100% symmetric EN & `zh-Hans` localization tables.
  - `InboxTopicClustersEngine.swift`: Deterministic local pre-clustering engine, compact message-digest prompt builder, resilient JSON response parser (strictly validates cited `messageIds` against real `store.messages`, appends any unclustered messages safely into a fallback cluster or summary count), bilingual brief Markdown/text formatter, and rich `--demo` cluster storyboard generator.
- **`PlumeTriageUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`):
  - `InboxTopicClustersButtonView.swift`: Compact 24×22 capsule icon button (`rectangle.3.group.bubble.left` / `square.grid.2x2`) matching `inboxInsightsButton` and `actionItemsHubButton`, presenting `InboxTopicClustersStudioSheetView` with `.plumeThemeScope()`.
  - `InboxTopicClustersCardsView.swift`: Rich Atelier cluster card (`InboxTopicClusterCardView`) showing urgency accent bar, bilingual title, language-mix badges, cross-language badge, executive summary, open decision callout, expandable cited message rows (click to jump!), and cluster batch-action bar.
  - `InboxTopicClustersStudioSheetView.swift`: Full sheet managing scope summary, urgency filter tabs (`All`, `Critical`, `Action`, `FYI`, `Noise`, `Cross-Language`), live `aiCompleteText` clustering with task cancellation, batch triage execution with busy state & toast feedback, and Compose/Reader handoff.
- **`PlumeApp`**:
  - `MessageListView+Toolbar.swift`: Minimal (~3-line) addition of `InboxTopicClustersButtonView(store: store)` inside `filterTools(...)` while keeping the `ViewThatFits` cascade intact.

## Non-Goals & Constraints
- Do NOT touch `MessageListView+Row.swift`, `MessageListView.swift`, or any occupied in-flight paths.
- Zero third-party Swift packages; Swift 6 strict concurrency (`package` access, `Sendable`).
- Every Swift file strictly ≤ 800 lines.
