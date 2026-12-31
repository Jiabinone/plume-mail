# Compose Propose Meeting Times (Calendar Availability & Dual-Timezone Slot Picker)

## Problem Statement

Coordinating meeting times over email is one of the highest-frequency daily workflows for founders, engineers, recruiters, and operators. Today, composing an availability email requires switching out to Apple Calendar, mentally subtracting busy events across the next few days, converting timezones for remote recipients, and manually typing bulleted slots into the compose body.

## Solution

Add a native, zero-dependency **Propose Meeting Times** popover right inside `ComposeWindowView`'s footer toolbar (`ComposeWindowView+Toolbar.swift`):
- **Deterministic Availability Engine (`PlumeModels/ComposeMeetingTimesEngine.swift`)**: Computes candidate free slots across the next `N` days given busy intervals, working hours (default `09:00–18:00`), meeting duration (`15` / `30` / `45` / `60` min), buffer (`0` / `15` min), and optional skip-weekends toggle. Includes an **Auto-Pick 3 Best** helper that spreads suggestions across distinct days/periods.
- **Native Apple EventKit Integration (`PlumeApp/Services/CalendarAvailabilityService.swift`)**: Reads local busy intervals via `EKEventStore` without blocking or prompting unexpectedly. When calendar access is undetermined/denied, displays a non-intrusive status strip with an optional permission request button while still letting users pick working-hour slots. In `--demo` mode, uses deterministic realistic busy blocks and never touches real calendars or `UserDefaults.standard`.
- **Dual-Timezone Bilingual Formatter**: Formats selected slots in either English or Simplified Chinese (`en` / `zh-Hans`) and respects the compose window's current Markdown vs. Plain Text mode, with an optional secondary timezone selector (`None`, `America/Los_Angeles`, `America/New_York`, `Europe/London`, `Asia/Tokyo`, `Asia/Shanghai`, `UTC`) so remote recipients immediately see their local time alongside the sender's.
- **One-Click Insert**: Inserts the formatted availability block directly into `store.composeDraft.body` (appending cleanly with spacing) and persists user preferences (duration, working hours, buffer, skip-weekends, secondary timezone) in `UserDefaults` (isolated in `--demo` mode).

## User Stories

1. As a user scheduling a call, I want to click a compact calendar-clock button in the compose footer to see my open 30-minute slots for the next 5 business days without leaving Plume Mail.
2. As a user with Apple Calendar synced on macOS, I want busy meetings automatically subtracted (with optional 15-minute buffer) so I never double-book myself.
3. As a user emailing international colleagues, I want to pick a secondary timezone (e.g., PST or UTC) and have Plume format both timezones accurately on every bullet line.
4. As a user who wants speed, I want an **Auto-Pick 3** button that selects 3 well-spaced open slots so I can insert my availability in two clicks.
5. As a user in `--demo` mode or without Calendar permission, I want the picker to remain fully functional using realistic demo/working-hour slots without ever blocking or mutating my real preferences.
6. As a bilingual user, I want the popover UI and inserted availability block to match EN/ZH cleanly and adapt to Markdown vs. Plain Text compose mode.

## Implementation Decisions

- **Pure Engine (`apple/Sources/PlumeModels/ComposeMeetingTimesEngine.swift`)**:
  - `MeetingSlotDuration` (`15`, `30`, `45`, `60` minutes), `MeetingBusyInterval(start: Date, end: Date)`, `MeetingCandidateSlot(start: Date, end: Date)`, `MeetingAvailabilityConfig` (workStartHour, workEndHour, bufferMinutes, skipWeekends, duration, secondaryTimeZoneId, daysAhead).
  - Pure `generateOpenSlots(from anchorDate: Date, busyIntervals: [MeetingBusyInterval], config: MeetingAvailabilityConfig, calendar: Calendar, timeZone: TimeZone) -> [MeetingCandidateSlot]` that clamps past times (rounded up to next 15-minute boundary), skips weekends when enabled, expands busy intervals by `bufferMinutes`, and emits non-overlapping slots.
  - Pure `autoPickSlots(from slots: [MeetingCandidateSlot], maxCount: Int = 3, calendar: Calendar) -> [MeetingCandidateSlot]` preferring distinct days and mid-morning/early-afternoon slots.
  - Pure `formatProposalBlock(slots: [MeetingCandidateSlot], primaryTimeZone: TimeZone, secondaryTimeZone: TimeZone?, localeCode: String, isMarkdown: Bool) -> String` with deterministic formatting and dual-timezone rendering (including day-offset clarity when the secondary timezone falls on a different date).
  - `ComposeMeetingTimesPreferencesStore` backed by injectable `UserDefaults` (never writing `.standard` in `--demo`).
- **Self-Contained L10n (`apple/Sources/PlumeModels/ComposeMeetingTimesL10n.swift`)**:
  - 100% EN/ZH key and format-placeholder parity without touching `Localizable.strings`.
- **EventKit Service (`apple/Sources/PlumeApp/Services/CalendarAvailabilityService.swift`)**:
  - Wraps `EKEventStore` availability fetching; checks authorization status cleanly; in `--demo` mode returns deterministic sample busy intervals relative to `now` so the popover immediately demonstrates busy-slot subtraction.
- **Popover & Toolbar Integration (`ComposeMeetingTimesPopoverView.swift`, `ComposeWindowView+Toolbar.swift`)**:
  - Create a self-contained `ComposeMeetingTimesButton` view owning its `@State private var isPresented` so `ComposeWindowView.swift` does not need to be edited.
  - Place the compact icon-only (or icon+short-label) pill cleanly inside `footerToolbar` in `ComposeWindowView+Toolbar.swift` while preserving the single-row 660px default compose footer layout without clipping.
  - Popover displays: duration segmented pills, secondary timezone menu, Auto-Pick 3 action, day-grouped selectable slot chips (multi-select up to 6), live formatted preview box, and primary **Insert Slots** button.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/ComposeMeetingTimesEngineTests.swift`)**:
  - Busy-interval subtraction with exact boundary overlap and `15`-minute buffer expansion.
  - Weekend skipping vs. weekend inclusion, working hours clamping, and rounding past-the-hour anchor times.
  - `autoPickSlots` multi-day diversity and empty/small-input edge cases.
  - Dual-timezone formatting across date boundaries (e.g., `Asia/Shanghai` + `America/Los_Angeles`), EN vs. ZH output, and Markdown vs. Plain Text output.
  - `ComposeMeetingTimesPreferencesStore` round-trip persistence with isolated ephemeral `UserDefaults` and `--demo` isolation.
  - `ComposeMeetingTimesL10n` 100% EN/ZH key and placeholder parity.
- **Visual QA**: Verify the compose footer toolbar and Propose Meeting Times popover in `--demo` mode across Light/Dark and EN/ZH using Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Creating calendar holds or sending `.ics` invites directly from the availability picker (handled separately by `calendar-ics-invite.md`).
- Modifying Rust backend RPCs or `ComposeWindowView.swift`.
