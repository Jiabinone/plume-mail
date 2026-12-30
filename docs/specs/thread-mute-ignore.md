## Problem Statement

Users receive noisy group discussions and CC threads that are not mailing lists (so List-Unsubscribe does not apply). Without thread muting, every new reply keeps bumping unread counts, triggering macOS desktop notifications, and cluttering the unified inbox.

## Solution

Add full-stack **Mute Thread** (`muted_threads` SQLite table in schema v8, `threads.set_muted` / `threads.list_muted` RPC, `is:muted` search operator in Rust & Swift, sync/notification suppression on muted threads, and native toolbar/context-menu/Command Palette controls with subtle muted badges).

## User Stories

1. As a user reading a noisy discussion thread, I want to click **Mute Thread** (`⇧⌘M`) in the reading pane toolbar, list context menu, or Command Palette, so that future replies stay quiet.
2. As a user who has muted a thread, I want newly synced or incoming replies on that thread to be automatically marked read and suppress desktop notifications (`DaemonEvent::NewMessage`), so they never interrupt my focus.
3. As a user muting an existing thread, I want unread messages already in that thread marked read immediately and a subtle `bell.slash` indicator shown on muted rows and the detail header.
4. As a user wanting to check muted conversations later, I want to search `is:muted` (with structured search chip parity in Rust and Swift) and unmute any thread in one click.

## Implementation Decisions

- **SQLite Schema v8 (`plume-store`)**: `muted_threads (thread_id TEXT PRIMARY KEY, muted_at_ts INTEGER NOT NULL)` + `schema_version` `8`. Hydrate `#[serde(default)] pub is_muted: bool` onto `MessageSummary` across `list_messages`, `get_message_summary`, `get_message_detail`, `get_thread`, `search_messages`, and `get_sender_profile`.
- **Store Operations**: `set_thread_muted(thread_id, muted, now_ts)` (when `muted == true`, inserts into `muted_threads` and marks existing messages in that thread read; when `false`, deletes from `muted_threads`), `is_thread_muted(thread_id)`, `list_muted_threads()`.
- **Search 2.0 Parity**: Add `is_muted: Option<bool>` (`is:muted` operator) to `StructuredSearchQuery` in both Rust `plume-core::search` and Swift `SearchQueryModels` (with chip rendering and canonical serialization).
- **Daemon Sync & RPC (`plume-daemon`)**:
  - RPC methods: `threads.set_muted` (`ThreadMuteParams { thread_id, muted }`) and `threads.list_muted`.
  - During `sync_folder` and `demo.simulate_incoming`: if `store.is_thread_muted(&thread_id)` is true, persist incoming message with `is_read = true` and skip emitting `DaemonEvent::NewMessage` notification.
- **Swift UI**: Detail toolbar mute toggle (`bell.slash` / `bell.slash.fill`), muted status chip on `MessageRowView` and `MessageDetailView`, row context menu Mute/Unmute, `PlumeApp.swift` Mail menu (`⇧⌘M`), and Command Palette toggle.

## Testing Decisions

- **Rust**: Unit tests for `is:muted` parser/serializer, store schema v8 CRUD/hydration/search, and daemon RPC `threads.set_muted` + muted `demo.simulate_incoming` suppressing notifications and forcing `is_read = true`.
- **Swift**: Model decoding (`is_muted` default `false`), `SearchQueryParser` `is:muted` chip roundtrip, and localization parity / zero orphan keys.

## Out of Scope

- Automatically syncing local mute state to Gmail's server-side Mute action (handled locally in Plume).
