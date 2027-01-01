# Compose RFC 5545 Calendar Invite Builder (`.ics` Studio)

## Problem Statement

Plume Mail currently parses *incoming* `.ics` meeting invitations (`calendar-ics-invite.md`) and can insert plain-text proposed availability slots (`compose-propose-meeting-times.md`), yet both specs explicitly left *creating and sending a real `.ics` (`METHOD:REQUEST`) calendar invite* out of scope. Users must leave Plume Mail for Apple Calendar or Google Calendar whenever they need to schedule a meeting and attach a formal calendar invite to an outgoing email.

## Solution

Add a pure-Swift, zero-dependency **Compose Calendar Invite Builder Studio** mounted as a self-contained `ComposeCalendarInviteButton` inside `ComposeWindowView+Toolbar.swift` (currently 486 lines, well under the 800-line ceiling):

1. **RFC 5545 iCalendar Builder (`ComposeCalendarInviteEngine.swift`)**:
   - Generates spec-compliant CRLF (`\r\n`) `VCALENDAR` / `VEVENT` payloads with `VERSION:2.0`, `PRODID:-//Plume Mail//Calendar Invite//EN`, `CALSCALE:GREGORIAN`, `METHOD:REQUEST`, unique `UID`, `DTSTAMP`, `SEQUENCE:0`, `DTSTART`/`DTEND` (UTC `Z`, explicit `TZID`, or all-day `VALUE=DATE`), `SUMMARY`, optional `LOCATION`, optional `URL` (strictly validated `https://` or `http://`, rejecting `javascript:`/`data:`), optional `DESCRIPTION`, `ORGANIZER`, deduplicated `ATTENDEE` list (`RSVP=TRUE;PARTSTAT=NEEDS-ACTION;ROLE=REQ-PARTICIPANT`), optional `RRULE` (`none` / `daily` / `weekly` / `biweekly` / `monthly`), and optional `VALARM` reminder (`none` / `10m` / `15m` / `30m` / `1h`).
   - Safe RFC 5545 text escaping (`\\`, `\;`, `\,`, `\n`), CRLF/control-char sanitization against header injection, and UTF-8-aware line folding at **≤ 75 octets** per folded line without ever splitting multi-byte CJK code points.
   - Safe filename sanitization producing `<slug>.ics` (no path traversal or illegal filesystem characters).
   - Clean bilingual body summary formatter (supports both Plain Text and Markdown compose modes) matching the selected locale (`en` / `zh-Hans`).
2. **Preferences Persistence (`ComposeCalendarInvitePreferencesStore`)**:
   - Persists default duration, reminder offset, and timezone identifier in injectable `UserDefaults` (`plume.compose.calendarInvite.prefs.v1`) with strict `--demo` in-memory isolation so real preferences remain untouched.
3. **Atelier Sheet UI (`ComposeCalendarInviteSheetView.swift`)**:
   - Pre-fills **Title** from Compose subject (stripping leading `Re:`/`Fwd:` prefixes), **Attendees** parsed from `store.composeState.to` and `store.composeState.cc`, and **Organizer** from the active sender account (`store.accounts`).
   - Compact two-column macOS native layout: event form (title, all-day toggle, start date/time, duration chips `15/30/45/60/90m`, timezone picker, recurrence, reminder, location/meeting URL with inline safety hint, attendee pills with quick add/remove, notes) + live summary / toggleable raw `.ics` preview pane.
   - Primary actions: **Attach `.ics` Invite** (calls existing `store.addComposeAttachmentData(filename:contentType:data:)` with `"text/calendar; charset=utf-8; method=REQUEST"` and optional checkbox to also append summary block to `store.composeState.body`), **Insert Summary Only**, **Add to Apple Calendar** (writes temp `.ics` and opens with `NSWorkspace`), and **Save `.ics`…** (`NSSavePanel`).
   - In `--demo` mode, seeds realistic sample fields when the compose draft is empty and works cleanly offline with zero `UserDefaults` writes.
4. **100% EN/ZH Localization Parity**: Self-contained `ComposeCalendarInviteL10n.swift` with unit-tested key and placeholder parity.

## User Stories

1. As a founder or manager sending a meeting email, I want to click the calendar-plus button in the compose toolbar to generate and attach a real `.ics` invite pre-filled with my subject and recipients.
2. As an international team member, I want to pick the event timezone, toggle all-day events, set recurrence (weekly/monthly), and attach a reminder (`-PT15M`) with valid RFC 5545 output that works in Apple Calendar, Google Calendar, and Outlook.
3. As a user with CJK titles or descriptions, I want folded `.ics` lines never to split multi-byte UTF-8 characters so receiving mail clients render Chinese text flawlessly.
4. As a user who also wants readable context in the email body, I want a one-click option to insert a clean formatted meeting summary (adapting to Plain Text or Markdown mode) alongside the `.ics` attachment.
5. As a user testing in `--demo` mode, I want realistic pre-filled preview data and full RFC 5545 preview/save/attach flow without touching my real preferences.

## Implementation Decisions

- **Pure Models (`ComposeCalendarInviteModels.swift`)**: `CalendarInviteDraft`, `CalendarInviteDuration`, `CalendarInviteRecurrence`, `CalendarInviteReminder`, `CalendarInviteAttendee`, `CalendarInvitePreferences`, `CalendarInviteValidationError`.
- **Pure Engine (`ComposeCalendarInviteEngine.swift`)**:
  - `buildIcs(draft:now:uid:) throws -> String` (CRLF, escaping, `METHOD:REQUEST`, UTC/TZID/all-day, `RRULE`, `VALARM`, `URL` scheme guard, 75-octet UTF-8-safe folding).
  - `escapeIcsText(_:)`, `foldIcsLine(_:maxOctets:)` (defaults `75`), `sanitizeFilename(for:)`.
  - `extractAttendees(fromTo:cc:) -> [CalendarInviteAttendee]` (RFC 5322 `"Name" <email>` parser with deduplication).
  - `stripReplyPrefixes(from:) -> String`.
  - `formatBodySummary(draft:localeCode:isMarkdown:) -> String`.
  - `ComposeCalendarInvitePreferencesStore` (injectable `UserDefaults`, strict `--demo` memory isolation).
- **Minimal Host Integration (`ComposeWindowView+Toolbar.swift`, currently 486 lines)**:
  - Mount `ComposeCalendarInviteButton(store:isMarkdown:onDraftMutated:)` in `footerToolbarRow(tier:)` right beside `ComposeMeetingTimesButton` (~12 lines added, staying ~498 ≤ 800 lines).
  - Calls existing `store.addComposeAttachmentData(filename:contentType:data:)` — zero changes required in `ComposeWindowView.swift`, `AppStore+Compose.swift`, or Rust crates.

## Testing Decisions

- **Unit Tests (`ComposeCalendarInviteTests.swift`)**:
  - Escaping of `\`, `;`, `,`, newlines, and stripping raw CRLF injection attempts in summary/location/attendee names.
  - 75-octet UTF-8 line folding with long ASCII and multi-byte Chinese strings (verifying every folded physical line is `<= 75` UTF-8 bytes and unfolded string equals original!).
  - Timed UTC event vs explicit `TZID` vs all-day `VALUE=DATE` end-date exclusivity (`DTEND` = start + 1 day).
  - `RRULE` (`DAILY`, `WEEKLY`, `INTERVAL=2;FREQ=WEEKLY`, `MONTHLY`) and `VALARM` (`-PT15M`, etc.).
  - `URL` scheme validation (`https://` accepted, `javascript:` and `data:` rejected/omitted).
  - Filename sanitization (spaces, slashes, `..`, CJK, length cap).
  - RFC 5322 `To`/`Cc` attendee extraction & case-insensitive deduplication.
  - Bilingual Plain Text vs Markdown summary formatting.
  - `ComposeCalendarInvitePreferencesStore` persistence round-trip & `--demo` non-persistence isolation.
  - `ComposeCalendarInviteL10n` 100% EN/ZH key and format-placeholder parity.
- **Visual QA**: Verify in `--demo` compose window (Light/Dark, EN/ZH-Hans) ensuring the toolbar pill fits cleanly with no clipping and the `.ics` Builder Sheet renders crisply.

## Out of Scope

- Sending invites without user review (always attaches to compose draft for standard undo-send review).
- Expanding `EXDATE`/`RDATE` exceptions or two-way CalDAV server sync.
- Modifying Rust crates or `ComposeWindowView.swift`.
