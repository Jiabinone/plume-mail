# Wave 12: Timeout Hardening, AppStore Concurrency/Motion Hygiene & Sidebar Footer Polish

## Problem Statement

Heavy daily email users rely on Plume Mail to stay responsive, predictable, and visually crisp under flaky networks, rapid keyboard triage, and macOS accessibility settings. A targeted Wave 12 codebase and UI-QA audit surfaced three concrete, non-feature polish gaps:

1. **Unbounded network/DNS/loopback waits in Rust HTTP & OAuth paths**:
   - The shared OAuth/Gmail/Graph HTTP client and the JMAP HTTP client configure a 30-second total request timeout without a distinct TCP/TLS connect timeout, causing dead hosts or broken proxies to stall longer than necessary.
   - The OAuth2 loopback callback listener applies a timeout to `accept()`, but performs the subsequent HTTP request read without a timeout and fails the entire authorization flow if the browser opens a 0-byte speculative connection or requests `/favicon.ico` before delivering the callback.
   - RFC 8058 one-click unsubscribe performs DNS resolution without a timeout, builds its HTTP client without a connect timeout, and reads non-2xx error response bodies without a byte cap.
2. **Rapid-navigation detail races and Reduce Motion bypasses in macOS state management**:
   - Rapid `j`/`k` message switching or overlapping local/remote detail loads can race in `AppStore`, allowing a stale response or delayed error from a previously selected message to flash an error banner or race against the newly selected message.
   - Twenty-one state-driven `withAnimation(...)` calls in `AppStore` (sync banners, error banners, message removals, undo toast) bypass `shouldReduceMotion`, even though macOS Reduce Motion is enabled.
   - The sync-activity auto-dismiss timer task captures `AppStore` strongly instead of weakly.
3. **Sidebar footer overlap with scrolling rows**:
   - In the sidebar's bottom safe-area inset, only the engine status strip carries a translucent/solid backdrop, leaving the sync-activity and offline-queue pill bar floating transparently above the scrolling sidebar list. Under default window heights, scrolling rows such as *Attachments* and *Temp Mail* bleed directly behind the offline-queue / sync-error pill, creating visual clutter and clipping artifacts flagged by UI QA.

## Solution

Deliver a strictly scoped **Polish & Cleanup** wave (zero new surface feature entries, zero new dependencies, `#![forbid(unsafe_code)]` preserved) across three independent, non-overlapping slices:

1. **Rust OAuth/JMAP/Unsubscribe Hardening**: Add explicit connect timeouts to the shared OAuth/Gmail/Graph and JMAP HTTP clients, enforce a deadline-bounded read loop in the OAuth2 loopback listener that gracefully ignores empty preconnects and `/favicon.ico`, and bound DNS lookup, connect timeout, and error-body size for RFC 8058 one-click unsubscribe.
2. **AppStore Detail Race Guard, Weak Timers & Reduce Motion Compliance**: Introduce a monotonic detail-load generation counter in `AppStore` to suppress stale detail responses and stale errors, route all `AppStore` animations through `PlumeMotion.perform(..., reduceMotion: shouldReduceMotion)`, and switch the sync-dismiss timer to weak capture with clean cancellation.
3. **Docked Sidebar Footer Backdrop Polish**: Wrap the entire sidebar bottom safe-area footer (both the sync/offline-queue indicator and the engine status strip) in a unified, clipped surface with a crisp top hairline divider and proper Reduce Transparency fallback so scrolling sidebar rows never bleed behind footer banners.

## User Stories

1. As a user signing in with Google or Microsoft OAuth2, I want the loopback callback listener to ignore browser preconnects and `/favicon.ico` requests and time out stalled reads, so that OAuth sign-in never flakes or hangs.
2. As a user syncing Gmail, Graph, or JMAP accounts over an unstable network or proxy, I want unreachable endpoints to fail fast at connect time, so that background sync workers recover promptly.
3. As a user clicking one-click unsubscribe on a newsletter, I want slow DNS servers or oversized error responses to be bounded, so that the daemon never hangs or spikes memory.
4. As a keyboard-first user pressing `j`/`k` rapidly through my inbox, I want stale message-detail fetches and errors from previously visited messages to be discarded, so that the reader pane and error banner always reflect the currently selected email.
5. As a macOS user with Reduce Motion enabled, I want all AppStore-driven state transitions (sync activity, error toasts, triage removals) to respect Reduce Motion, so that motion stays calm and accessible everywhere.
6. As a user viewing the sidebar when offline-queue or sync-status banners are visible, I want the bottom footer to sit on a unified solid/material surface separated by a crisp hairline, so that *Attachments* and *Temp Mail* rows never visually collide with the banner.

## Implementation Decisions

- **Rust HTTP & OAuth timeout constants**:
  - `plume-oauth` shared HTTP client (`build_http_client`) adds a 15-second `connect_timeout` alongside its existing 30-second request timeout.
  - `plume-oauth` loopback callback (`accept_loopback_code`) tracks an overall deadline `Instant::now() + timeout`, bounds each socket read to the remaining deadline (capped at 5 seconds per connection), ignores 0-byte EOF probes, responds `404 Not Found` to `/favicon.ico` and continues waiting for the actual OAuth redirect.
  - `plume-jmap` adds a 15-second `connect_timeout` alongside its existing 30-second request timeout.
  - `plume-daemon` RFC 8058 unsubscribe wraps `tokio::net::lookup_host` in a 5-second timeout, adds a 5-second `connect_timeout`, and caps non-success error-body reading to 4 KiB (preserving UTF-8 safety when truncating).
- **AppStore concurrency & motion hygiene**:
  - Add a monotonic `loadMessageDetailGeneration` counter in `AppStore` (paralleling `loadMessagesGeneration`). Check both generation and `selectedMessageId == id` after reading the message, after fetching the thread, and inside the `catch` error path before updating `statusError` or showing an error toast.
  - Replace all raw `withAnimation(...)` calls in `AppStore` with `PlumeMotion.perform(..., reduceMotion: shouldReduceMotion)` so Reduce Motion is honored uniformly.
  - Update `scheduleSyncActivityDismiss` to capture `[weak self]` and ensure disconnect/reset paths cancel transient timer tasks.
- **Sidebar docked footer surface**:
  - Move the top 1pt subtle border and the unified footer backdrop (`.ultraThinMaterial`, or solid `palette.canvasSidebar` when `reduceTransparency` is enabled) to enclose the entire `sidebarFooter` stack (including `SidebarSyncActivityBar`), preventing scroll-view content from bleeding behind the offline-queue or sync-activity pills.
  - Keep internal spacing between `SidebarSyncActivityBar` and the engine-status row clean and free of duplicate dividers across Light/Dark and EN/ZH locales.

## Testing Decisions

- **Rust tests**: Test external behavior with real local loopback `TcpListener` sockets (no mocks of internal functions):
  - OAuth loopback listener ignoring 0-byte preconnect + `/favicon.ico` then succeeding on the real callback, and timing out cleanly on a silent connected client.
  - JMAP client builder accepting valid config and rejecting invalid proxy URLs.
  - RFC 8058 unsubscribe error-body capping and timeout behavior against local loopback HTTP servers.
- **Swift tests**:
  - Unit tests verifying `AppStore` detail-load generation guard behavior and `PlumeMotion.perform` Reduce Motion handling.
  - Unit tests verifying sidebar footer / offline-queue presentation consistency in EN and ZH.
- **Visual QA**:
  - Zero-Hijack Peekaboo capture + `decision-gate` (`ui-qa`) across Light/Dark and EN/ZH in `--demo` mode verifying the sidebar footer renders cleanly with zero overlap over *Attachments* / *Temp Mail* and `visual_craft >= 3.2/4`.

## Out of Scope

- Adding any new UI screens, toolbar buttons, settings controls, CLI subcommands, or RPC endpoints.
- SQLite schema/index changes or 10k-message pagination refactors (blacklisted from Wave 3).
- Modifying demo email copy or adding new localization keys unless strictly required for a bug fix.
