# Daily Briefing 2.0: Interactive Morning Catch-Up Action Deck

## Problem Statement

Plume Mail's Daily Briefing (`InboxBriefingSheet`) summarizes recent inbox activity into structured sections (Urgent Replies, Bills & Deliveries, Follow-ups, Highlights). However, every briefing item is currently **read-only** except for an "Open" button that dismisses the sheet and navigates away. During a morning catch-up ritual, users have to repeatedly open, triage, and re-open the briefing just to mark items read, archive informational notices, snooze non-urgent threads, or copy their daily digest into notes/Slack.

## Solution

Transform the Daily Briefing tab into an **Interactive Morning Catch-Up Action Deck** while preserving the calm Atelier aesthetic and keeping `InboxBriefingSheet.swift` well within the 800-line ceiling:

1. **Pure-Swift Action & Export Engine (`DailyBriefingActionEngine`)**:
   - Track per-session handled/triaged item states (`DailyBriefingTriageOutcome`: `.markedRead`, `.archived`, `.snoozed`, `.starred`) keyed by `messageId`.
   - Compute live catch-up progress (`DailyBriefingProgress`: `totalCount`, `handledCount`, `remainingCount`, `completionRatio`, `isAllHandled`).
   - Support a `hideHandled` filter so users can collapse triaged items and focus on what remains in each section.
   - Determine safe section-level batch actions (`sectionBatchTargets(section:handledIds:)`):
     - **Mark Section Read** for any section with unhandled items
     - **Archive Section** for informational/low-friction sections (`billsDeliveries`, `highlights`) or non-high-urgency items
   - Generate a clean, bilingual **Markdown Daily Standup / Briefing Export** (`renderMarkdownBriefing(briefing:localeCode:handledIds:)`) including headline, time window, section headings, urgency markers, checkboxes (`- [x]` for handled, `- [ ]` for remaining), and clickable `plume://message/<id>` deep links.

2. **Interactive Briefing Row & Progress Controls (`DailyBriefingActionRowView`)**:
   - Extract item row rendering from `InboxBriefingSheet.swift` into `DailyBriefingActionRowView.swift`.
   - Each row displays inline quick-action buttons on hover/focus (and compact status pill once triaged):
     - **Mark Read** (`envelope.open`)
     - **Archive** (`archivebox`)
     - **Star** (`star` / `star.fill`)
     - **Snooze Tomorrow 9:00** (`clock`)
     - **Open** (`arrow.up.right`, preserves existing `openCitedMessage`)
   - Hero card gains:
     - Compact **Catch-Up Progress Bar & Counter** (`3 / 7 handled`) + **Hide Handled** toggle pill
     - One-click **Copy Markdown** button (`doc.on.doc` -> `checkmark` feedback)
   - Section headers gain a subtle **Mark Section Read** (and **Archive Section** on informational sections) pill button that resolves matching messages via `AppStore` (falling back gracefully via `client.setFlags` / `archiveMessages` using message IDs) and updates the local handled set immediately.

3. **100% Bilingual Parity (`DailyBriefingActionL10n`)**:
   - Self-contained EN / ZH-Hans localization table with unit-tested 100% key and format-placeholder parity.

## User Stories

1. As a morning reader, I want to mark read, archive, star, or snooze items directly inside the Daily Briefing sheet without closing it, so I can clear my morning digest in under 30 seconds.
2. As a user triaging a long briefing, I want a progress bar (`3 / 8 handled`) and a **Hide Handled** toggle so I get clear momentum toward morning inbox zero.
3. As a user with 4 bills/highlights in the briefing, I want a one-click **Mark Section Read** / **Archive Section** button on the section header.
4. As a user who tracks work in Notion/Obsidian/Slack, I want a **Copy Markdown** button that exports the briefing with checkboxes and `plume://message/<id>` deep links.

## Implementation Decisions

- **Pure-Swift Models (`PlumeModels/DailyBriefingActionEngine.swift`)**:
  - `DailyBriefingTriageAction`: `.markRead`, `.archive`, `.star`, `.snoozeTomorrow`
  - `DailyBriefingProgress`: `totalCount`, `handledCount`, `remainingCount`, `fraction`, `isComplete`
  - `DailyBriefingActionEngine`:
    - `progress(for: AiDailyBriefingResult, handledIds: Set<String>) -> DailyBriefingProgress`
    - `visibleItems(in: BriefingSection, handledIds: Set<String>, hideHandled: Bool) -> [BriefingItem]`
    - `unhandledMessageIds(in: BriefingSection, handledIds: Set<String>) -> [String]`
    - `tomorrowMorningDate(from now: Date, calendar: Calendar) -> Date` (next day 09:00 local)
    - `renderMarkdownBriefing(briefing: AiDailyBriefingResult, windowHours: Int, handledIds: Set<String>, localeCode: String) -> String`
- **Action Dispatch in `InboxBriefingSheet.swift`**:
  - Resolve `MessageSummary` from `store.messages` by `item.messageId` when loaded, or call `store.client.setMessageFlags` / `store.client.snoozeMessage` / `store.archiveMessages` cleanly so actions work even for messages not currently in the active list filter, including in `--demo` mode.
  - Keep `InboxBriefingSheet.swift` ≤ 700 lines by delegating row UI, hero catch-up footer, and section batch buttons to `DailyBriefingActionRowView.swift`.
  - Do NOT touch `InboxBriefingSheet+AskInbox.swift`.

## Testing Decisions

- **`DailyBriefingActionEngineTests.swift`**:
  1. Progress calculation (`0/N`, partial, all handled, deduplicating same `messageId` appearing across sections).
  2. `visibleItems` with `hideHandled = false` vs `true`, and `unhandledMessageIds` exclusion.
  3. `tomorrowMorningDate` deterministic next-day 09:00 calculation across boundary timestamps.
  4. `renderMarkdownBriefing` output in EN and ZH-Hans: verifies section titles, `[x]` vs `[ ]` checkboxes, urgency tags, and `plume://message/<id>` deep links.
  5. 100% EN / ZH-Hans `DailyBriefingActionL10n` key and format-placeholder parity.
