# Ticket: Calendar Invite Conflict Radar & Day Timeline

- **ID**: `calendar-invite-conflict-radar-01`
- **Spec**: `docs/specs/calendar-invite-conflict-radar.md`
- **Touches UI**: Yes (`--view unified_inbox`)

## Scope
Implement an end-to-end, read-only Calendar Invite Conflict Radar inside `CalendarInviteCardView`:
1. Add `apple/Sources/PlumeModels/CalendarConflictEngine.swift` with pure-Swift conflict detection (`.conflict`, `.tightBuffer`, `.free`, `.allDay`, `.cancelled`), workday free-slot suggestion (up to 2 slots matching invite duration), normalized mini day-timeline computation, and EN/ZH polite reschedule reply drafting.
2. Add `apple/Sources/PlumeModels/CalendarConflictL10n.swift` with complete EN and ZH-Hans copy and key parity.
3. Add `apple/Sources/PlumeApp/Services/CalendarScheduleService.swift` using `EventKit` (`EKEventStore`) read-only access with non-intrusive on-demand permission flow in live mode and deterministic realistic day-schedule fixtures in `--demo` mode (producing an immediate visible conflict + 2 free slots for the demo `invite.ics`).
4. Add `apple/Sources/PlumeApp/Views/CalendarConflictStripView.swift` rendering the semantic conflict badge, compact horizontal mini day-timeline bar, clickable free-slot pills, and **"Suggest Alt Time"** action.
5. Embed `CalendarConflictStripView` in `apple/Sources/PlumeApp/Views/CalendarInviteCardView.swift` (keep total line count well below 800 lines) and wire the reschedule reply action to open Compose pre-filled with the generated draft body.
6. Add comprehensive unit tests in `apple/Tests/PlumeModelsTests/CalendarConflictEngineTests.swift`.

## Acceptance Criteria
- [ ] `CalendarConflictEngine` accurately classifies overlapping conflicts, ≤ 15 min tight buffers, free slots, all-day invites, and cancelled invites across timezones.
- [ ] Free-slot finder returns up to 2 non-overlapping workday slots matching invite duration and never overlaps busy events.
- [ ] Live mode never pops macOS EventKit permission dialogs automatically; `.notDetermined` shows an explicit opt-in button.
- [ ] `--demo` mode renders a realistic conflict + mini day-timeline + clickable free-slot suggestions on the demo calendar invite immediately without TCC prompts.
- [ ] Clicking a free-slot pill or "Suggest Alt Time" opens the Compose reply window pre-filled with a polite EN/ZH conflict reschedule note.
- [ ] All EN/ZH localization keys have 100% parity; `swift test --package-path apple --filter CalendarConflictEngineTests --disable-xctest` passes; `bash scripts/check-file-lines.sh` passes.
