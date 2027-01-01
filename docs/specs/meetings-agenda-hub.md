# Cross-Inbox Meetings & Invites Agenda Hub (RSVP, Conflicts & One-Click Join)

## Problem Statement

Plume Mail already renders per-message RFC 5545 `.ics` invite cards (`CalendarInviteCardView`), per-message conflict strips (`CalendarConflictStripView`), and zero-token structured meeting extraction cards (`StructuredEntityExtractor`), and already offers a cross-inbox Trackers Hub for packages, trips, and bills. However, working professionals receiving meeting invites across multiple work and personal accounts still have no unified **Meetings & Invites Agenda Hub** to see all meetings awaiting RSVP, today's upcoming calls, overlapping schedule conflicts, and verified one-click join links (Zoom, Google Meet, Microsoft Teams, Webex, Tencent Meeting, Feishu/Lark, DingTalk) in a single place.

## Solution

Add a zero-dependency, native macOS **Meetings & Invites Agenda Hub** launched from the Sidebar (`SidebarView+Sections.swift`, alongside `TrackersHubSidebarRow`):

1. **Cross-Inbox Aggregation Engine (`MeetingsAgendaEngine`)**:
   - Aggregates both RFC 5545 `.ics` calendar invites and deterministic local meeting entities (`StructuredEntityExtractor`) across recent messages from all accounts, deduplicating by `(uid / normalizedTitle, startTime / messageId)`.
   - Buckets items into **Awaiting RSVP** (`needsResponse`), **Today** (`today`), **Upcoming** (`upcoming`), and **Past** (`past`), sorted chronologically within each bucket.
   - Detects both **cross-invite overlaps** (two invites overlapping in time) and **macOS EventKit calendar conflicts** (reusing `CalendarAvailabilityService` / `CalendarConflictEngine` when authorized, gracefully skipping when unauthorized).
   - Persists local RSVP status & hidden/dismissed state in `UserDefaults` (namespaced separately for live vs `--demo` mode so demo sessions never pollute real preferences).
   - Strictly validates all join links via `MeetingURLValidator` (HTTPS only, verified conferencing hosts, rejecting `http://`, `javascript:`, userinfo, and punycode lookalikes).

2. **Atelier Agenda Sheet UI (`MeetingsAgendaHubView`)**:
   - Header bar with title, `--demo` badge when active, Refresh, and Close buttons.
   - 4-card KPI strip: **Awaiting RSVP**, **Today**, **Conflicts**, and **Upcoming**.
   - Segmented bucket filter (`All` / `Needs RSVP` / `Today` / `Upcoming` / `Past`), search bar (title, organizer, platform, meeting ID, account), and `Show Hidden` toggle.
   - Rich meeting rows with platform badge, date/time range, conflict warning pill (showing overlapping title), organizer, RSVP status pill, and direct actions:
     - **Join** (verified HTTPS conferencing link) / **Copy ID & Passcode** (with instant copied confirmation)
     - **Quick RSVP** menu (`Accept` / `Tentative` / `Decline` — dispatches existing RSVP flow or records local response with toast feedback)
     - **Export `.ics`** (via `MeetingICSGenerator` + `NSSavePanel`)
     - **Open Email** (dismisses sheet and navigates directly to the source message via `store.openMessageById`)
     - **Hide / Restore**
   - In `--demo` mode, merges real demo messages' invites/meetings with curated bilingual showcase items (including an awaiting-RSVP invite, a conflicting meeting, and a Tencent/Zoom meeting with passcode) so every bucket, KPI, and conflict badge is immediately verifiable.

3. **Bilingual Localization (`MeetingsAgendaL10n`)**:
   - Self-contained EN & ZH (`enTable` / `zhHansTable`) dictionary with 100% key and format-specifier parity.

## User Stories

1. As a busy professional using multiple email accounts, I want a single Meetings & Invites Agenda Hub in the sidebar so I can review all upcoming meetings and pending RSVPs without hunting across folders.
2. As a user about to join a call, I want one-click verified Join and Copy Meeting ID/Passcode buttons right from the agenda row.
3. As a user with overlapping invites, I want clear Conflict badges on colliding meetings so I can spot double-bookings immediately.
4. As a bilingual user, I want 100% English and Simplified Chinese UI parity.
5. As a reviewer in `--demo` mode, I want realistic demo meetings across buckets (including awaiting RSVP and conflict states) immediately visible without configuring live accounts.

## Technical Constraints & File Boundaries

- Zero third-party Swift dependencies (`apple/Package.swift` unchanged).
- All new production files strictly ≤ 800 lines; `SidebarView+Sections.swift` stays well under 800 lines (only adding a 1-line `MeetingsAgendaSidebarRow(store: store)` call; `MeetingsAgendaSidebarRow` lives inside `MeetingsAgendaHubView.swift`).
- Respect `accessibilityReduceMotion` and `plumePalette` Light/Dark tokens.
- Never open unverified or non-HTTPS meeting URLs.
