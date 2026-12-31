# Spec: Subscription Newsletter Feed Reader（订阅阅读流）

## Problem Statement

Plume Mail's `SubscriptionHubView` currently focuses exclusively on subscription governance (sender list, 30-day volume, read rate, bulk archive, and RFC 8058 unsubscribe). When users actually want to **read** the high-signal newsletters they intentionally subscribe to (Substack, Hacker News Digest, TLDR, GitHub Weekly, technical dispatches), they must return to the 3-pane inbox list and click issues one by one amid transactional notifications and work threads.

## Solution

Add a HEY "The Feed"-inspired **Reading Feed** mode directly inside Subscription Hub (`--view subscriptions`), toggled via a compact segmented control (`Manage | Feed` / `管理 | 阅读流`) in `SubscriptionHubListView`'s header:

1. **Pure-Swift Feed Engine (`SubscriptionFeedEngine.swift`)**:
   - Builds an ordered editorial stream of recent newsletter issues from active (non-unsubscribed) subscription senders.
   - Filters by `unreadOnly` and optional sender filter, sorts by newest or sender, strips quoted footers/boilerplate into clean multi-line reading excerpts, estimates CJK/Latin reading time (`1 min read` / `约 2 分钟`), and computes reading progress (`readCount / totalCount`).
2. **Self-Contained Localization (`SubscriptionFeedL10n.swift`)**:
   - 100% EN / ZH-Hans parity for mode toggle, filter chips, reading time, progress bar, card actions, and empty states.
3. **Lightweight Observable Controller (`SubscriptionFeedController.swift`)**:
   - `@MainActor @Observable` coordinator keyed cleanly for `SubscriptionHubListView` and `SubscriptionHubDetailView` without modifying `AppStore.swift` or `MainSplitView.swift`.
   - Loads recent newsletter issues using existing `store.client.searchMessages(query: "category:newsletters", limit: 60)` (falling back gracefully to `store.subscriptions` latest messages when empty, ensuring rich `--demo` data out of the box), and supports lazy full-excerpt expansion via `store.client.getMessage(id:)`.
4. **Editorial Magazine Stream UI (`SubscriptionFeedView.swift`)**:
   - Sticky top bar showing reading progress (`已读 X / Y 篇`), `仅看未读` toggle, sender filter pill, and one-click **全部标为已读**.
   - Single-column scrollable Plume Atelier editorial cards (`maxWidth: 720`, comfortable reading rhythm) displaying sender badge, relative publish time, reading time pill, title, clean multi-line preview (expandable in-place), and inline actions: **标为已读/未读**、**星标收藏**、**在阅读器打开**、**一键退订**.

## User Stories

1. As a newsletter reader, I want to switch Subscription Hub into **Feed** mode so I can browse and read all active newsletters in one calm vertical stream without inbox noise.
2. As a reader catching up on weekly digests, I want to filter to **Unread Only**, see my reading progress, and mark individual cards or the whole feed as read in one click.
3. As a reader discovering an issue worth saving or deep-reading, I want one-click **Star**, **Expand Excerpt**, **Open in Reader**, and **Unsubscribe** actions right on each feed card.
4. As a bilingual user running `--demo`, I want realistic newsletters to populate the Feed immediately in both Light/Dark and EN/ZH modes.

## Testing Decisions

- Unit test `SubscriptionFeedEngine` and `SubscriptionFeedL10n` in `apple/Tests/PlumeModelsTests/SubscriptionFeedEngineTests.swift`:
  - Excluding unsubscribed senders from the feed.
  - Unread-only and sender filtering + newest/sender sorting.
  - CJK/Latin reading-time estimation and boilerplate excerpt cleanup.
  - Progress ratio calculation (empty, partial, completed).
  - 100% EN/ZH key & placeholder parity.
- Visual QA via Zero-Hijack Peekaboo combo on `--view subscriptions` (Light & Dark, EN & ZH) scored with `decision-gate`.

## Out of Scope

- New Rust RPC endpoints or SQLite schema migrations (reuses existing `search.query`, `messages.get`, `messages.mark_read`, `messages.toggle_star`, and `subscriptions.unsubscribe`).
- Touching `AppStore.swift` or `MainSplitView.swift`.
