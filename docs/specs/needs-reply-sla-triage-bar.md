# Needs Reply SLA & Triage Bar (`needs-reply-sla-triage-bar`)

## 1. Problem & Product Value
`Needs Reply` (`⌘2`, `--view needs_reply`) is one of Plume Mail's top 5 primary smart views, yet unlike `Follow Up` (`FollowUpRadarBarView`) and `Snoozed` (`SnoozedQueueBarView`), it currently renders a plain flat list with no SLA visibility, no FIFO waiting-time prioritization, and no fast way to dismiss false positives ("No Reply Needed"). Heavy email users need to see which emails have been waiting >24h, which VIPs are waiting, sort by **Longest Waiting** (FIFO SLA clearing) vs **Newest**, and dismiss stale/non-actionable items in one click.

## 2. Core Design
### 2.1 Pure-Swift Deterministic Engine (`apple/Sources/PlumeModels/NeedsReplySlaEngine.swift`)
- `NeedsReplySlaBucket: String, CaseIterable, Identifiable, Sendable`:
  - `.all`, `.overdue24h` (received > 24h ago), `.vip` (sender normalized email in `vipAddresses`), `.today` (received within last 24h).
- `NeedsReplySlaSort: String, CaseIterable, Identifiable, Sendable`:
  - `.longestWaiting` (oldest `dateTs` first — FIFO SLA clearing), `.newestFirst` (newest `dateTs` first).
- `NeedsReplySlaSummary: Equatable, Sendable`:
  - `totalCount: Int`, `overdueCount: Int`, `vipCount: Int`, `todayCount: Int`, `staleOver7DaysCount: Int`, `maxWaitSeconds: TimeInterval`.
- `NeedsReplySlaEngine`:
  - `static func summarize(_ messages: [MessageSummary], vipAddresses: Set<String>, now: Date = Date()) -> NeedsReplySlaSummary`
  - `static func bucketCount(_ bucket: NeedsReplySlaBucket, in summary: NeedsReplySlaSummary) -> Int`
  - `static func filterAndSort(_ messages: [MessageSummary], vipAddresses: Set<String>, filter: NeedsReplySlaBucket, sort: NeedsReplySlaSort, now: Date = Date()) -> [MessageSummary]`
  - `static func staleMessages(_ messages: [MessageSummary], olderThanDays: Int = 7, now: Date = Date()) -> [MessageSummary]`
  - `static func formatWaitAge(dateTs: Int64, now: Date = Date(), localeCode: String) -> String` (e.g. `2d`, `18h`, `45m` / `2天`, `18小时`, `45分钟`).
  - `static func isOverdue(_ message: MessageSummary, now: Date = Date()) -> Bool` (`now - dateTs > 24 * 3600`).

### 2.2 Localization (`apple/Sources/PlumeModels/NeedsReplySlaL10n.swift`)
- 100% EN / ZH-Hans parity dictionary (`NeedsReplySlaL10n.string(_:localeCode:)` and `NeedsReplySlaL10n.format(_:localeCode:_:)`).
- Keys cover bucket pills (`All`, `>24h`, `VIP`, `Today` — compact labels so they never truncate at 300px column width), sort options (`Longest Wait`, `Newest`), SLA max-wait summary badge, `Dismiss` (`无需回复`), `Clear >7d` (`清理超7天`), and empty-bucket state.

### 2.3 SwiftUI Atelier Triage Bar (`apple/Sources/PlumeApp/Views/NeedsReplySlaBarView.swift`)
- Horizontally scrollable pill strip (`ScrollView(.horizontal, showsIndicators: false)`) so bucket pills never clip or ellipsize at default 300px list width.
- Header micro-row showing SLA summary badge (e.g. `Max wait 2d` in amber when `overdueCount > 0`, calm secondary tint otherwise) + compact Sort toggle button (`Longest Wait` / `Newest`) + optional `Clear >7d` button when `staleOver7DaysCount > 0` (invokes `store.setMessagesNeedsReply(stale, needsReply: false)`).
- Full Light & Dark Atelier token support (`plumePalette`, `PlumeTypography`, `PlumeMetrics`).

### 2.4 Integration (`MessageListView.swift` & `MessageListView+Actions.swift`)
- Add `@State var needsReplyFilter: NeedsReplySlaBucket = .all` and `@State var needsReplySort: NeedsReplySlaSort = .longestWaiting` in `MessageListView.swift`.
- `isNeedsReplyView`: `store.selection == .smart(.needsReply)`.
- Compute `displayedMessages` via `NeedsReplySlaEngine.filterAndSort(...)` when `isNeedsReplyView` is true.
- Render `needsReplySlaBar` below the header divider when `isNeedsReplyView && !store.messages.isEmpty`; reset `needsReplyFilter = .all` when switching into `.smart(.needsReply)`.
- In `MessageListView+Actions.swift`: add `needsReplySlaBar` helper and include a `"Mark No Reply Needed"` (`无需回复`) action in the row context menu when `msg.needsReply` is true, delegating to existing `store.setMessagesNeedsReply([msg], needsReply: false)`.

### 2.5 `--demo` Seed Enrichment (`crates/plume-daemon/src/demo/messages.rs`)
- Ensure `--demo --view needs_reply` has at least 4 distinct realistic `needs_reply: true` messages spanning:
  1. Overdue > 48h from a VIP sender (`now - 52 * 3600`)
  2. Overdue > 26h (`now - 28 * 3600`)
  3. Today / fresh (`now - 2 * 3600`)
  4. Stale > 8 days (`now - 9 * 86400`) so the `Clear >7d` pill can be tested live in `--demo`.

## 3. Non-Goals & Redlines
- Zero third-party Swift packages; `#![forbid(unsafe_code)]` in Rust.
- All production files ≤ 800 lines; test files ≤ 1,000 lines.
- No changes to `SnoozedQueueBarView.swift` or `Compose*`.

## 4. Verification
- `swift test --package-path apple --filter NeedsReplySlaEngineTests`
- `cargo test -p plume-daemon demo`
- `bash scripts/check-file-lines.sh`
- Visual check target: `--demo --view needs_reply` (Light/Dark × EN/ZH-Hans).
