# Ticket: compose-calendar-invite-builder-01

## Goal
Implement the **Compose RFC 5545 Calendar Invite Builder Studio** per [compose-calendar-invite-builder.md](../../specs/compose-calendar-invite-builder.md), enabling users to compose, preview, save, add to Apple Calendar, and attach real `METHOD:REQUEST` `.ics` meeting invites directly from the compose toolbar.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/ComposeCalendarInviteModels.swift` (new)
- `apple/Sources/PlumeModels/ComposeCalendarInviteEngine.swift` (new)
- `apple/Sources/PlumeModels/ComposeCalendarInviteL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeCalendarInviteSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit: ~12 lines only, keep <= 800 lines)
- `apple/Tests/PlumeModelsTests/ComposeCalendarInviteTests.swift` (new)

## Acceptance Criteria
1. `ComposeCalendarInviteEngine.buildIcs` produces valid CRLF RFC 5545 `VCALENDAR`/`VEVENT` with `METHOD:REQUEST`, `UID`, `DTSTAMP`, `DTSTART`/`DTEND` (UTC, `TZID`, and all-day `VALUE=DATE`), `SUMMARY`, `LOCATION`, safe `URL` (`http`/`https` only), `DESCRIPTION`, `ORGANIZER`, deduplicated `ATTENDEE`, optional `RRULE`, and optional `VALARM`.
2. Text escaping neutralizes `\`, `;`, `,`, newlines, and CRLF header injection; `foldIcsLine` strictly keeps every physical line <= 75 UTF-8 octets without splitting multi-byte CJK code points.
3. Pre-fills title (stripping `Re:`/`Fwd:`), attendees from `store.composeState.to` & `.cc`, and organizer from active sender account; provides realistic demo defaults in `--demo` mode when draft is empty.
4. `ComposeCalendarInviteSheetView` provides live summary + raw `.ics` preview toggle, Attach `.ics` Invite (via existing `store.addComposeAttachmentData` with `text/calendar; charset=utf-8; method=REQUEST` + optional summary append to body), Insert Summary Only, Add to Apple Calendar (`NSWorkspace`), and Save `.ics` (`NSSavePanel`).
5. `ComposeCalendarInvitePreferencesStore` persists duration/reminder/timezone in `UserDefaults` with strict `--demo` memory isolation.
6. `ComposeWindowView+Toolbar.swift` mounts self-contained `ComposeCalendarInviteButton` right beside `ComposeMeetingTimesButton`, keeping file <= 800 lines and preserving compact footer fit.
7. `ComposeCalendarInviteL10n.swift` passes 100% EN/ZH-Hans key and placeholder parity tests in `ComposeCalendarInviteTests.swift`.
8. Zero third-party dependencies; `swift build` and `swift test --filter ComposeCalendarInviteTests` pass cleanly.
