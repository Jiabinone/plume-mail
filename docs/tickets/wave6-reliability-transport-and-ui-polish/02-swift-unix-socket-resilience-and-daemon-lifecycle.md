# 02: Crash-Safe Unix Socket Transport (`SO_NOSIGPIPE`, Timeouts, `EINTR`, Cancellation) & Daemon Log FD Hygiene

**What to build:** Harden the macOS Swift client's local Unix domain socket transport so broken pipes can never terminate the app with `SIGPIPE`, interrupted syscalls retry cleanly, stalled RPCs fail cleanly on timeout with a bounded response cap, cancelled event streams unblock and close their sockets immediately without leaking threads or file descriptors, and the daemon launcher closes its parent log `FileHandle` after spawning.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Acceptance Criteria

- [ ] **Crash-safe `AF_UNIX` socket configuration & I/O loops (`apple/Sources/PlumeClient/UnixSocketRunners.swift`)**:
  - Enable `SO_NOSIGPIPE` on every connected Unix domain socket descriptor so a daemon restart or peer disconnect returns `EPIPE` as a Swift error instead of delivering `SIGPIPE`.
  - Retry `Darwin.read` and `Darwin.write` loops when interrupted by signals (`errno == EINTR`).
  - Configure bounded `SO_RCVTIMEO` and `SO_SNDTIMEO` timeouts on `UnixRpcRunner` (e.g., 60s default, configurable for fast unit testing) so a stalled server never wedges a GCD thread indefinitely.
  - Enforce a 16 MiB maximum frame size on Unix socket RPC and event reads so an unterminated or runaway stream fails cleanly instead of exhausting memory.
- [ ] **Deterministic `UnixEventRunner` cancellation (`UnixSocketRunners.swift` & `PlumeClient.swift`)**:
  - Protect the live socket descriptor in `UnixEventRunner` with a thread-safe lock (`NSLock`) and expose a `cancel()` method that marks cancellation and calls `Darwin.shutdown(fd, SHUT_RDWR)` if connected, immediately unblocking `Darwin.read`.
  - Wire `PlumeClient.streamUnixEvents` with `withTaskCancellationHandler` so cancelling the `AsyncStream` (e.g., switching to Remote Node mode or tearing down the store) invokes `runner.cancel()` and exits cleanly with zero leaked FDs or blocked threads.
- [ ] **Daemon launcher log FD hygiene (`apple/Sources/PlumeApp/Services/DaemonLauncher.swift`)**:
  - Close the parent process's `daemon.log` `FileHandle` immediately after `Process.run()` succeeds (or if `Process.run()` throws), letting the child daemon own its inherited descriptor without leaking an open FD in `PlumeApp`.
- [ ] **Automated verification**:
  - Add `apple/Tests/PlumeAppTests/UnixSocketResilienceTests.swift` using a real temporary local `AF_UNIX` listener to test: valid RPC roundtrip, clean timeout against a silent server, oversized frame rejection, broken-pipe (`SIGPIPE`-free) error handling, and rapid `UnixEventRunner` / `subscribeEvents()` cancellation unblocking within < 1 second.
  - Zero third-party Swift dependencies; `swift test --package-path apple` passes cleanly.
