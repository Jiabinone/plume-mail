# Spec: Local SQLite Inbox Activity & Triage Insights Dashboard (`local-inbox-insights-dashboard`)

## 1. Problem & Product Goal
Heavy email users and founders lack visibility into where their email attention goes: daily arrival volume, unread backlog, peak interruption hours, category mix, and which high-volume senders generate the most unread noise. Cloud email clients either omit analytics or require shipping mail metadata to third-party servers. Because Plume Mail keeps the full email index in local SQLite, we can compute rich, millisecond-fast, 100% local Inbox Insights directly in `plume-store` and present them in a clean native SwiftUI dashboard with **1-click drill-down** (`from:<sender>`) to take immediate action.

## 2. Backend Architecture (Rust `#![forbid(unsafe_code)]`)
### 2.1 Domain Types (`crates/plume-core/src/insights.rs`)
- `InboxInsightsWindow`: enum (`Days7` = 7, `Days30` = 30, `Days90` = 90) with clamping helper (`clamp_insights_days(u32) -> u32`, default 30, valid `{7, 30, 90}`).
- `InboxInsightsOverview`:
  - `window_days: u32`
  - `total_received: u64`
  - `unread_count: u64`
  - `starred_count: u64`
  - `needs_reply_count: u64`
  - `read_rate_pct: f64` (`0.0..=100.0`)
  - `avg_per_day: f64`
  - `peak_hour_utc: Option<u8>` (`0..=23`)
- `DailyVolumePoint`: `{ day_key: String (YYYY-MM-DD), received: u64, unread: u64 }`
- `CategoryBreakdownItem`: `{ category: String, count: u64, share_pct: f64 }`
- `HourlyBucket`: `{ hour: u8 (0..=23), count: u64 }`
- `TopSenderInsight`: `{ sender_addr: String, sender_name: Option<String>, total_count: u64, unread_count: u64, read_rate_pct: f64 }`
- `InboxInsightsReport`:
  - `generated_at_ts: i64`
  - `account_id: Option<AccountId>`
  - `overview: InboxInsightsOverview`
  - `daily_volume: Vec<DailyVolumePoint>`
  - `categories: Vec<CategoryBreakdownItem>`
  - `hourly_distribution: Vec<HourlyBucket>` (always 24 entries, hours 0..23)
  - `top_senders: Vec<TopSenderInsight>` (up to top 8 senders ordered by `total_count DESC, unread_count DESC`)

### 2.2 SQLite Aggregation (`crates/plume-store/src/ops/insights.rs` + `crates/plume-store/src/store_insights.rs`)
- Excludes Drafts and Trash/Deleted folders (`is_draft = 0` and folder path not matching trash/drafts).
- Filters by `date_ts >= cutoff_ts` (`now - window_days * 86400`) and optional `account_id`.
- Computes all aggregations in a single bounded read transaction over `messages` using existing `idx_messages_date` / `idx_messages_account_folder_date` indexes.
- Exposed via `Store::get_inbox_insights(window_days: u32, account_id: Option<AccountId>) -> StoreResult<InboxInsightsReport>` in `store_insights.rs` (keeping `crates/plume-store/src/lib.rs` ≤ 800 lines).

### 2.3 JSON-RPC Endpoint (`crates/plume-protocol/src/insights.rs` + `crates/plume-daemon/src/rpc/insights.rs`)
- Method: `inbox.insights`
- Params: `{ window_days?: u32, account_id?: String }`
- Result: `InboxInsightsReport`
- Works out of the box with `--demo` mode because demo fixtures populate real multi-day, multi-category SQLite rows!

## 3. Native SwiftUI Dashboard (`PlumeModels`, `PlumeClient`, `PlumeApp`)
- **Models & L10n**: `InboxInsightsModels.swift` (Codable structs matching Rust snake_case JSON + formatting helpers) & `InboxInsightsL10n.swift` (100% EN / ZH-Hans parity).
- **Client**: `PlumeClient+Insights.swift` adding `getInboxInsights(windowDays:accountId:)`.
- **Entry Point**: Compact `chart.bar.xaxis` icon button in `MessageListView+Toolbar.swift` metadata row (next to filter pills) opening `InboxInsightsSheetView` via `.sheet(isPresented: $showInsightsSheet)` in `MessageListView.swift`.
- **Dashboard UI (`InboxInsightsSheetView.swift`)**:
  - Header with title, `7d / 30d / 90d` segmented window switcher, refresh button, and close button.
  - 4 Atelier KPI cards: Total Received, Read Rate %, Avg/Day, Needs Reply.
  - **Daily Volume Bar Chart** (pure SwiftUI zero-dep bar visualization with hover/tooltip counts & date labels) + **Category Distribution Bar** (Primary / Updates / Newsletters / Promotions with color-coded legend).
  - **24-Hour Arrival Strip** (compact 24-cell intensity heatmap showing peak interruption hours).
  - **Top Senders Table** (ranked by volume, showing read rate badge & unread count) — clicking any sender row closes the sheet and sets `store.searchText = "from:\(sender.senderAddr)"` and runs `store.loadMessages()` for instant 1-click triage!
  - Handles loading, error (with Retry), and empty states gracefully.

## 4. Verification
- Rust store unit tests (`crates/plume-store/src/ops/tests/insights_tests.rs`): window filtering, draft/trash exclusion, category breakdown, 24-hour bucket completeness, top senders ordering, account scoping.
- Rust daemon RPC test (`crates/plume-daemon/src/tests/insights_tests.rs`): `inbox.insights` end-to-end RPC on demo store.
- Swift unit tests (`apple/Tests/PlumeModelsTests/InboxInsightsTests.swift`): JSON decoding, percentage/rate helpers, empty-state safety, EN/ZH L10n parity.
- Zero-Hijack visual verification in `--demo` mode (`--view unified_inbox`).
