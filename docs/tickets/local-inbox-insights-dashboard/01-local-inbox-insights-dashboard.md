# Ticket 01: Local SQLite Inbox Activity & Triage Insights Dashboard (`local-inbox-insights-dashboard-01`)

## Objective
Build an end-to-end, 100% local Inbox Activity & Triage Insights Dashboard powered by SQLite aggregation in `plume-store`, exposed over JSON-RPC `inbox.insights`, and rendered in a zero-dependency native SwiftUI sheet accessible from the message list toolbar with 1-click sender drill-down.

## Owned Paths (Strict Scope)
- `crates/plume-core/src/insights.rs` (new)
- `crates/plume-core/src/lib.rs` (edit — export `insights` module and types)
- `crates/plume-protocol/src/insights.rs` (new)
- `crates/plume-protocol/src/lib.rs` (edit — export `insights` params/types)
- `crates/plume-store/src/ops/insights.rs` (new)
- `crates/plume-store/src/ops/mod.rs` (edit — register `mod insights; pub use insights::*;`)
- `crates/plume-store/src/store_insights.rs` (new — `impl Store` extension)
- `crates/plume-store/src/lib.rs` (edit — add `mod store_insights;`)
- `crates/plume-store/src/ops/tests/insights_tests.rs` (new)
- `crates/plume-store/src/ops/tests/mod.rs` (edit — add `mod insights_tests;`)
- `crates/plume-daemon/src/rpc/insights.rs` (new)
- `crates/plume-daemon/src/rpc/mod.rs` (edit — dispatch `"inbox.insights"`)
- `crates/plume-daemon/src/tests/insights_tests.rs` (new)
- `crates/plume-daemon/src/tests/mod.rs` (edit — add `mod insights_tests;`)
- `apple/Sources/PlumeModels/InboxInsightsModels.swift` (new)
- `apple/Sources/PlumeModels/InboxInsightsL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+Insights.swift` (new)
- `apple/Sources/PlumeApp/Views/InboxInsightsSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit — `@State var showInsightsSheet` + `.sheet`)
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift` (edit — add compact `chart.bar.xaxis` button)
- `apple/Tests/PlumeModelsTests/InboxInsightsTests.swift` (new)

## Implementation Checklist
1. **Core Types (`crates/plume-core/src/insights.rs`)**:
   - Define `InboxInsightsOverview`, `DailyVolumePoint`, `CategoryBreakdownItem`, `HourlyBucket`, `TopSenderInsight`, `InboxInsightsReport`, and `clamp_insights_days(u32) -> u32`.
   - Keep `#![forbid(unsafe_code)]` compliant.
2. **Protocol (`crates/plume-protocol/src/insights.rs`)**:
   - Define `InboxInsightsParams { window_days: Option<u32>, account_id: Option<AccountId> }` and re-export `InboxInsightsReport`.
3. **SQLite Store (`crates/plume-store/src/ops/insights.rs` & `store_insights.rs`)**:
   - Query `messages` within `window_days` (and optional `account_id`), excluding drafts (`is_draft = 0`) and trash folders.
   - Compute overview KPIs, daily volume buckets, category shares, full 24-hour distribution (`0..24`), and top 8 senders with read rate %.
   - Add `Store::get_inbox_insights` in `store_insights.rs`.
4. **Daemon RPC (`crates/plume-daemon/src/rpc/insights.rs` & `rpc/mod.rs`)**:
   - Handle `"inbox.insights"` and return serialized `InboxInsightsReport`.
5. **Swift Models, Client & UI**:
   - `InboxInsightsModels.swift`: Codable models + window enum (`7 / 30 / 90`) + formatting helpers.
   - `InboxInsightsL10n.swift`: Self-contained EN / ZH-Hans tables with strict key parity.
   - `PlumeClient+Insights.swift`: `getInboxInsights(windowDays:accountId:)`.
   - `InboxInsightsSheetView.swift`: Atelier modal (`760×560`) with window picker, 4 KPI cards, pure SwiftUI daily volume bars, category stacked bar, 24-hour activity strip, and clickable Top Senders list that filters `from:<addr>` in `AppStore`.
   - Hook compact `chart.bar.xaxis` button into `MessageListView+Toolbar.swift` and `.sheet` in `MessageListView.swift`.
6. **Tests**:
   - Rust store tests (`insights_tests.rs`) + daemon RPC test (`insights_tests.rs`) on demo data.
   - Swift `InboxInsightsTests.swift` verifying JSON decoding, percentage math, and EN/ZH localization parity.

## Acceptance Criteria
- `cargo clippy --workspace --all-targets -- -D warnings` & targeted `cargo test` for `plume-core`, `plume-store`, `plume-daemon` pass.
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (every file ≤ 800 lines).
- In `--demo` mode (`--view unified_inbox`), clicking the insights button opens a populated dashboard with live demo stats; switching `7d/30d/90d` updates charts; clicking a sender filters the list by `from:<addr>`.
