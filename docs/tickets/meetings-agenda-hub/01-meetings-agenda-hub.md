# Ticket 01: Cross-Inbox Meetings & Invites Agenda Hub

## Goal
Implement the **Cross-Inbox Meetings & Invites Agenda Hub** end-to-end across `PlumeModels`, `PlumeApp`, and `PlumeModelsTests`, following `docs/specs/meetings-agenda-hub.md`.

## Owned Files (Strict Scope)
- Create `apple/Sources/PlumeModels/MeetingsAgendaModels.swift`
- Create `apple/Sources/PlumeModels/MeetingsAgendaEngine.swift`
- Create `apple/Sources/PlumeModels/MeetingsAgendaL10n.swift`
- Create `apple/Sources/PlumeApp/Views/MeetingsAgendaHubView.swift`
- Modify `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift` (add 1-line `MeetingsAgendaSidebarRow(store: store)` next to `TrackersHubSidebarRow(store: store)`)
- Create `apple/Tests/PlumeModelsTests/MeetingsAgendaTests.swift`

## Implementation Checklist
1. **Models (`MeetingsAgendaModels.swift`)**:
   - Define `MeetingAgendaBucket` (`all`, `needsRsvp`, `today`, `upcoming`, `past`), `MeetingRsvpState` (`pending`, `accepted`, `tentative`, `declined`, `cancelled`), `MeetingAgendaItem` (id, sourceMessageId, accountId, title, organizer, startDate, endDate, location, platform, verifiedJoinUrl, meetingCode, passcode, rsvpState, hasIcsInvite, conflictingTitles, isDismissed, isSample), `MeetingsAgendaSummary` (totalActive, hiddenCount, pendingRsvpCount, todayCount, conflictCount, upcomingCount), and `MeetingsAgendaStateStore` (UserDefaults-backed persistence for dismissed IDs and local RSVP overrides, isolated by `isDemo`).
2. **Engine (`MeetingsAgendaEngine.swift`)**:
   - Implement `buildAgenda(from:details:rsvpOverrides:dismissedIds:now:)` combining `.ics` `CalendarInvite`s and `StructuredEntityExtractor` `.meeting` entities, deduplicating cleanly, validating join URLs through `MeetingURLValidator`, computing cross-invite time overlaps (`detectConflicts`), and sorting chronologically.
   - Implement `filter(items:bucket:query:showHidden:now:)` and `summarize(items:now:)`.
   - Implement `demoShowcaseItems(now:localeCode:)` providing realistic EN/ZH demo meetings (pending RSVP, today's call with passcode, overlapping conflict pair, upcoming review).
3. **Localization (`MeetingsAgendaL10n.swift`)**:
   - Complete `enTable` and `zhHansTable` with `allKeys`, `string(_:localeCode:)`, and `format(_:localeCode:_:)`.
4. **SwiftUI View (`MeetingsAgendaHubView.swift`)**:
   - Export `MeetingsAgendaSidebarRow(store: AppStore)` matching `TrackersHubSidebarRow` visual grammar (icon `calendar.badge.clock`, hover state, `.sheet` presentation).
   - Build `MeetingsAgendaHubView` (760×580 Atelier sheet) with Header bar, 4-card KPI strip, bucket filter + search + Show Hidden controls, meeting cards with conflict pills, verified Join button, Copy ID/Passcode with checkmark feedback, Quick RSVP menu, Export `.ics` (`NSSavePanel`), Open Source Email, Hide/Restore, and empty/loading states.
   - Respect `plumePalette` (Light & Dark) and `accessibilityReduceMotion`.
5. **Sidebar Hook (`SidebarView+Sections.swift`)**:
   - Place `MeetingsAgendaSidebarRow(store: store)` directly beside `TrackersHubSidebarRow(store: store)`.
6. **Unit Tests (`MeetingsAgendaTests.swift`)**:
   - Test deduplication, bucket classification (`needsRsvp` / `today` / `upcoming` / `past`), cross-invite overlap conflict detection, anti-phishing join URL rejection, search filtering, dismissal/RSVP persistence isolation, demo showcase generation, and 100% EN/ZH `MeetingsAgendaL10n` key & format-specifier parity.

## Verification
- `swift test --package-path apple --filter MeetingsAgendaTests --disable-xctest`
- `bash scripts/check-file-lines.sh`
- `bash scripts/build-macos-app.sh --fast --install` + Zero-Hijack Peekaboo UI QA in Light/Dark & EN/ZH (`--demo --view unified_inbox`), scored with `decision-gate`.
