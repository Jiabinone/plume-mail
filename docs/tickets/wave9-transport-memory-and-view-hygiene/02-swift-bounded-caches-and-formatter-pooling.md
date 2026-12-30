# 02: Bounded In-Memory State Caches in AppStore & Thread-Safe DateFormatter Pooling in PlumeModels

**What to build:** Bound long-lived in-memory caches in `AppStore` so multi-day desktop sessions do not grow memory monotonically, and eliminate per-call `DateFormatter()` allocations across `PlumeModels` via a thread-safe, bounded formatter pool.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths
- `apple/Sources/PlumeModels/BoundedCache.swift`
- `apple/Sources/PlumeModels/PlumeDateFormatterPool.swift`
- `apple/Sources/PlumeModels/CalendarModels.swift`
- `apple/Sources/PlumeModels/MessageExportHelper.swift`
- `apple/Sources/PlumeModels/ComposeModels.swift`
- `apple/Sources/PlumeModels/ProductivityModels.swift`
- `apple/Sources/PlumeApp/State/AppStore.swift`
- `apple/Tests/PlumeModelsTests/CacheAndFormatterPoolTests.swift`

## Acceptance Criteria
- [ ] Add `BoundedCache<Key: Hashable, Value>` (zero third-party dependencies, `Sendable` when `Key`/`Value` are `Sendable`) implementing deterministic LRU eviction with `capacity`, subscript / `value(forKey:)`, `setValue(_:forKey:)`, `removeValue(forKey:)`, `removeAll(where:)`, `removeAll()`, `count`, and `values`.
- [ ] Migrate `AppStore`'s four unbounded in-memory dictionaries to bounded caches (`translationCache` cap 64, `cachedAttachmentURLs` cap 128, `quickReplyDrafts` cap 64, `sentDraftCache` cap 32) while preserving all existing semantics, including account-deletion pruning of `cachedAttachmentURLs` and `quickReplyDrafts` binding behavior.
- [ ] Add lock-protected, bounded `PlumeDateFormatterPool` (zero third-party dependencies) supporting locale, timezone, calendar, dateFormat/localized template, and dateStyle/timeStyle formatting, and replace all per-call `DateFormatter()` instantiations in `CalendarModels.swift`, `MessageExportHelper.swift`, `ComposeModels.swift`, and `ProductivityModels.swift` with pooled formatting while preserving identical output across EN and ZH-Hans locales and timezones.
- [ ] Add `CacheAndFormatterPoolTests.swift` covering LRU eviction order, capacity 0/1 edge cases, `removeAll(where:)`, concurrent multi-threaded formatting safety, and output parity for calendar/export/compose/productivity formatters.
- [ ] Zero third-party Swift dependencies, zero `try!`/`fatalError` in new production code, and `swift test --package-path apple` passes 100%.
