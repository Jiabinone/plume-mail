# Sender Screener 2.0: Domain-Grouped Batch Screening & Intent Triage

## 1. Problem & Product Goal
Plume Mail's HEY-style Sender Screener (`ScreenerSheetView`) protects the inbox from first-time senders, but currently only renders a flat per-sender list. When multiple first-time senders arrive from the same organization or SaaS platform (e.g. `billing@acme.io`, `updates@acme.io`, `no-reply@acme.io`), users must approve/feed/block them one by one without seeing domain context or sender intent cues.

This feature upgrades `ScreenerSheetView` into a high-velocity **Domain-Grouped Batch Screener**:
1. **0ms Deterministic Intent Classification**: Automatically tags each pending sender with an intent pill (*Personal*, *Newsletter / Bulk*, *Automated / No-Reply*, *Receipt / Billing*) based on address local-part patterns, subject/snippet keywords, and automated flags.
2. **Flat vs. Group-by-Domain View Mode + Quick Filter Chips**: Toggle between flat list and domain-grouped view (`All`, `Multi-sender Domains`, `Bulk / Automated`, `Personal`) plus instant search across pending/reviewed senders.
3. **1-Click Domain Batch Actions & "Feed All Bulk"**: Approve, route to Feed, or Block an entire domain group in one click (dispatching existing `client.decideScreener` calls cleanly with live progress and a single consolidated refresh), plus a safe 1-click **"Route All Bulk to Feed"** shortcut for clearing newsletter/automated clutter in seconds.

## 2. Design Details

### 2.1 Pure-Swift Batch & Intent Engine (`apple/Sources/PlumeModels/ScreenerBatchEngine.swift`)
- `ScreenerSenderIntent`: `.personal`, `.newsletterBulk`, `.automatedNoReply`, `.receiptBilling`.
- `ScreenerPendingFilter`: `.all`, `.multiSenderDomains`, `.bulkOrAutomated`, `.personal`.
- `ScreenerViewMode`: `.groupedByDomain`, `.flat`.
- `ScreenerDomainGroup`:
  - `id: String` (normalized domain, or `"personal:<sender>"` when `isConsumerDomain` is true so unrelated Gmail/iCloud senders are never conflated into one domain batch!)
  - `domain: String`
  - `isConsumerDomain: Bool`
  - `candidates: [ScreenerCandidate]`
  - `totalMessageCount: Int`
  - `dominantIntent: ScreenerSenderIntent`
- `ScreenerBatchEngine`:
  - `classifyIntent(for candidate: ScreenerCandidate) -> ScreenerSenderIntent`: deterministic inspection of local-part (`noreply`, `no-reply`, `newsletter`, `digest`, `billing`, `invoice`, `receipt`, `notifications`, `updates`, `marketing`, `mailer`) and latest subject/snippet.
  - `filter(candidates:filter:searchQuery:) -> [ScreenerCandidate]`.
  - `groupByDomain(candidates:) -> [ScreenerDomainGroup]`: groups corporate/SaaS domains together (sorted by multi-sender count desc, then total messages desc, then domain asc); keeps consumer/freemail senders (`gmail.com`, `icloud.com`, `outlook.com`, `qq.com`, `163.com`, etc.) as individual non-batchable items so users never accidentally block all of `gmail.com`!
  - `bulkFeedCandidates(from candidates:) -> [ScreenerCandidate]`: returns candidates classified as `.newsletterBulk` or `.automatedNoReply` for safe 1-click "Route All Bulk to Feed".

### 2.2 Localization (`apple/Sources/PlumeModels/ScreenerBatchL10n.swift`)
- Complete EN & ZH-Hans dictionary for view-mode toggle, search placeholder, filter pills, intent badges, domain batch buttons ("Allow Domain", "Feed Domain", "Block Domain"), "Feed All Bulk (N)" action, and batch completion feedback strings.

### 2.3 Store Batch Action (`apple/Sources/PlumeApp/State/AppStore+Screener.swift`)
- Add `applyScreenerBatchDecision(candidates: [ScreenerCandidate], decision: ScreenerDecision, scopeLabel: String) async`:
  - Skips candidates already in `busyScreenerSenders`, marks all target addresses busy, applies `client.decideScreener` sequentially (stopping or recording partial failures cleanly), updates `screenerCandidates`, `screenerDecisions`, `screenerSummary`, emits a single localized summary feedback banner, and calls `loadMessages()` once at the end if any messages were affected.

### 2.4 SwiftUI Views (`ScreenerDomainGroupView.swift` + `ScreenerSheetView.swift`)
- Keep `ScreenerSheetView.swift` well under 800 lines by placing the filter/toolbar strip and domain group cards in `ScreenerDomainGroupView.swift`.
- Domain group card header displays: `@domain` icon + name, sender count badge, total messages count, dominant intent pill, and (when `!group.isConsumerDomain && group.candidates.count >= 1`) compact 1-click domain batch action buttons (**Inbox** / **Feed** / **Block**).
- Each individual candidate row displays its deterministic intent badge alongside existing `Y` / `F` / `N` actions.
- Pending tab toolbar includes search field, Flat / Group-by-Domain segmented toggle, filter chips, and a subtle **"Feed All Bulk (N)"** button when bulk candidates exist.

## 3. Safety & Non-Goals
- **Consumer-domain guardrail**: `gmail.com`, `icloud.com`, `outlook.com`, `qq.com`, `163.com`, etc. MUST NEVER be grouped into a batch domain block/allow card.
- Reuses existing daemon `screener.decide` RPC; zero Rust backend changes required.
- Strictly zero third-party Swift packages; all files ≤ 800 lines.
