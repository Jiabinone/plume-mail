# Wave 6: Panic-Free Daemon/CLI Hardening, Crash-Safe Unix Socket Transport & UI Polish

## Problem Statement

Across recent feature waves (Storage & Sync Health, Offline Mutation Queue, Compose Contacts & Markdown, Domain Trust & Privacy Control Center, and Triage Undo), Plume Mail gained rich end-to-end capabilities while accumulating three concrete reliability and polish gaps that affect heavy daily users:

1. **Residual panic paths, unbounded Unix socket framing, and stale sync worker signatures in Rust**:
   - Production JSON-RPC dispatch handlers, CLI command builders, and Gmail/SMTP attachment MIME fallbacks still contain non-test `.unwrap()` calls that could panic on unexpected serialization or MIME edge cases.
   - The daemon's local Unix domain socket handler reads lines with an unbounded line reader (unlike the HTTP router, which enforces a request body limit), and its event-stream heartbeat timer does not skip missed ticks after macOS sleep/wake.
   - The background sync worker signature tracks only IMAP host/port/user/proxy/idle/interval, omitting TLS mode and JMAP/OAuth endpoint fields, so editing those account settings does not immediately trigger a worker restart.
2. **Mac client Unix socket transport fragility and FD hygiene**:
   - The Swift local Unix socket transport does not set `SO_NOSIGPIPE`, does not retry `EINTR` on `read`/`write`, enforces no socket read/write timeouts or response size cap on RPC calls, and does not interrupt blocking `read()` calls when the Swift event stream is cancelled (e.g., when switching between local socket and remote node), risking `SIGPIPE` termination, wedged GCD threads, or leaked file descriptors.
   - The local daemon launcher duplicates a log `FileHandle` for stdout/stderr redirection without explicitly closing the parent handle after process launch.
3. **Sidebar offline queue truncation, uncancelled focus timers, and subview motion/formatter drift**:
   - At default macOS sidebar width, the mixed offline queue pill (showing both pending and failed counts alongside the Inspect action) truncates its status text in both English and Simplified Chinese.
   - Several subviews and popovers still invoke raw `withAnimation` calls that bypass `@Environment(\.accessibilityReduceMotion)`, allocate fresh `RelativeDateTimeFormatter` instances on every SwiftUI render pass, or schedule uncancelled `DispatchQueue.main.asyncAfter` focus closures that can fire after a sheet or command palette has already been dismissed.

## Solution

Execute a strict **Polish & Zero-Debt Wave** with **zero new surface UI entrypoints**, hardening transport reliability from Rust daemon to Swift client and eliminating remaining layout, lifecycle, formatter, and motion-accessibility rough edges:

1. **Panic-Free Rust RPC/CLI/MIME & Bounded Socket/Sync Hardening**: Replace all remaining non-test `.unwrap()` calls in daemon RPC dispatch, CLI command/output serialization, and Gmail/SMTP attachment MIME fallbacks with structured error propagation; enforce a 16 MiB bounded line reader and `MissedTickBehavior::Skip` heartbeats on the Unix domain socket; and expand `WorkerSignature` so TLS mode, JMAP URL, and OAuth provider/email updates restart the account sync worker immediately.
2. **Crash-Safe Swift Unix Socket Transport & Daemon Launcher FD Hygiene**: Enable `SO_NOSIGPIPE`, `EINTR` retry loops, RPC read/write timeouts, a 16 MiB frame ceiling, and structured `Task` cancellation (`Darwin.shutdown(fd, SHUT_RDWR)`) on the Swift Unix socket RPC and event runners; close the parent process's duplicated daemon log `FileHandle` immediately after spawning the local daemon.
3. **Sidebar Pill Layout Fix, Cancellable Focus Tasks & Subview Motion/Formatter Polish**: Redesign the compact sidebar offline queue pill so mixed pending/failed counts and the inspect action never truncate at default sidebar width in EN or ZH; replace per-render `RelativeDateTimeFormatter` allocations in Connection settings cards with a shared locale-aware cached helper; unify remaining popover/timeline/settings animations under `PlumeMotion.adaptive` / `PlumeMotion.perform` with full Reduce Motion compliance; and replace raw `DispatchQueue.main.asyncAfter` focus calls in Command Palette and Daily Briefing with lifecycle-cancelled SwiftUI tasks.

## User Stories

1. As a heavy daily user, I want the Plume daemon and CLI to never panic on malformed attachment MIME types or serialization edge cases, so that background sync, sending, and agent automation stay rock-solid.
2. As a security-conscious user running Plume locally, I want the daemon's Unix domain socket to reject oversized or unterminated frames with a clean JSON-RPC error instead of consuming unbounded RAM, so that a buggy local client cannot starve my Mac.
3. As a macOS laptop user waking my machine from sleep, I want the daemon event stream to skip stale missed heartbeat ticks instead of bursting redundant heartbeat frames, so that reconnection after wake is smooth and quiet.
4. As a user updating an account's TLS mode, JMAP URL, or OAuth identity in Settings, I want the background sync worker to restart immediately with the new configuration, so that changes take effect without restarting the daemon.
5. As a macOS user whose local daemon restarts or reloads, I want `PlumeApp` to handle broken Unix socket pipes gracefully via `SO_NOSIGPIPE` instead of crashing with `SIGPIPE`.
6. As a macOS user switching between local daemon mode and a remote Docker node, I want the local Unix event stream to unblock and close its socket descriptor immediately on cancellation, so that no background threads or file descriptors leak.
7. As a user experiencing a momentarily stalled daemon RPC, I want local Unix socket requests to fail cleanly after a bounded timeout instead of hanging a worker thread indefinitely.
8. As a user with pending and failed items in the offline mutation queue, I want the sidebar offline queue indicator to remain fully readable without mid-word truncation at default sidebar width in both English and Simplified Chinese.
9. As a user with macOS Reduce Motion enabled, I want hover and scroll transitions in the thread timeline, sender dossier popover, reply templates popover, and storage diagnostics banner to respect my accessibility preference.
10. As a user rapidly opening and dismissing the Command Palette (`⌘K`) or Daily Briefing sheet, I want focus restoration to be tied to view lifecycle cancellation so stale delayed closures never steal focus after dismissal.
11. As a user inspecting Sync Health and Offline Queue status in Settings → Connection, I want relative timestamps to reuse cached locale-aware formatters instead of allocating new `RelativeDateTimeFormatter` instances on every SwiftUI redraw.

## Implementation Decisions

- **Strictly zero new surface UI entrypoints**: No new sidebar items, tabs, sheets, toolbar buttons, or settings controls are introduced. All improvements are internal hardening, layout/truncation fixes, lifecycle hygiene, and motion-accessibility compliance.
- **Rust daemon, CLI, and MIME hardening**:
  - Maintain workspace-wide `#![forbid(unsafe_code)]`.
  - Introduce a concise `ok_serialized` helper in RPC dispatch so every `serde_json::to_value` error returns a structured internal JSON-RPC error instead of panicking.
  - Propagate serialization errors cleanly via `Result` across CLI request building and JSON output printing.
  - Replace the nested `.unwrap()` in Gmail and SMTP attachment MIME content-type parsing with a fallible fallback to `application/octet-stream` mapped to `CoreError::Protocol`.
  - Implement a bounded async line reader (16 MiB cap) for the Unix socket client loop that returns `ERR_INVALID_REQUEST` and closes the connection cleanly if a frame exceeds the limit, while recovering gracefully from invalid JSON on normal-sized lines.
  - Configure the Unix socket event-stream heartbeat interval with `MissedTickBehavior::Skip`.
  - Expand the background sync worker's `WorkerSignature` to include IMAP TLS mode, JMAP endpoint URL, and OAuth provider/email so configuration edits trigger clean worker reconciliation.
- **Swift Unix socket transport & daemon launcher**:
  - Maintain zero third-party Swift dependencies.
  - Configure `SO_NOSIGPIPE` on every connected Unix domain socket descriptor.
  - Wrap `Darwin.read` and `Darwin.write` in `EINTR`-safe loops, enforce a 16 MiB response cap, and set `SO_RCVTIMEO` / `SO_SNDTIMEO` (e.g., 60 seconds) on RPC sockets.
  - Protect the active file descriptor in the Unix event runner with a lock so `cancel()` (wired via `withTaskCancellationHandler` in `PlumeClient`) immediately calls `Darwin.shutdown(fd, SHUT_RDWR)` to unblock `read()` and release the descriptor and thread deterministically.
  - Close the parent process's `daemon.log` `FileHandle` immediately after `Process.run()` (and on error) in the daemon launcher.
- **macOS SwiftUI layout, focus lifecycle, formatter caching & motion polish**:
  - Update the sidebar offline queue indicator in `SyncProgressViews` to a clean, truncation-free compact layout at default sidebar width (216pt) for all three states (pending-only, failed-only, mixed pending + failed) in both EN and ZH, keeping full accessibility labels and hover tooltips.
  - Share a lightweight, locale-keyed cached `RelativeDateTimeFormatter` helper for Settings → Connection diagnostics and offline queue rows instead of instantiating formatters during SwiftUI body evaluation.
  - Route remaining raw animations in `StorageAndSyncHealthView`, `ThreadTimelineView`, `SenderDossierPopover`, and `ReplyTemplatesPopover` through `PlumeMotion.adaptive` / `PlumeMotion.perform` using `@Environment(\.accessibilityReduceMotion)`.
  - Replace `DispatchQueue.main.asyncAfter` focus calls in `InboxBriefingSheet` and `CommandPaletteView` with structured SwiftUI `.task` / cancellable `Task` blocks that check `Task.isCancelled`.

## Testing Decisions

- **Test behavior at public/transport seams, not private internals**:
  - **Rust**: Integration/unit tests on a real temporary Unix domain socket verifying valid JSON-RPC roundtrip, oversized frame rejection (`ERR_INVALID_REQUEST` + clean close), and malformed JSON recovery; Gmail and SMTP MIME builder tests with malformed attachment `content_type` strings confirming safe `application/octet-stream` fallback; and sync worker signature tests confirming TLS/JMAP/OAuth changes alter the signature.
  - **Swift (`PlumeClient` & `DaemonLauncher`)**: Unit tests spinning up an isolated local `AF_UNIX` listener in Swift to verify RPC roundtrip, timeout on a silent server, oversized frame rejection, broken-pipe (`SIGPIPE`-free) error handling, and immediate `AsyncStream` cancellation unblocking `UnixEventRunner`.
  - **Swift (`PlumeApp` UI polish)**: Unit tests verifying the cached relative-time formatter across EN/ZH locales and past/future intervals, plus offline queue sidebar summary state formatting; Zero-Hijack Peekaboo visual QA (`decision-gate` `ui-qa`) across Light/Dark × EN/ZH verifying zero truncation on the sidebar offline queue pill in `--demo` mode and crisp rendering of Settings → Connection.

## Out of Scope

- Adding any new user-facing features, settings controls, or navigation entrypoints.
- SQLite schema migrations, 10k-message pagination, or `Localizable.strings` key pruning (covered by prior/blacklisted scopes).
- Changing remote mail protocol wire sync semantics (IMAP/Gmail/Graph/JMAP).

## Further Notes

- All three tickets have strictly disjoint `owned_paths` so they can be developed, tested, and verified in parallel without merge conflicts.
- Tickets 1 and 2 are non-UI backend/transport hardening (`needs_ui_qa: false`); Ticket 3 touches visible SwiftUI views (`needs_ui_qa: true`) and must pass Zero-Hijack `decision-gate` visual verification.
