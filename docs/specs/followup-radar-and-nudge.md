# Follow-Up Radar Strip, Urgency Filtering & One-Click Polite Nudge

## Problem Statement

Plume Mail already lets users schedule follow-up reminders (`follow_up_at_ts`) from Compose or message actions and view them in `--view follow_up`. However, `--view follow_up` currently displays a plain flat message list with no distinction between **Overdue**, **Due Today**, and **Upcoming** follow-ups, no urgency-first sorting, and no quick workflow to send a polite follow-up nudge, extend the deadline (`+2d` / `+1w`), or mark the follow-up resolved in one click.

## Solution

Upgrade `--view follow_up` into an actionable **Follow-Up Radar & Nudge Workflow**:
- **Deterministic Urgency & Nudge Engine (`PlumeModels/FollowUpRadarEngine.swift`)**:
  - Classifies each follow-up message into `FollowUpUrgency` (`.overdue`, `.dueToday`, `.upcoming`) using a deterministic calendar/timestamp boundary.
  - Computes `FollowUpRadarSummary` (`total`, `overdue`, `dueToday`, `upcoming`) and relative urgency labels (e.g., `Overdue 2d`, `Due in 3h`, `In 2d` / `已逾期 2 天`, `3 小时后到期`, `2 天后`).
  - Supports urgency filtering (`All`, `Overdue`, `Due Today`, `Upcoming`) and urgency-first sorting (`followUpAtTs ASC` so the most overdue item surfaces first, vs. `Newest Received`).
  - Generates **zero-token bilingual polite nudge drafts** (`FollowUpNudgeTone`: `.gentle`, `.direct`, `.checkin`) pre-populated with recipient name, `Re: <subject>` normalization, and elapsed wait time, ready to open straight in the Compose window.
- **Follow-Up Radar Header Bar (`PlumeApp/Views/FollowUpRadarBarView.swift`)**:
  - Rendered cleanly at the top of `MessageListView` **only** when `store.selection == .smart(.followUp)`.
  - Displays Atelier urgency filter pills with live counts (`All`, `Overdue`, `Due Today`, `Upcoming`), an Urgency-First sort toggle, and a quick **Nudge Selected** action bar when a follow-up message is selected (with tone menu + `+2d` / `+1w` extend + `Done` dismiss buttons wired to existing `store.setFollowUp` / `store.dismissFollowUp` RPCs and Compose prefill).
- **Context Menu Integration (`MessageListView+Actions.swift`)**:
  - Adds **Nudge Follow-Up (礼貌跟进)** and quick extend (`+2 Days`, `+1 Week`) actions to the message context menu for any message with an active `followUpAtTs`.
- **Demo Mode Seed (`crates/plume-daemon/src/demo/messages_extra.rs`)**:
  - Enrich `--demo` fixtures so `--view follow_up` contains realistic **Overdue**, **Due Today**, and **Upcoming** follow-up items out of the box (without breaking any existing Rust tests).

## User Stories

1. As a user opening **Follow-Up** (`g` then `f`), I want to immediately see how many follow-ups are **Overdue**, **Due Today**, and **Upcoming**, and filter to just overdue threads in one click.
2. As a user triaging overdue follow-ups, I want the list sorted by **Most Urgent First** by default so my oldest overdue thread is always at the top.
3. As a busy professional, I want a one-click **Nudge** button (with Gentle / Direct / Check-in tones in EN or ZH) that opens Compose pre-addressed to the thread with a polite, ready-to-send follow-up draft.
4. As a user who isn't ready to nudge yet, I want one-click **+2d** / **+1w** snooze-extension and **Done** dismiss actions right on the Follow-Up Radar bar and context menu.
5. As a user testing `--demo --view follow_up` in Light/Dark and EN/ZH, I want realistic overdue, due-today, and upcoming items rendered cleanly with zero layout clipping.

## Implementation Decisions

- **Pure Engine (`apple/Sources/PlumeModels/FollowUpRadarEngine.swift`)**:
  - `FollowUpUrgency`: `.overdue`, `.dueToday`, `.upcoming`.
  - `FollowUpRadarFilter`: `.all`, `.overdue`, `.dueToday`, `.upcoming`.
  - `FollowUpRadarSort`: `.mostUrgent`, `.newest`.
  - `FollowUpNudgeTone`: `.gentle`, `.direct`, `.checkin`.
  - Pure `classify(followUpAtTs: Int64, now: Date, calendar: Calendar) -> FollowUpUrgency`.
  - Pure `summarize(_ messages: [MessageSummary], now: Date, calendar: Calendar) -> FollowUpRadarSummary`.
  - Pure `filterAndSort(_ messages: [MessageSummary], filter: FollowUpRadarFilter, sort: FollowUpRadarSort, now: Date, calendar: Calendar) -> [MessageSummary]`.
  - Pure `relativeUrgencyLabel(followUpAtTs: Int64, now: Date, localeCode: String, calendar: Calendar) -> String`.
  - Pure `buildNudgeDraft(for message: MessageSummary, tone: FollowUpNudgeTone, localeCode: String, now: Date) -> FollowUpNudgeDraft` (`subject`, `body`, `recipientAddress`, `inReplyTo`).
  - Pure `extendedFollowUpTimestamp(from now: Date, addDays: Int, calendar: Calendar) -> Int64` (normalizing to 09:00 local time on the target day).
- **Self-Contained L10n (`apple/Sources/PlumeModels/FollowUpRadarL10n.swift`)**:
  - 100% EN/ZH key and format-placeholder parity without editing `Localizable.strings`.
- **UI Integration (`FollowUpRadarBarView.swift`, `MessageListView.swift`, `MessageListView+Actions.swift`)**:
  - Show `FollowUpRadarBarView` only when `store.selection == .smart(.followUp)`.
  - Apply `FollowUpRadarEngine.filterAndSort(...)` to the displayed follow-up messages inside `MessageListView.swift` when in `.smart(.followUp)`.
  - Wire Nudge action to open Compose (`store.startReply(...)` or compose draft prefill + `openWindow(id: "compose")`) with the generated polite nudge body, and wire `+2d` / `+1w` / `Done` to existing `store.setFollowUp` / `store.dismissFollowUp`.
- **Demo Fixtures (`crates/plume-daemon/src/demo/messages_extra.rs`)**:
  - Set `follow_up_at_ts` on 2 existing messages in `messages_extra.rs` (one overdue `Some(now - 2 * 86_400)`, one due today `Some(now + 3 * 3600)`) alongside the existing upcoming item (`Some(now + 86_400)`), keeping `messages_extra.rs` line count unchanged.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/FollowUpRadarEngineTests.swift`)**:
  - Boundary classification for `.overdue`, `.dueToday`, `.upcoming` (including midnight transitions).
  - `summarize`, `filterAndSort` (both `.mostUrgent` and `.newest`, deterministic tie-breaking).
  - `relativeUrgencyLabel` across overdue days/hours, due-today hours/minutes, and upcoming days in EN and ZH.
  - `buildNudgeDraft` across all 3 tones × EN/ZH, verifying `Re:` deduplication and recipient name extraction.
  - `extendedFollowUpTimestamp` normalization and `FollowUpRadarL10n` 100% EN/ZH key & placeholder parity.
- **Rust Check**: Ensure `cargo test -p plume-daemon demo` passes after adding the 2 demo `follow_up_at_ts` timestamps.
- **Visual QA**: Zero-Hijack Peekaboo capture of `--view follow_up` in `--demo` across Light/Dark × EN/ZH scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Modifying Rust RPC schemas or SQLite tables (`followup.set` and `followup.dismiss` already exist).
- Auto-sending follow-up emails without user review (always opens Compose for explicit review/send).
