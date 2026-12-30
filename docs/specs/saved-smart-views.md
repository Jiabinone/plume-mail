# Spec: Saved Smart Views (Saved Search 2.0 Queries)

## Problem Statement
Search 2.0 supports rich structured operators (`from:`, `has:attachment`, `is:vip`, `is:pinned`, `category:`, `after:`), but users must re-enter frequent filter combinations every session.

## Solution
Persist named Search 2.0 views in SQLite (`saved_searches`) and surface them in the Sidebar and Command Palette for one-click live filtering.

### Data Model & Wire Contract
`SavedSearch` (`snake_case` JSON):
- `id: String` (UUID, generated server-side if blank on upsert)
- `name: String` (trimmed, non-empty, <= 60 chars)
- `query: String` (normalized Search 2.0 query string, non-empty)
- `icon: String` (SF Symbol name, default `"bookmark.fill"`)
- `color: String` (semantic tint token: `"blue" | "indigo" | "purple" | "amber" | "green" | "teal"`, default `"indigo"`)
- `position: i64` (ascending display order)
- `created_at_ts: i64`
- `updated_at_ts: i64`

### RPC Endpoints
- `saved_searches.list` -> `[SavedSearch]`
- `saved_searches.upsert` (`{ saved_search: SavedSearch }`) -> `SavedSearch`
- `saved_searches.delete` (`{ id: String }`) -> `{ deleted: bool }`

### Demo Seed
Pre-seed two practical saved views when `saved_searches` is empty in Demo Mode:
1. `"账单与发票"` — `has:attachment category:updates` (`icon: "doc.text.fill"`, `color: "teal"`)
2. `"VIP 未读"` — `is:vip is:unread` (`icon: "crown.fill"`, `color: "amber"`)

### UI & Interactions
- **Search Bar**: When `searchText` is non-empty, show a subtle bookmark button (`bookmark` / `bookmark.fill`) inside the search capsule to save the active query via an Atelier popover (name + icon picker + color picker).
- **Sidebar**: Collapsible "Saved Views / 已保存视图" section between Focus and Smart Tools; clicking a saved view selects Unified Inbox and applies its Search 2.0 query immediately; right-click allows deleting the saved view.
- **Command Palette (`⌘K`)**: Surfaces all saved views under Views for 0ms keyboard jump.
