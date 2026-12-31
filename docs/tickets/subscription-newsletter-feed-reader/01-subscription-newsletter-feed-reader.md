# Ticket 01: Subscription Newsletter Feed Reader（订阅阅读流）

- **ID**: `subscription-newsletter-feed-reader-01`
- **Spec**: `docs/specs/subscription-newsletter-feed-reader.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view subscriptions`)

## Scope & Owned Files

- Create `apple/Sources/PlumeModels/SubscriptionFeedEngine.swift`
- Create `apple/Sources/PlumeModels/SubscriptionFeedL10n.swift`
- Create `apple/Tests/PlumeModelsTests/SubscriptionFeedEngineTests.swift`
- Create `apple/Sources/PlumeApp/State/SubscriptionFeedController.swift`
- Create `apple/Sources/PlumeApp/Views/SubscriptionFeedView.swift`
- Edit `apple/Sources/PlumeApp/Views/SubscriptionHubView.swift` (keep ≤ 620 lines)
- Edit `apple/Sources/PlumeApp/Views/SubscriptionHubView+Detail.swift` (keep ≤ 620 lines)

## Implementation Checklist

1. **Pure-Swift Models & Engine (`PlumeModels`)**:
   - Define `SubscriptionHubMode` (`.manage`, `.feed`), `SubscriptionFeedSort` (`.newest`, `.sender`), `SubscriptionFeedItem` (`Identifiable`, `Hashable`, `Sendable`), and `SubscriptionFeedProgress`.
   - Implement `SubscriptionFeedEngine.buildFeed(messages:subscriptions:unreadOnly:senderFilter:sort:)` that excludes unsubscribed senders (`subscriptions` where `isUnsubscribed`), deduplicates by `id`, computes clean excerpts and CJK/Latin reading time (`max(1, minutes)`), and applies filtering/sorting deterministically.
   - Implement `SubscriptionFeedL10n` with complete EN / ZH-Hans strings and `allKeys` parity helpers.
2. **Unit Tests (`PlumeModelsTests`)**:
   - Add `SubscriptionFeedEngineTests.swift` covering unsubscribed exclusion, unread/sender filters, sorting, reading time (EN & ZH), excerpt cleanup, progress stats, and 100% EN/ZH localization parity.
3. **State Controller (`PlumeApp/State`)**:
   - Implement `@MainActor @Observable final class SubscriptionFeedController` (with shared instance or store-scoped accessor so `AppStore.swift` does not need edits) managing `mode`, `items`, `isLoading`, `unreadOnly`, `selectedSenderFilter`, `sort`, `expandedItemIds`, and `expandedBodyById`.
   - Implement `loadFeed(store:)` querying `store.client.searchMessages(query: "category:newsletters", limit: 60)` (and merging any active `store.subscriptions` latest messages if missing), `toggleExpand(item:store:)` fetching full plain text via `store.client.getMessage(id:)`, `markRead(item:store:)`, `markAllVisibleRead(store:)`, `toggleStar(item:store:)`, and `unsubscribe(item:store:)`.
4. **SwiftUI Views (`PlumeApp/Views`)**:
   - Build `SubscriptionFeedView.swift` using Plume Atelier design tokens (`PlumeGlassCard`, `PlumeMetrics`, `PlumeTypography`, `plumePalette`, `accessibilityReduceMotion`):
     - Top bar with reading progress pill + linear progress track, `Unread Only` toggle, sender filter menu, Refresh, and `Mark All Read`.
     - Single-column centered feed cards (`maxWidth: 740`) with unread dot, sender monogram + name, relative time, reading time badge, bold subject, clean preview / expanded body, and compact footer actions (`Mark Read/Unread`, `Star`, `Expand/Collapse`, `Open`, `Unsubscribe`).
   - Add a compact segmented `Manage | Feed` switcher in `SubscriptionHubView.swift`'s `hubHeader` and render `SubscriptionFeedView` inside `SubscriptionHubView+Detail.swift` when `mode == .feed`.

## Verification

- Run `bash scripts/check-file-lines.sh`
- Run `swift test --package-path apple --filter SubscriptionFeedEngineTests --disable-xctest`
- Build app with `bash scripts/build-macos-app.sh --fast --install` and verify `--view subscriptions` in Light & Dark modes (EN & ZH) using Zero-Hijack Peekaboo + `decision-gate`.
