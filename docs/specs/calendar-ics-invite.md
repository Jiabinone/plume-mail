## Problem Statement

Users receive meeting invitations containing RFC 5545 iCalendar (`.ics` / `text/calendar`) data in Plume Mail, yet currently they must manually download raw attachments or read plain-text dumps to see the meeting time, timezone, location, or conference link, and they have no quick way to add the event to Apple Calendar or reply with Accept / Tentative / Decline status.

## Solution

Parse RFC 5545 calendar invitations deterministically on the local Rust engine whenever a message is read, expose structured `calendar_invites` on `MessageDetail`, and render an interactive Atelier calendar invite card inside the reading pane with one-click **Add to Calendar** (via macOS Calendar), **Export `.ics`**, and **Accept / Tentative / Decline** RSVP actions (generating an undo-sendable reply email).

## User Stories

1. As a user receiving an email with a `.ics` attachment, I want Plume Mail to automatically detect and parse the event details without external services, so that I see meeting details immediately inside the email.
2. As a user receiving an email with inline `BEGIN:VCALENDAR` / `VEVENT` text content, I want the parser to extract the invite gracefully, so that plain-text meeting forwards still render as structured cards.
3. As a user viewing a meeting invitation, I want to see a visual calendar date tile (month + day), summary title, formatted start/end time with timezone label, recurrence summary (e.g. weekly/daily/monthly), physical location, organizer, and attendee list with response statuses.
4. As a user receiving a Zoom, Google Meet, Microsoft Teams, or Webex invitation, I want a clickable **Join Meeting** button extracted from `URL`, `LOCATION`, or `DESCRIPTION`, so that I can jump into the call in one click.
5. As a user, I want to click **Add to Calendar** to materialize a sanitized temporary `.ics` file and open it in macOS Calendar, or **Export `.ics`** to save it via a native save panel.
6. As a user, I want to click **Accept**, **Tentative**, or **Decline** to open a pre-addressed reply (with optional `METHOD:REPLY` summary) in the compose window so I can review and send my RSVP via the existing undo-send outbox pipeline.
7. As a user opening a demo workspace, I want a realistic meeting invitation pre-seeded with an `.ics` payload so the calendar card works immediately offline.

## Implementation Decisions

- **Rust Core Parser (`plume-core::calendar`)**: Pure deterministic RFC 5545 parser supporting line unfolding (CRLF/LF + space/tab continuation), quoted parameter values, `ESCAPED-CHAR` unescaping (`\n`, `\,`, `\;`, `\\`), `TZID`, UTC `Z`, floating timestamps, all-day `VALUE=DATE`, `METHOD`, `UID`, `SEQUENCE`, `STATUS`, `RRULE` human summary tokens, `ORGANIZER`, `ATTENDEE` (`CN`, `PARTSTAT`, `ROLE`), `LOCATION`, `URL`, and conference-link regex detection (`https://` only, rejecting `javascript:`/`data:`).
- **RSVP Builder**: Pure `build_rsvp_ics` helper generating a minimal valid RFC 5545 `METHOD:REPLY` calendar block with CRLF line endings and safe property escaping.
- **Daemon Integration**: `messages.read` extracts `calendar_invites: Vec<CalendarInvite>` from cached `.ics` attachments (via attachment payload lookup or demo store) and/or `text_body` / `html_body` fallbacks, attaching it to `MessageDetail` with `#[serde(default)]` for backwards compatibility.
- **Demo Seed**: Seed one authentic meeting invite email in `demo.rs` with a real `.ics` attachment (and inline fallback) featuring organizer, attendees, location, conference URL, and timezone metadata.
- **Swift Models & UI**: `CalendarInvite`, `CalendarAttendee`, `CalendarRsvpStatus`, and `CalendarInviteHelper` (safe filename sanitization, localized date range formatting, `.ics` serialization/export, RSVP reply drafting) plus `CalendarInviteCardView` rendered inside `MessageDetailView`'s cards stack above the email body.
- **Security**: Never auto-open meeting links on render; validate conference URLs are `http://` or `https://` only; sanitize exported `.ics` filenames against path traversal and control characters; escape CRLF when generating RSVP replies.

## Testing Decisions

- **Rust core seam**: Unit tests in `plume-core::calendar` covering line unfolding, quoted parameters, Chinese UTF-8 content, UTC/TZID/all-day dates, `RRULE` parsing, conference URL extraction (plus rejecting `javascript:`), organizer/attendees, malformed/truncated input resilience, and `build_rsvp_ics` output.
- **Daemon RPC seam**: Integration test in `plume-daemon` verifying `messages.read` populates `calendar_invites` on the seeded demo invite and returns `[]` for non-calendar emails.
- **Swift seam**: Unit tests in `CalendarTests` verifying snake_case decoding, defensive defaults, date-range formatting, filename sanitization, URL safety filtering, and RSVP reply subject/body generation.

## Out of Scope

- Two-way CalDAV / EventKit calendar sync writing directly without user confirmation.
- Automatic background RSVP sending without user review.
- Expanding complex `RRULE` exception dates (`EXDATE`/`RDATE`) into recurring calendar grids.

## Further Notes

- Reuses `MessageDetail` and existing compose/outbox RSVP sending flow to keep the surface area minimal and safe.
