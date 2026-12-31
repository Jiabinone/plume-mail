# Sent Mail Reply-Tracking Radar & One-Click Nudge Bar

## Problem Statement

Heavy email users frequently switch to the **Sent** smart view (`--view sent`) to answer one critical question: *"Which emails I sent are still waiting for a reply, and which ones have gone stale?"* While Plume Mail provides dedicated triage bars for Follow-Up (`FollowUpRadarBarView`) and Snoozed (`SnoozedQueueBarView`), the **Sent** view is currently a flat, passive chronological list with no reply-status classification, no filter for unanswered sent emails, and no one-click way to start tracking a follow-up or send a polite nudge.

## Solution

Add a lightweight, pure-Swift **Sent Reply-Tracking Radar** bar to `--view sent`, plus rich demo Sent messages so the workflow is immediately interactive in `--demo --view sent`:

1. **Sent Reply Radar Engine (`apple/Sources/PlumeModels/SentReplyRadarEngine.swift`)**:
   - Classifies each `MessageSummary` in the Sent view into `SentReplyStatus`:
     - `.replied`: `threadCount > 1` (indicates thread activity beyond the single sent message)
     - `.tracking`: `followUpAtTs != nil` (user is already tracking a follow-up reminder)
     - `.awaitingOverdue`: no reply signal and sent more than `overdueThresholdHours` (default 48h) ago
     - `.awaitingRecent`: no reply signal and sent within the last 48h
   - Computes `SentReplyRadarSummary` with counts for `all`, `awaiting` (`awaitingOverdue + awaitingRecent`), `overdue`, `tracking`, and `replied`.
   - Supports `SentReplyRadarFilter` (`.all`, `.awaiting`, `.tracking`, `.replied`) and `SentReplyRadarSort` (`.oldestUnanswered`, `.newestSent`).
   - Provides `buildNudgeDraft(for:localeCode:)` generating a concise, polite contextual follow-up subject (`Re: ...`) and body in EN / ZH-Hans.
2. **Atelier Triage Bar UI (`apple/Sources/PlumeApp/Views/SentReplyRadarBarView.swift`)**:
   - Shown at the top of `MessageListView` when `store.selection == .smart(.sent)` and `!store.messages.isEmpty`.
   - Uses a horizontally scrollable pill strip (avoiding label truncation in narrow 300pt list columns) for `All / Awaiting / Tracked / Replied` with live counts, plus a sort toggle (`Oldest Unanswered` / `Newest`).
   - Context action row for the currently selected sent message:
     - Status badge (e.g., `"Awaiting · 3d"` / `"等待回复 · 3天"`, `"Tracked"`, `"Replied"`).
     - One-click **Track +3d** button (calls `store.setFollowUp(msg, days: 3)` when not yet tracked).
     - One-click **Nudge** button (opens compose window prefilled with recipient, `Re: <subject>`, and polite follow-up body).
   - 100% EN / ZH-Hans parity via `SentReplyRadarL10n.swift`.
3. **Demo Sent Fixtures (`crates/plume-daemon/src/demo/messages_sent.rs` + `demo/mod.rs`)**:
   - Adds 3 realistic Sent messages in a dedicated new module `messages_sent.rs` (keeping `messages_extra.rs` untouched and well under the 800-line redline):
     1. An overdue unanswered proposal sent 4 days ago (`work:Sent:221`, `awaitingOverdue`).
     2. A recent unanswered design review sent 6 hours ago (`gmail:Sent:222`, `awaitingRecent`).
     3. A replied vendor thread sent 2 days ago (`work:Sent:223`, paired with an incoming reply sharing the same `thread_id` so `threadCount > 1` → `replied`).
   - Alongside existing `work:Sent:204` (which already has `follow_up_at_ts`), `--demo --view sent` immediately displays all 4 status buckets!

## Testing Decisions

- Unit tests in `apple/Tests/PlumeModelsTests/SentReplyRadarEngineTests.swift`:
  - Classification into `.replied`, `.tracking`, `.awaitingOverdue`, and `.awaitingRecent` at boundary ages (47h vs 49h).
  - Filter & sort behavior (`.oldestUnanswered` surfaces overdue awaiting items first; `.newestSent` sorts by `dateTs` descending).
  - Nudge draft generation in EN and ZH-Hans (preserving single `Re:` prefix without double `Re: Re:`).
  - 100% EN/ZH key and format-placeholder parity in `SentReplyRadarL10n`.

## Out of Scope

- Read-receipt tracking pixels (strictly incompatible with Plume Mail's privacy-first philosophy).
- New Rust RPCs.
