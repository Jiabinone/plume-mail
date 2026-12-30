# Wave 9: Transport Timeout Hardening, Bounded Memory Hygiene & View Polish

## Problem Statement

After eight evolution waves, Plume Mail's core feature surface is rich and tested, yet targeted codebase inspection uncovered subtle reliability, long-session memory, and UI hygiene defects that degrade daily stability for heavy email users:

1. **Unbounded network/RPC waits & sleep-wake tick storms in the Rust engine**:
   - Direct TCP connections and HTTP CONNECT / SOCKS5 proxy handshakes lack explicit timeouts, allowing dead networks or stalled proxies to freeze sync workers.
   - IMAP TLS handshakes, NetEase RFC 2971 `ID` commands, and nine `session.logout()` call sites omit timeouts, so a stalled IMAP server can hang sync or mutation tasks indefinitely.
   - Outgoing SMTP transport does not configure an explicit send timeout, risking a wedged outbox queue worker on silent SMTP stalls.
   - The daemon scheduler's 1-second outbox tick and 15-second maintenance tick use Tokio's default `Burst` missed-tick behavior, causing a burst storm of back-to-back ticks after macOS sleep/wake.
   - The `plume` CLI uses a bare `reqwest::Client::new()` (no timeouts) for remote HTTP RPC and an unbounded, timeout-free `read_line` for local Unix socket RPC, contradicting the 16 MiB + 60s hardening already applied to the daemon and Swift client.
2. **Unbounded in-memory caches and per-call formatter churn in Swift**:
   - `AppStore` stores translated email bodies, cached attachment URLs, quick-reply drafts, and undo-send draft snapshots in unbounded dictionaries that grow monotonically across long desktop sessions.
   - `PlumeModels` instantiates fresh `DateFormatter()` objects on every call across calendar invite rendering, export metadata, compose scheduling, and productivity formatting.
3. **Residual view-level formatter, Reduce Motion, and async dispatch rough edges**:
   - The scheduled/outbox message detail view still instantiates a fresh `RelativeDateTimeFormatter()` inline instead of reusing `PlumeRelativeTimeFormatter`.
   - The indeterminate sync progress bar starts a `repeatForever` animation on appear without handling live `accessibilityReduceMotion` toggles cleanly.
   - Remaining `DispatchQueue.main.async` responder-focus callbacks in compose and quick-reply views need defensive window/view lifecycle guards so closed windows or torn-down editors cannot touch stale responders.

## Solution

Execute a strictly polish-and-zero-defect wave with **zero new surface feature entry points**:

1. **Rust Transport, Scheduler & CLI Hardening**: Bound every TCP/proxy/TLS/IMAP-logout/SMTP/CLI RPC network wait with deterministic timeouts and 16 MiB CLI Unix response framing, and switch daemon scheduler intervals to `MissedTickBehavior::Skip`.
2. **Swift Bounded State Caches & Formatter Pooling**: Introduce a tiny zero-dependency LRU `BoundedCache` for `AppStore`'s four session caches and a lock-protected `PlumeDateFormatterPool` shared across `PlumeModels` formatters.
3. **SwiftUI View Hygiene & Motion Polish**: Reuse `PlumeRelativeTimeFormatter` in message detail, make indeterminate progress Reduce Motion live-reactive, guard remaining main-queue responder dispatches against torn-down windows/views, and verify EN/ZH Light/Dark rendering via Zero-Hijack UI QA.

## User Stories

1. As a heavy email user on flaky Wi-Fi or corporate proxies, I want IMAP/SMTP/proxy connections and IMAP `LOGOUT` handshakes to time out cleanly instead of hanging forever, so that my inbox sync and outbox sending recover promptly.
2. As a MacBook user who closes and opens my laptop daily, I want the daemon scheduler to skip missed ticks after wake rather than bursting hundreds of back-to-back ticks, so that CPU and battery stay calm on wake.
3. As an AI Agent or CLI user invoking `plume --json`, I want both HTTP and local Unix socket RPC calls to fail fast on timeouts and reject oversized frames above 16 MiB, so that automation scripts never hang or exhaust memory.
4. As a user who keeps Plume Mail open for days while reading, translating, and replying to hundreds of emails, I want in-memory translation, attachment URL, quick-reply, and undo-send caches to stay strictly bounded, so that memory usage remains flat.
5. As a user browsing calendar invites, exporting messages, or opening scheduled outbox items, I want date and relative-time formatting to reuse cached formatters, so that scrolling and rendering stay crisp without ICU allocation churn.
6. As a user with macOS Reduce Motion enabled (or toggling it mid-session), I want indeterminate sync progress bars and detail view transitions to respect Reduce Motion immediately with no leaked repeating animations.
7. As a user rapidly opening and closing Compose windows or switching messages while using Quick Reply, I want focus callbacks to safely no-op if the window or editor has been torn down, so that focus never glitches or crashes.

## Implementation Decisions

- **Strict Polish Scope**: No new UI entry points, no new RPC methods, no schema migrations, no third-party Swift packages, and full compliance with Rust `#![forbid(unsafe_code)]`.
- **Rust Timeouts & Framing**:
  - Proxy/direct TCP connect timeout defaults to 15s (with an internal `_with_timeout` seam for sub-second unit tests against local listeners).
  - IMAP TLS handshake timeout = 15s; NetEase `ID` command timeout = 10s; unified IMAP `LOGOUT` timeout helper = 3s applied across all logout sites.
  - SMTP transport configures explicit 30s timeout via `lettre`'s transport builder.
  - Daemon scheduler sets `MissedTickBehavior::Skip` on both `fast_tick` and `slow_tick`.
  - CLI HTTP client configures 10s connect timeout and 60s request timeout; CLI Unix socket RPC enforces 60s I/O timeout and a 16 MiB maximum response line length (matching daemon/Swift limits) using a bounded line reader.
- **Swift Bounded Cache & Formatter Pool**:
  - `BoundedCache<Key: Hashable, Value>` uses a deterministic bounded-capacity LRU eviction policy (zero external dependencies, `Sendable` when `Key`/`Value` are `Sendable`). Capacities: `translationCache` = 64, `cachedAttachmentURLs` = 128, `quickReplyDrafts` = 64, `sentDraftCache` = 32.
  - `PlumeDateFormatterPool` uses `NSLock`-guarded caching keyed by locale, timezone, calendar identifier, format/template, and date/time styles with an upper bound on cached entries so pathological timezone/locale permutations cannot grow unboundedly.
- **SwiftUI View Hygiene**:
  - Message detail scheduled-send relative timestamp uses `PlumeRelativeTimeFormatter.string(for:relativeTo:localeCode:unitsStyle: .short)`.
  - `IndeterminateProgressBar` resets `pulseActive` and avoids launching `repeatForever` when `reduceMotion` is true, including live `.onChange(of: reduceMotion)`.
  - Compose and Quick Reply `DispatchQueue.main.async` responder-focus callbacks guard against nil/closed windows and detached text views.

## Testing Decisions

- **Rust Unit & Integration Tests**:
  - Test TCP/proxy timeout against a local TCP listener that accepts and stalls without replying.
  - Test CLI Unix socket bounded reader rejecting >16 MiB lines and timing out against a stalled Unix listener.
  - Test SMTP builder timeout configuration and IMAP logout timeout helper behavior.
  - Run `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings`.
- **Swift Unit Tests**:
  - `CacheAndFormatterPoolTests`: test `BoundedCache` LRU eviction, capacity 0/1 edge cases, `removeAll(where:)`, and `PlumeDateFormatterPool` concurrent thread-safety + locale/timezone output parity across calendar, export, compose, and productivity helpers.
  - `Wave9ViewHygieneTests`: test `PlumeRelativeTimeFormatter` short-style EN/ZH output and view hygiene regressions.
  - Run `swift test --package-path apple`.
- **Visual & Interactive UI QA**:
  - Ticket 03 sets `needs_ui_qa: true`; verify main split view, message detail (including scheduled/outbox view), and compose window at default 660px width across Light/Dark and EN/ZH-Hans using Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Any new user-facing features, settings panels, or toolbar buttons.
- SQLite schema or index restructuring and 10k-message pagination changes (explicitly blacklisted from Wave 3).
- Aliases, scoped RAG, in-message find, compose pre-flight guard, raw source inspector, and CLI JSON parity expansions (explicitly blacklisted from Waves 7–8).

## Further Notes

- All three tickets have strictly disjoint `owned_paths` so they can be implemented and verified cleanly in parallel without merge conflicts.
