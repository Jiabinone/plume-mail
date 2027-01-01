# Unified Schedule Calendar Hub: Responsive Toolbar & Compact Month-Pane Cards

## Background & Problem Statement
Auditing `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleCalendarSheetView.swift` (796 lines — only 4 lines below the 800-line redline; fixed `880 × 620` sheet, launched from the sidebar Schedule Hub / 日程驾驶舱 row) reveals severe layout crowding and horizontal overflow defects across Week, Month, and Agenda views:
1. **Header bar horizontal overload**: `headerBar` packs icon + title (`Schedule & Commitments`) + `Demo Showcase` badge + subtitle + THREE `statPill`s (`Today N`, `Overdue N`, `Conflicts N`) + `Export Markdown` button + Refresh button + `Close` button ALL on a single `848pt` row. In English, the right-side pills and buttons consume >580pt, crushing the sheet title and subtitle into narrow truncated stumps.
2. **Kind filter strip single-line overflow**: `kindFilterStrip` puts 7 capsules (`All N`, `Meetings N`, `Scheduled N`, `Recurring N`, `Snoozed N`, `Follow-Up N`, `Overdue & Conflicts`) into one non-wrapping `HStack` at `848pt`. Because every pill has `.fixedSize(horizontal: true, vertical: false)`, English labels plus counts easily crowd or overflow the row.
3. **Critical Month-View side-pane card overflow**: In `monthViewBody`, `selectedDayAgendaList` is constrained to `.frame(width: 340)` (leaving only ~`282pt` of inner card width), yet it renders the identical rigid single-line `eventCard` used in the 880pt Week/Agenda views:
   - Row 1 puts up to 5 `.fixedSize()` badges (`kind`, `Overdue`, `Conflict`, `badgeText`, `Sample`) + right-aligned account name in ONE non-wrapping `HStack`, overflowing/clipping outside the 282pt card width.
   - Row 2 puts single-line `event.title` + formatted time range (`10:00 AM – 11:00 AM`) on one line, crushing meeting titles to a few characters.
   - Row 3 puts `event.subtitle` + `Join Meeting` + `Open Email` on one line, making the subtitle vanish and clipping action pills.
   - The `selectedDayAgendaList` day header puts date + `N items` pill + density badge in a single non-wrapping `HStack` inside `340pt`.
4. **File-size redline**: `UnifiedScheduleCalendarSheetView.swift` is 796 lines (4 lines from the 800-line hard limit) and must be cleanly split into sibling views.

## Goals
- Decongest `headerBar` so the title, demo badge, subtitle, and primary actions (`Export Markdown`, Refresh, `Close`) breathe effortlessly in both EN and ZH without crowding.
- Replace the rigid single-line 7-pill `kindFilterStrip` with a wrapping `PlumeFlowLayout` filter bar + cleanly separated `Overdue & Conflicts` toggle and KPI summary pills so zero pills ever overflow or clip.
- Give `UnifiedScheduleEventCardView` a dedicated responsive layout (`isCompactPane: Bool` for Month view's 340pt side pane vs full-width Week/Agenda cards) with `PlumeFlowLayout` wrapping badges, readable multi-line titles in compact panes, protected timestamps, and non-clipping action clusters.
- Split `UnifiedScheduleCalendarSheetView.swift` from 796 lines down to ≤ 400 lines, extracting `UnifiedScheduleToolbarView.swift`, `UnifiedScheduleEventCardView.swift`, and pure layout/presentation helpers in `PlumeProductivityKit/UnifiedSchedulePresentationModel.swift` with unit tests.

## Non-Goals
- Do not change `UnifiedScheduleCalendarEngine` aggregation, conflict detection, Markdown export format, or sidebar entry wiring.
- Do not touch any `MeetingsAgenda*` or `RecurringEmails*` files.

## Detailed Design

### 1. Pure Presentation Model (`PlumeProductivityKit/UnifiedSchedulePresentationModel.swift`)
Create a pure, `Sendable` helper `UnifiedScheduleCardPresentation`:
- `UnifiedScheduleCardDensity`: `.regular` (Week / Agenda full width) vs `.compactSidePane` (Month view 340pt right pane).
- `UnifiedScheduleBadgeDescriptor`: `id`, `text`, `systemImage`, `tone` (`.kind`, `.danger`, `.warning`, `.subtle`) — generates deterministic ordered badges for an event (`kind`, optional `Overdue`, optional `Conflict`, optional `badgeText`, optional `Sample`).
- `UnifiedScheduleActionDescriptor`: `kind` (`.joinMeeting`, `.unverifiedMeetingLink`, `.openEmail`, `.viewScheduled`, `.viewRecurring`), `title`, `systemImage`, `isProminent`.
- `UnifiedScheduleToolbarPresentation`: computes active filter count / whether custom filter reset should appear, plus structured stat descriptors (`Today`, `Overdue`, `Conflicts`) so clicking `Overdue` or `Conflicts` stat pills can optionally toggle `attentionOnly` with clear active styling.

### 2. Extracted Header, Navigation & Filter Toolbar (`PlumeProductivityUI/Views/UnifiedScheduleToolbarView.swift`)
- **`UnifiedScheduleHeaderBar`**: Clean top bar containing icon, title + `Demo Showcase` badge + subtitle on the left, and ONLY `Export Markdown`, Refresh icon button, and `Close` button on the right (all `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`).
- **`UnifiedScheduleControlsSection`**:
  - **Row 1 (Navigation & Search)**: Mode segmented picker (`Week` / `Month` / `Agenda`), period navigation (`<`, `Today`, `>`) + `periodTitle`, interactive compact stat pills (`Today N`, `Overdue N`, `Conflicts N` — clicking Overdue/Conflicts toggles `attentionOnly`), and search field laid out via responsive `ViewThatFits(in: .horizontal)` / clean two-subrow fallback when `periodTitle` is wide in Week/Month mode.
  - **Row 2 (Kind Filter Strip)**: `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6)` containing `All`, the 5 `UnifiedScheduleKind` capsules, and `Overdue & Conflicts` toggle (plus an inline `Reset Filters` pill when filtered), ensuring every capsule stays on one crisp line with zero clipping in EN or ZH.

### 3. Extracted Responsive Event Card (`PlumeProductivityUI/Views/UnifiedScheduleEventCardView.swift`)
- Accepts `density: UnifiedScheduleCardDensity` (`.compactSidePane` inside Month view's right pane; `.regular` inside Week and Agenda views).
- **Badge Row**: Uses `PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4)` for all event badges; in `.regular` mode pins the account label cleanly top-right, and in `.compactSidePane` mode moves the account label into a subtle metadata line so badges never push it off-screen.
- **Title & Time**:
  - In `.compactSidePane`: stacks title (`.lineLimit(2)`) above a full-width clock + time-range row so titles are never crushed to 3 characters.
  - In `.regular`: uses `ViewThatFits(in: .horizontal)` (title + right-aligned `.fixedSize()` time range when it fits; clean stacked fallback when title is long).
- **Subtitle & Actions**:
  - In `.compactSidePane`: displays subtitle cleanly above a `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5)` action cluster (`Join Meeting`, `Open Email`, etc.).
  - In `.regular`: uses `ViewThatFits(in: .horizontal)` so subtitle and action pills stay side-by-side when roomy and wrap cleanly without clipping when both `Join Meeting` and `Open Email` appear alongside a long subtitle.
- Also updates `selectedDayAgendaList` day header to use `PlumeFlowLayout` / clean wrapping for the date + count pill + density pill inside the 340pt Month side pane, and adds bottom scroll padding (`PlumeMetrics.space4`).

### 4. Sheet Shell & Localization (`UnifiedScheduleCalendarSheetView.swift` & `UnifiedScheduleCalendarL10n.swift`)
- Slim `UnifiedScheduleCalendarSheetView.swift` from 796 lines to ≤ 400 lines by delegating to `UnifiedScheduleToolbarView` and `UnifiedScheduleEventCardView`.
- Ensure any newly added symmetric EN/ZH key (e.g., `"sched_hub.a11y.filter_attention_hint"`) has matching entries in `UnifiedScheduleCalendarL10n.swift`, keeping all existing keys intact.

## Verification & Acceptance Criteria
1. `bash scripts/check-file-lines.sh` passes with `UnifiedScheduleCalendarSheetView.swift` ≤ 420 lines and all new files well under 800 lines.
2. `bash scripts/test-all.sh --swift-only --filter PlumeProductivityKitTests` passes, testing `UnifiedScheduleCardPresentation` badge ordering, action resolution (safe join URL vs unsafe join URL vs scheduled/recurring/message-backed events), compact vs regular layout hints, active-filter detection, and EN/ZH localization parity in `UnifiedScheduleCalendarL10n`.
3. Zero-Hijack UI verification (`--demo --lang zh-Hans --view unified_inbox`, `--demo --lang en --view unified_inbox`, dark mode — opening Schedule Hub via background peekaboo AX click on the sidebar Schedule Hub row and inspecting Week, Month, and Agenda tabs) passes `decision-gate` `ui-qa` with zero title crushing, zero filter-pill overflow, and cleanly readable 340pt Month-view cards.
