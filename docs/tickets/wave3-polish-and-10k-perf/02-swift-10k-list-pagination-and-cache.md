# 02: 10k-Message Incremental Pagination, Cached Section Grouping & Zero-Allocation Formatting

**What to build:** Remove the hardcoded 80-message ceiling in the macOS client by wiring `offset`-based incremental pagination through `PlumeClient`, `AppStore`, and `MessageListView` (with zero new UI entrypoints—just automatic tail-triggered loading and a quiet inline spinner), cache `MessageDateSection` grouping in `AppStore` so hover/focus/sync ticks never re-bucket the list, hoist calendar boundary math out of per-item loops in `MessageDateGroup`, and replace per-call `DateFormatter` allocations in model helpers with thread-safe cached formatters.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Owned paths:**
- `apple/Sources/PlumeClient/PlumeClient.swift`
- `apple/Sources/PlumeApp/State/AppStore.swift`
- `apple/Sources/PlumeApp/Views/MessageListView.swift`
- `apple/Sources/PlumeModels/DesignModels.swift`
- `apple/Sources/PlumeModels/CalendarModels.swift`
- `apple/Sources/PlumeModels/ComposeModels.swift`
- `apple/Sources/PlumeModels/ProductivityModels.swift`
- `apple/Sources/PlumeModels/MessageExportHelper.swift`
- `apple/Tests/PlumeAppTests/ListPerformanceAndPaginationTests.swift`

**Acceptance criteria:**
- [ ] `PlumeClient.listMessages` accepts `offset: Int = 0` and forwards it to the `messages.list` RPC without breaking existing call sites.
- [ ] `AppStore` tracks incremental pagination state (`hasMoreMessages`, `isLoadingMoreMessages`, `loadMoreMessages()`), guards against stale responses using the load generation counter, deduplicates appended IDs cleanly, and resets pagination on folder, smart view, split tab, unread filter, or search changes.
- [ ] `MessageListView` automatically triggers `loadMoreMessages()` when the user nears the end of the loaded list and displays a quiet inline loading indicator at the list tail without adding any new buttons, tabs, or surface entrypoints.
- [ ] `AppStore` caches precomputed `dateSections` (recomputed only when `messages` or the calendar day changes) so `MessageListView.body` does not re-run `MessageDateGroup.groupMessages` on hover, focus, or sync progress updates.
- [ ] `MessageDateGroup.groupItems` / `groupMessages` precomputes `startOfToday`, `startOfYesterday`, and `startOfWeekWindow` once per call instead of once per item, preserving identical bucket classification.
- [ ] Per-call `DateFormatter()` allocations in `CalendarModels`, `ComposeModels`, `ProductivityModels`, and `MessageExportHelper` are replaced with thread-safe cached formatters producing identical EN/ZH output.
- [ ] `ListPerformanceAndPaginationTests.swift` verifies pagination append/dedup/exhaustion/cancellation, 10,000-message `MessageDateGroup.groupMessages` correctness and speed, and cached formatter EN/ZH parity.
- [ ] `swift test --package-path apple` passes and Zero-Hijack UI-QA (`--demo`, Light/Dark × EN/ZH) passes via `decision-gate`.
