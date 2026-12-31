# Ticket 01: Compose Propose Meeting Times (Calendar Availability & Dual-Timezone Picker)

- **ID**: `compose-propose-meeting-times-01`
- **Spec**: `docs/specs/compose-propose-meeting-times.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Goal

Implement a zero-dependency, native macOS **Propose Meeting Times** popover in the Compose window footer toolbar so users can inspect open calendar slots, optionally add a secondary recipient timezone, and insert a clean EN/ZH availability block in Markdown or plain text in two clicks.

## Owned Paths (Strictly Scoped)

- `apple/Sources/PlumeModels/ComposeMeetingTimesEngine.swift` (new)
- `apple/Sources/PlumeModels/ComposeMeetingTimesL10n.swift` (new)
- `apple/Sources/PlumeApp/Services/CalendarAvailabilityService.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeMeetingTimesPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit — keep ≤ 600 lines)
- `apple/Tests/PlumeModelsTests/ComposeMeetingTimesEngineTests.swift` (new)
- `docs/specs/compose-propose-meeting-times.md`
- `docs/tickets/compose-propose-meeting-times/01-compose-propose-meeting-times.md`

## Implementation Checklist

1. **Models & Engine (`ComposeMeetingTimesEngine.swift`)**:
   - Define `MeetingSlotDuration` (`15`, `30`, `45`, `60`), `MeetingBusyInterval`, `MeetingCandidateSlot`, `MeetingAvailabilityConfig`, and `MeetingTimezonePreset`.
   - Implement deterministic `generateOpenSlots(...)` (working-hours window, 15-min ceiling rounding from anchor time, weekend skip, busy-interval + buffer subtraction).
   - Implement `autoPickSlots(...)` to choose up to 3 well-spaced slots across days.
   - Implement `formatProposalBlock(...)` supporting EN/ZH, Markdown (`- `) vs. plain text (`• `), and dual-timezone display (explicitly showing date in secondary TZ when crossing midnight).
   - Implement `ComposeMeetingTimesPreferencesStore` with injectable `UserDefaults` and `--demo` in-memory isolation.
2. **Localization (`ComposeMeetingTimesL10n.swift`)**:
   - Provide complete `en` and `zh-Hans` strings with 100% key and format-specifier parity.
3. **Calendar Service (`CalendarAvailabilityService.swift`)**:
   - Use Apple `EventKit` (`EKEventStore`) to query busy events over the upcoming window; gracefully handle `.notDetermined` / `.denied` / `.restricted` without crashing or blocking.
   - In `--demo` mode, return deterministic realistic busy blocks so the popover always shows realistic open/busy availability without touching user calendars.
4. **SwiftUI Popover & Toolbar (`ComposeMeetingTimesPopoverView.swift`, `ComposeWindowView+Toolbar.swift`)**:
   - Build `ComposeMeetingTimesButton` (owning its `@State private var showPopover`) and `ComposeMeetingTimesPopoverView` following Plume Atelier styling (`PlumePalette`, `PlumeTypography`, `PlumeMetrics`, `accessibilityReduceMotion`).
   - Include duration selector, secondary timezone picker, Auto-Pick 3 button, day-grouped toggleable slot pills, live formatted preview, and **Insert** button that appends cleanly to `store.composeDraft.body`.
   - Wire `ComposeMeetingTimesButton` into `footerToolbar` in `ComposeWindowView+Toolbar.swift`, ensuring zero horizontal overflow at default 660px compose window width.
5. **Unit Tests (`ComposeMeetingTimesEngineTests.swift`)**:
   - Cover slot generation, busy+buffer overlap, weekend skip, auto-pick diversity, dual-timezone midnight crossing, EN/ZH & Markdown/plain formatting, preferences persistence, and L10n parity.

## Verification

- `swift test --package-path apple --disable-xctest --filter ComposeMeetingTimesEngineTests`
- `bash scripts/check-file-lines.sh`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack Peekaboo visual QA in `--demo` mode (open compose window or verify toolbar/popover across Light/Dark & EN/ZH) + `decision-gate` (`ui-qa`).
