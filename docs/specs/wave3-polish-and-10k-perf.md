# Wave 3: 10k-Message Performance, Incremental Pagination, Motion Craft & Localization Hygiene

## Problem Statement

As Plume Mail grows into a daily driver for heavy email users managing 10,000+ messages across multiple accounts, three layers of technical debt degrade responsiveness, reachability, and tactile polish:

1. **SQLite query amplification at 10k+ scale**: Refreshing sidebar and Split Inbox badge counts executes 16 separate SQL queries (13 touching `messages`), and inbox/category filters use `lower(folder_path) = 'inbox'` which bypasses existing case-sensitive indexes—triggering repeated full table scans and temporary B-tree sorts on every sync tick or flag mutation. In addition, `messages.list` lacks a deterministic tie-breaker on identical timestamps, risking duplicate or skipped rows across paginated offsets, and one non-test `.unwrap()` remains in the Gmail MIME fallback path.
2. **Unpaginated 80-message cap and redundant SwiftUI main-thread work**: The macOS client currently fetches only a hardcoded `limit: 80` messages with no incremental `offset` pagination, preventing users from scrolling past the 80th email in large folders. Meanwhile, `MessageListView` recomputes date-section grouping across the full message array on every view body evaluation (including tab hover, search focus, and sync progress updates), `MessageDateGroup` recalculates calendar boundaries per item, and several model helpers allocate new `DateFormatter` instances on every call.
3. **Motion accessibility drift and localization hygiene**: Several views and popovers (`ThreadTimelineView`, `SenderDossierPopover`, `ReplyTemplatesPopover`, `StorageAndSyncHealthView`, `SyncProgressViews`, `LabelPickerPopover`, `MainSplitView`) bypass `PlumeMotion.adaptive` / `PlumeMotion.perform` or ignore `@Environment(\.accessibilityReduceMotion)`, and `StorageAndSyncHealthView` allocates a fresh `RelativeDateTimeFormatter` per render. Over multiple feature waves, `Localizable.strings` (EN/ZH) has also accumulated orphaned keys that should be audited and guarded by automated parity checks.

## Solution

Deliver a strict **Polish & Debt-Zero Wave** with **zero new surface UI entrypoints**, focusing exclusively on end-to-end performance, pagination completeness, motion craft, and hygiene:

1. **SQLite 10k-Message Index & Single-Pass Aggregation**: Introduce schema migration v9 with targeted expression and partial indexes matching `lower(folder_path)`, Split Inbox categories, pinned/date ordering, starred/follow-up/needs-reply subsets, and normalized sender lookups; tune connection PRAGMAs (`temp_store = MEMORY`, 16 MB page cache); collapse `smart_folder_counts`'s repeated `messages` scans into a single conditional-aggregation pass; add deterministic `id DESC` tie-breaking to `list_messages`; and eliminate the remaining non-test `.unwrap()` in `plume-gmail`.
2. **Seamless Incremental Pagination & Cached List Grouping**: Wire `offset` through `PlumeClient.listMessages`, add generation-guarded infinite-scroll pagination (`loadMoreMessages`) to `AppStore` and `MessageListView` (loading additional pages automatically near the list tail with a quiet inline spinner), cache `MessageDateSection` grouping in `AppStore`, hoist calendar boundary calculation out of per-item loops in `MessageDateGroup`, and replace per-call `DateFormatter` allocations in model helpers with thread-safe cached formatters.
3. **Apple-Grade Motion Compliance, Formatter Caching & EN/ZH Hygiene**: Unify all interactive hover, reveal, and transition animations across views and popovers under `PlumeMotion.adaptive` / `PlumeMotion.perform` with full `@Environment(\.accessibilityReduceMotion)` compliance; cache formatters in `Theme` and `StorageAndSyncHealthView`; audit and remove genuinely dead localization keys while preserving all dynamic key families; and enforce strict EN/ZH key, format-specifier, and non-empty value parity in Swift tests.

## User Stories

1. As a heavy email user with 10,000+ messages, I want sidebar and Split Inbox badge counts to update in milliseconds without stalling the daemon, so that archiving, starring, and syncing feel instantaneous.
2. As a heavy email user, I want scrolling down my Inbox, Archive, Sent, or any folder to seamlessly load older messages beyond the first 80 items, so that I can browse my full local mail history without hitting an artificial ceiling.
3. As a heavy email user, I want paginated scrolling to never duplicate or skip messages that share the same second-level timestamp, so that my list stays consistent while paging.
4. As a user switching folders or filters rapidly while a page is loading, I want stale pagination responses to be discarded automatically, so that messages from an old folder never leak into my current view.
5. As a user hovering Split Inbox tabs, focusing the search bar, or watching background sync progress, I want the message list to stay locked at 60/120fps without re-grouping all loaded messages on every hover frame.
6. As a user browsing calendar invites, receipts, drafts, and sync diagnostics, I want date and relative-time formatting to avoid repeated formatter allocations, so that scrolling and switching messages stays low-memory and jitter-free.
7. As a user with macOS Reduce Motion enabled, I want every popover, thread timeline, sync indicator, and toast in Plume Mail to honor my accessibility setting with gentle crossfades instead of sliding or looping animations.
8. As a user interacting with thread timelines, sender dossiers, reply templates, and label pickers, I want hover and press transitions to follow one cohesive, critically damped motion language (`PlumeMotion`), so that the app feels natively crafted.
9. As an English or Simplified Chinese user, I want every UI label and format string to have 100% EN/ZH parity with zero missing keys, broken format specifiers, or dead strings left behind from past refactors.
10. As a maintainer, I want zero non-test `.unwrap()` calls in `plume-gmail` and automated 10k-message query-plan and grouping benchmarks in the test suite, so that performance regressions are caught immediately.

## Implementation Decisions

- **No new surface entrypoints**: Wave 3 is strictly a polish and debt-zero wave. No new sidebar items, settings tabs, toolbar buttons, or modal sheets are added. Pagination loads automatically as the user scrolls near the tail of the list.
- **SQLite migration v9 & PRAGMAs (`plume-store`)**:
  - Add idempotent migration `v9` creating expression and partial indexes tailored to actual hot predicates (`lower(folder_path)`, `snooze_until_ts`, `is_pinned DESC, date_ts DESC, id DESC`, `mail_category`, `is_starred = 1`, `follow_up_at_ts IS NOT NULL`, `needs_reply = 1`, `lower(trim(from_addr))`).
  - Configure `PRAGMA temp_store = MEMORY;` and `PRAGMA cache_size = -16000;` on connection initialization.
  - Consolidate the `messages`-table counts in `smart_folder_counts` into a single `SELECT SUM(CASE WHEN ... THEN 1 ELSE 0 END) ... FROM messages` pass while keeping exact parity with existing count semantics (including `sender_preferences` VIP join/subquery, `starred` distinct dedup, `drafts`, `subscriptions`, `attachments`, `outbox`, `temp_aliases`).
  - Append `, id DESC` to `list_messages` `ORDER BY` so `LIMIT/OFFSET` pagination is strictly deterministic when multiple messages share the same `date_ts`.
- **Pagination & Cached Grouping (`PlumeClient`, `AppStore`, `MessageListView`, `PlumeModels`)**:
  - Extend `PlumeClient.listMessages` with `offset: Int = 0` (sent as `offset` in `messages.list` JSON-RPC params).
  - Track `hasMoreMessages: Bool` and `isLoadingMoreMessages: Bool` in `AppStore` with a page size constant (e.g., `80`), generation counter protection, and ID-based deduplication when appending pages. Reset pagination state on view/filter/search/reload changes.
  - Compute and cache `dateSections: [MessageDateSection<MessageSummary>]` in `AppStore` whenever `messages` is updated (and refresh cleanly if the calendar day rolls over), so `MessageListView.body` reads a precomputed array instead of re-bucketing on every hover/focus tick.
  - Precompute `startOfToday`, `startOfYesterday`, and `startOfWeekWindow` once per `groupItems` / `groupMessages` call in `MessageDateGroup`.
  - Introduce thread-safe cached formatters in model helpers (`CalendarModels`, `ComposeModels`, `ProductivityModels`, `MessageExportHelper`) and view helpers (`Theme`, `StorageAndSyncHealthView`).
- **Motion & Localization Hygiene (`PlumeApp/Views`, `PlumeModels/Resources`)**:
  - Audit and update `ThreadTimelineView`, `SenderDossierPopover`, `ReplyTemplatesPopover`, `StorageAndSyncHealthView`, `SyncProgressViews`, `LabelPickerPopover`, and `MainSplitView` so every `withAnimation`, `.animation`, and `.transition` respects `@Environment(\.accessibilityReduceMotion)` via `PlumeMotion.adaptive`, `PlumeMotion.perform`, `PlumeMotion.revealTransition`, or `PlumeMotion.scaleRevealTransition`.
  - Audit `Localizable.strings` (EN & ZH-Hans) against all static and dynamic `L10n` call sites, removing only provably orphaned keys while keeping all dynamic key families intact.
- **Strict workspace invariants**: Preserve `#![forbid(unsafe_code)]` across all Rust crates and zero third-party Swift dependencies.

## Testing Decisions

- **Rust (`plume-store`, `plume-gmail`)**:
  - Seed a 10,000-message SQLite test database covering Inbox (all 5 categories + VIP + pinned + snoozed + needs_reply + follow_up + OTP), Starred, Drafts, Sent, Archive, Trash, and Subscriptions.
  - Assert `smart_folder_counts` returns exact expected counts across all 16 fields and verify `EXPLAIN QUERY PLAN` uses the new v9 indexes (no full table scan on Unified Inbox `list_messages`).
  - Assert `list_messages` pagination across multiple pages with identical `date_ts` produces zero duplicates and zero gaps.
  - Verify `plume-gmail` MIME content-type fallback handles invalid MIME strings gracefully without panicking.
- **Swift (`PlumeAppTests`)**:
  - Unit test `AppStore` incremental pagination state transitions (initial load, `loadMoreMessages` append + dedup, `hasMoreMessages` exhaustion when returned count < page size, stale generation cancellation on folder switch, reset on search/filter change).
  - Unit test `MessageDateGroup.groupMessages` correctness and fast execution on 10,000 synthetic messages, plus cached formatter EN/ZH output parity across `CalendarModels`, `ComposeModels`, `ProductivityModels`, and `MessageExportHelper`.
  - Unit test `Localizable.strings` EN/ZH 100% key parity, format-specifier parity (`%@`, `%lld`, `%d`), and non-empty values; verify `PlumeMotion` reduced-motion contract.
- **Visual UI-QA**:
  - For tickets marked `needs_ui_qa: true`, verify Light/Dark × EN/ZH screenshots via Zero-Hijack Peekaboo (`--demo`) and `decision-gate` (`ui-qa`) to confirm zero visual regressions in the message list, thread timeline, popovers, and Settings → Connection diagnostics.

## Out of Scope

- Adding any new UI features, tabs, settings controls, or sidebar entries.
- Changing remote protocol sync algorithms (IMAP/Gmail/Graph/JMAP network wire logic).
- Rewriting `MessageListView` from SwiftUI `List` to custom `NSTableView` AppKit bridging (staying pure SwiftUI).

## Further Notes

- All 3 tickets have strictly disjoint `owned_paths` so they can be implemented in parallel without merge conflicts.
- `relativeTimeString(for:localeCode:)` keeps its exact function signature so internal caching in Ticket 3 does not affect callers in Ticket 2.
