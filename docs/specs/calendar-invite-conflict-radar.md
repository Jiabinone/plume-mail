# Calendar Invite Conflict Radar & Day Timeline

## Background & Problem
Plume Mail renders native RFC 5545 `.ics` invitation cards (`CalendarInviteCardView`) in `MessageDetailView` with date tile, time range, location, attendees, and Accept/Tentative/Decline RSVP actions. However, when evaluating an incoming meeting invite, users still have to alt-tab to Apple Calendar to check whether they are free, double-booked, or squeezed back-to-back—and if there is a conflict, they must manually inspect free gaps and type a reschedule reply.

## Goals
1. **0-Friction Conflict Detection**: Evaluate incoming `CalendarInvite` time windows against the user's macOS Apple Calendar (`EventKit` `EKEventStore`, read-only) directly inside `CalendarInviteCardView`.
2. **Privacy-First Permission Flow**: Never trigger an unsolicited macOS TCC calendar permission prompt. When `EKEventStore.authorizationStatus(for: .event)` is `.fullAccess`/`.authorized`, check conflicts silently; when `.notDetermined`, display a quiet one-click *"Check Apple Calendar"* pill; when `.denied`/`.restricted`, show a non-intrusive status hint.
3. **Visual Mini Day-Timeline**: Render a compact, Atelier-styled horizontal day-timeline strip showing busy blocks around the invite window so users see their surrounding schedule at a glance.
4. **Actionable Free-Slot Suggestions & Conflict Reply**: When a conflict or tight back-to-back buffer (≤ 15 min) is detected, compute up to 2 nearby same-day free slots within working hours (09:00–18:00 local) matching the invite duration, and provide a one-click **"Suggest Alt Time"** / **"说明冲突并改期"** action that opens Compose pre-filled with a polite EN/ZH conflict-aware reschedule reply.
5. **First-Class `--demo` Support**: In `--demo` mode, `CalendarScheduleService` returns deterministic demo day events for the invite's date (including an overlapping meeting and clear free gaps) so visual QA and demos showcase the full Conflict Radar without requiring macOS calendar permissions.

## Architecture & Module Breakdown

### 1. Pure-Swift Conflict & Free-Slot Engine (`apple/Sources/PlumeModels/CalendarConflictEngine.swift`)
- `CalendarDayEventSlot: Identifiable, Equatable, Sendable`: `id`, `title`, `startDate`, `endDate`, `isAllDay`, `calendarName`, `isBusy`.
- `CalendarConflictStatus: Equatable, Sendable`:
  - `.cancelled` (invite status is `CANCELLED`)
  - `.allDay(timedEventsCount: Int)`
  - `.free`
  - `.tightBuffer(adjacent: [CalendarDayEventSlot], minGapMinutes: Int)` (closest busy event ends/starts within `1...15` minutes of invite)
  - `.conflict(overlapping: [CalendarDayEventSlot])` (any busy timed event with `event.startDate < inviteEnd && event.endDate > inviteStart`)
- `CalendarFreeSlotSuggestion: Identifiable, Equatable, Sendable`: `startDate`, `endDate`, `durationMinutes`.
- `CalendarDayTimelineBlock: Identifiable, Equatable, Sendable`: normalized fractional `startFraction`/`endFraction` in `0.0...1.0` within a workday/context window (`windowStart`..`windowEnd`) for rendering busy blocks and the incoming invite block.
- `CalendarConflictAssessment: Equatable, Sendable`: combines `status`, `suggestions`, `timelineWindowStart`, `timelineWindowEnd`, `busyBlocks`, `inviteBlock`.
- `CalendarConflictEngine`:
  - `static func evaluate(invite: CalendarInvite, dayEvents: [CalendarDayEventSlot], calendar: Calendar = .current) -> CalendarConflictAssessment?`
  - `static func suggestFreeSlots(inviteStart: Date, inviteEnd: Date, dayEvents: [CalendarDayEventSlot], calendar: Calendar = .current, maxCount: Int = 2) -> [CalendarFreeSlotSuggestion]`
  - `static func rescheduleReplyBody(invite: CalendarInvite, assessment: CalendarConflictAssessment, chosenSlot: CalendarFreeSlotSuggestion?, localeCode: String, calendar: Calendar = .current) -> String`

### 2. EN/ZH Localization (`apple/Sources/PlumeModels/CalendarConflictL10n.swift`)
- Self-contained EN & ZH-Hans lookup dictionary (`CalendarConflictL10n.string(_:localeCode:)`, `CalendarConflictL10n.format(_:localeCode:_:)`) with 100% key parity verified by unit tests.

### 3. Read-Only EventKit Schedule Provider (`apple/Sources/PlumeApp/Services/CalendarScheduleService.swift`)
- `@MainActor` service wrapping `EKEventStore`:
  - `CalendarScheduleLoadResult`: `.loaded([CalendarDayEventSlot])`, `.needsPermission`, `.denied`, `.unavailable`.
  - In `isDemoMode`: deterministically synthesizes realistic day events anchored to the invite's local day (e.g., 10:00–11:00 Product Standup, overlapping 13:30–14:30 Q4 Design Review for a 14:00–15:00 invite, 16:30–17:00 1:1 Sync).
  - In live mode: checks `EKEventStore.authorizationStatus(for: .event)`; queries events for `[startOfDay, endOfDay)` when authorized; exposes `requestAccessAndLoad(for:)` when user explicitly clicks the permission pill.

### 4. SwiftUI Strip Component (`apple/Sources/PlumeApp/Views/CalendarConflictStripView.swift`)
- Compact Atelier strip rendered inside `CalendarInviteCardView`:
  - Status header with semantic tint (`accentSuccess` for Free, `accentWarning` for Tight Buffer, `accentDanger` for Conflict) and concise conflict summary.
  - Mini horizontal timeline bar (`height: 18`) plotting busy blocks and the incoming invite span with time axis ticks (e.g. `09:00`, `13:00`, `18:00`).
  - When conflicted or tight-buffered and suggestions exist: clickable free-slot pills + **"Suggest Alt Time"** button invoking `onConflictReply(draftBody)`.
- Minimal integration in `CalendarInviteCardView.swift` (~15–20 lines added; file stays well under 700 lines) wiring `onConflictReply` to `store.openReply(to: detail)` with pre-filled reschedule body.

## Non-Goals
- Writing or modifying Apple Calendar events directly (existing "Add to Calendar" `.ics` export already handles adding).
- Proposing meeting times from scratch in Compose Window.

## Verification Plan
- Unit tests in `apple/Tests/PlumeModelsTests/CalendarConflictEngineTests.swift` covering overlap detection, tight buffer detection, all-day/cancelled invites, free-slot calculation, timeline normalization, EN/ZH reschedule draft generation, and EN/ZH L10n key parity.
- Compile check via `swift build --package-path apple` and targeted test via `swift test --package-path apple --filter CalendarConflictEngineTests --disable-xctest`.
- Visual QA on `--demo --view unified_inbox` (Light/Dark × EN/ZH) verifying the calendar invite card's conflict radar strip.
