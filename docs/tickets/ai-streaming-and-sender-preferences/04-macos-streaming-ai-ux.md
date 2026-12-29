# 04: macOS Live Streaming AI Summary & Streaming Draft Reply UX

**What to build:** Render live streaming AI summaries in the Reading Pane and live streaming AI reply drafts in the Compose window via the existing `DaemonEvent` push stream (supporting both local Unix socket and remote HTTP SSE), with crisp cancellation (`Stop` / `Esc` / switching emails), zero cross-message chunk leakage, and Reduce Motion compliance.

**Blocked by:** 03: End-to-End AI Streaming Engine — Provider SSE/ACP, Daemon EventBus & Cancellation

**Status:** done

- [x] Swift `DaemonEvent` decodes `ai_stream_delta`, `ai_stream_completed`, and `ai_stream_error`, and `PlumeAPIClient` exposes `aiSummarizeStream`, `aiDraftReplyStream`, and `aiCancelStream`, verified via unit and real local Unix-socket contract tests.
- [x] Reading Pane AI card streams progressive TL;DR and bullet points smoothly from token #1 using the shared incremental summary parser, shows a restrained Stop button during generation, respects `accessibilityReduceMotion`, and cancels cleanly on `Esc` or message switch with zero stale chunks leaking across emails.
- [x] Triggering AI Draft Reply (via quick-intent popover presets, custom one-line instruction, or `⌥⌘R`) opens the Compose window immediately with recipients and subject prefilled and streams the reply body live; a compact footer status/Stop pill allows halting at any moment, and typing manually in the editor cleanly yields control without overwriting user edits.
- [x] Network/provider mid-stream errors leave the UI recoverable with a clear error banner and Retry action, never an infinite spinner.
- [x] All EN/ZH localization keys pass parity and zero-orphan guards (Zero-Hijack macOS screenshots & `decision-gate --preset ui-qa` verified in Ticket 05).
