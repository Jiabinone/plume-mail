# Spec: Snoozed Queue Wake-Up Timeline Bar & Quick Reschedule Workflow

## Problem Statement

Plume Mail's `Follow-up` smart view now has an urgency radar bar, sorting, and one-click actions, but the `Snoozed` smart view (`--view snoozed`) remains a flat, undifferentiated list sorted only by original receive date. Users with 10–30 snoozed emails cannot quickly see what is waking up today vs. tomorrow vs. later this week, cannot sort by soonest wake-up time, and cannot immediately wake up or push back (`+1d` / `+1w` / Reschedule) a snoozed message from the queue. Additionally, `--demo` currently seeds only a single snoozed message, making the Snoozed view sparse during walkthroughs and visual QA.

## Solution

Upgrade `--view snoozed` into a high-velocity **Snoozed Queue Wake-Up Timeline** with deterministic time-bucketing, soonest-first sorting, one-click Wake Now / Push / Reschedule actions, and rich multi-bucket demo fixtures:

1. **Pure Deterministic Engine (`apple/Sources/PlumeModels/SnoozedQueueEngine.swift`, `SnoozedQueueL10n.swift`)**:
   - `SnoozedQueueBucket`: `.wakingToday`, `.tomorrow`, `.thisWeek`, `.later`.
   - `SnoozedQueueFilter`: `.all`, `.wakingToday`, `.tomorrow`, `.thisWeek`, `.later`.
   - `SnoozedQueueSort`: `.soonestWake` (default in Snoozed view: ascending `snoozeUntilTs`, ties broken by newest `dateTs`) and `.newestReceived` (descending `dateTs`).
   - Deterministic `classify(_:now:calendar:)`, `counts(_:now:calendar:)`, `filterAndSort(_:filter:sort:now:calendar:)`, `nextPushTimestamp(from:days:now:calendar:)` (computes a clean local 09:00 wake timestamp `+1d` or `+7d` from `max(existingWake, now)`), and bilingual countdown badge helper (`Wakes in 2h`, `Tomorrow 09:00`, `2小时后唤醒`, `明天 09:00`).
   - `SnoozedQueueL10n`: 100% EN / ZH-Hans key & format-placeholder parity (self-contained, zero edits to `Localizable.strings`).
2. **Atelier Wake-Up Timeline Bar (`apple/Sources/PlumeApp/Views/SnoozedQueueBarView.swift`)**:
   - Shown at the top of `MessageListView` when `store.selection == .smart(.snoozed)` and `!store.messages.isEmpty` (mirroring the compact Atelier geometry of `FollowUpRadarBarView`).
   - Horizontal filter pills with live counts: `All`, `Today`, `Tomorrow`, `This Week`, `Later` (hiding zero-count buckets cleanly except `All` and the active filter).
   - Sort toggle pill: `Soonest Wake` vs `Newest`.
   - Contextual quick-action strip for the currently selected snoozed message:
     - **Wake Now** (calls existing `store.cancelSnooze(message)` to return immediately to Inbox).
     - **+1d** / **+1w** (calls existing `store.snoozeMessage(message, until:)` using `SnoozedQueueEngine.nextPushTimestamp`).
     - **Reschedule…** (opens existing `SmartSnoozeController.shared.open(for: [message])`).
   - Respects Light/Dark palettes, EN/ZH localization, and `accessibilityReduceMotion`.
3. **List & Context-Menu Wiring (`MessageListView.swift`, `MessageListView+Actions.swift`)**:
   - Add `isSnoozedView`, `@State var snoozedFilter: SnoozedQueueFilter = .all`, and `@State var snoozedSort: SnoozedQueueSort = .soonestWake` in `MessageListView.swift`, resetting `snoozedFilter = .all` when navigating into `.smart(.snoozed)`.
   - Apply `SnoozedQueueEngine.filterAndSort(...)` inside `displayedMessages` when `isSnoozedView` is true.
   - Add Snoozed quick actions (`Wake Now`, `Push +1d`, `Push +1w`, `Reschedule…`) to the message row context menu in `MessageListView+Actions.swift` whenever `message.snoozeUntilTs != nil`.
4. **Rich Demo Seed Data (`crates/plume-daemon/src/demo/messages_extra.rs`)**:
   - Enrich `--demo` snoozed messages so `--demo --view snoozed` displays 3 distinct wake buckets: Waking Today (`now + 2 * 3600`), Tomorrow (`now + 26 * 3600`), and This Week (`now + 4 * 86_400`), preserving `#![forbid(unsafe_code)]` and existing demo tests.

## User Stories

1. As an Inbox Zero user opening Snoozed (`g z`), I want emails sorted by soonest wake-up time and filterable by Today / Tomorrow / This Week / Later so I can anticipate upcoming work.
2. As a user who finishes early and wants a snoozed email back now, I want a one-click "Wake Now" button in the Snoozed bar and row context menu so it returns to my inbox immediately.
3. As a user whose schedule shifted, I want one-click `+1d`, `+1w`, or `Reschedule…` actions directly on the selected snoozed email without opening the full snooze flow from scratch.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/SnoozedQueueEngineTests.swift`)**:
  - Test deterministic bucketing (`wakingToday`, `tomorrow`, `thisWeek`, `later`, including past-due edge case landing in `wakingToday`) with injected `Date` & `Calendar`.
  - Test `soonestWake` vs `newestReceived` sorting and tie-breaking.
  - Test `nextPushTimestamp` (`+1d`, `+7d`) always produces a future timestamp.
  - Test 100% EN / ZH-Hans key & format-placeholder parity in `SnoozedQueueL10n`.
- **Rust Demo Tests**: `cargo test -p plume-daemon demo` + `cargo clippy -p plume-daemon --all-targets -- -D warnings`.
- **Line-Limit Gate**: `bash scripts/check-file-lines.sh`.

## Out of Scope

- Changing daemon `snooze.set` / `snooze.cancel` RPC contracts (reuses existing RPCs).
- Adding third-party Swift dependencies.
