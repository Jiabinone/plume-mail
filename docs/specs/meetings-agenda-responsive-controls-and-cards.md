# Meetings Agenda Hub: Responsive Controls & Wrapping Card Layout

## Background & Problem Statement
Auditing `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaHubView.swift` (723 lines, fixed `760 × 580` sheet) reveals concrete bilingual crowding and truncation defects across the filter bar and meeting cards:
1. **Controls bar horizontal collision**: `controlsBar` puts a 5-tab segmented `bucketTabs` (`All`, `Awaiting RSVP`, `Today`, `Upcoming`, `Past` — each with a numeric count pill and no `.fixedSize(horizontal: true, vertical: false)`), a full `TextField` search bar, and the `Show Hidden (N)` button into a single `HStack` inside 728pt inner width. In English, the 5 tabs + hidden toggle consume ~580pt, starving the search field to a narrow slit and squeezing `Awaiting RSVP` / `Show Hidden (N)` into truncated labels.
2. **Card header badge overflow**: `cardHeaderRow` packs Platform badge, RSVP badge, long multi-meeting Conflict warning badge (`Conflicts with: Q3 Architecture Review, Design Sync`), `ICS` badge, `Sample`/`Hidden` badge, and right-aligned account label into a single non-wrapping `HStack` without `.fixedSize()` protection on pills.
3. **Card action bar truncation**: `cardActionBar` places up to 6 controls (`Join Meeting`, `Copy ID & Passcode`, `RSVP ▾`, `Export .ics`, `Open Email`, Hide icon button) in one rigid `HStack` (~700pt inner width) without `.fixedSize(horizontal: true, vertical: false)` or responsive wrapping, causing English button labels to truncate awkwardly.
4. **Card metadata collision**: `cardMainDetails` places organizer, location, meeting ID, and passcode on one `HStack`, so long locations collide with monospaced meeting credentials.
5. **File-size headroom**: `MeetingsAgendaHubView.swift` is already 723 lines (800-line redline) and benefits from clean decomposition into sibling views.

## Goals
- Eliminate all horizontal crowding and label truncation in `MeetingsAgendaHubView` across both `en` and `zh-Hans` locales (light and dark modes).
- Decouple the filter controls into a clean, breathable two-row toolbar (Row 1: search input + active conflict filter indicator + Show Hidden toggle; Row 2: full-width non-truncating bucket filter pills with `PlumeFlowLayout` fallback and clear active state).
- Upgrade meeting cards so header badges wrap naturally via `PlumeFlowLayout` (with account label cleanly pinned top-right), organizer/location metadata never collides with monospaced credentials, and primary vs secondary card actions sit in a non-truncating responsive bar.
- Extract pure layout/badge/action summary helpers into `PlumeProductivityKit/MeetingsAgendaLayoutModel.swift` with unit tests and split `MeetingsAgendaHubView.swift` well below 450 lines.

## Non-Goals
- Do not change EventKit/ICS parsing, RSVP reply generation, conflict detection algorithms, or sidebar entry behavior.
- Do not modify files outside `PlumeProductivityKit`, `PlumeProductivityUI`, and `PlumeProductivityKitTests`.

## Detailed Design

### 1. Pure Layout & Presentation Model (`PlumeProductivityKit/MeetingsAgendaLayoutModel.swift`)
Create a pure, Sendable helper struct `MeetingsAgendaCardPresentation`:
- Computes structured badge descriptors (platform, RSVP, conflict summary capped cleanly with count when ≥ 2 conflicts, ICS, hidden/sample) so `MeetingsAgendaCardView` renders deterministic, concise pills in EN and ZH.
- Formats concise conflict badge text (e.g., 1 conflict shows title; ≥ 2 conflicts shows concise count badge with full titles preserved in `.help(...)` tooltip so a single pill never spans 400pt).
- Computes ordered primary (`Join`, `Copy Credentials`, `RSVP`) vs secondary (`Export .ics`, `Open Email`, `Hide/Restore`) action descriptors and active filter summary state (e.g., showing an inline clearable `Conflicts Only` chip in the controls bar when toggled from the KPI card).

### 2. Extracted Controls Bar (`PlumeProductivityUI/Views/MeetingsAgendaControlsBarView.swift`)
- **Row 1 (Search & Toggles)**: Full-width search `TextField` (comfortable minimum width ≥ 260pt in both EN and ZH) + optional clearable `Conflicts Only` active badge when `conflictsOnly == true` + `Show Hidden (N)` button with `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`.
- **Row 2 (Bucket Tabs)**: All 5 `MeetingAgendaBucket` pills (`All`, `Awaiting RSVP`, `Today`, `Upcoming`, `Past`) laid out in `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6)` (or a spacious full-width capsule group where each tab has `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`), guaranteeing zero truncation in EN and ZH.

### 3. Extracted Meeting Card (`PlumeProductivityUI/Views/MeetingsAgendaCardView.swift`)
- **Header Row**: Left-side `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5)` containing all badges (each `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`), paired with top-right aligned account label (`fixedSize(horizontal: true, vertical: false)` with clean max width / middle truncation) so badges never push the account label off-screen.
- **Details Section**:
  - Title + formatted time range (time range protected with `.fixedSize(horizontal: true, vertical: false)` so timestamps never clip).
  - Metadata chips (`organizer`, `location`, monospaced `meetingCode`, `passcode`) placed in a clean `PlumeFlowLayout(horizontalSpacing: 10, verticalSpacing: 4)` so long locations wrap gracefully without colliding with meeting credentials.
- **Action Bar**:
  - Responsive `ViewThatFits(in: .horizontal)` (single horizontal row when space permits; clean two-row primary/secondary split when narrow or all 6 controls are visible) where every button (`Join`, `Copy ID & Passcode`, `RSVP ▾`, `Export .ics`, `Open Email`) has `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`.
- **Sheet Sizing & Scroll Polish**: Widen `MeetingsAgendaHubView` slightly from `760 × 580` to `780 × 590` and ensure comfortable bottom scroll padding (`PlumeMetrics.space4`) so the last meeting card is never clipped tight against the sheet bottom.

### 4. Localization (`PlumeProductivityKit/MeetingsAgendaL10n.swift`)
- Add symmetric EN/ZH key for compact multi-conflict badge (e.g., `"meetings.badge.conflict_count"`: EN `"%lld conflicts"`, ZH `"%lld 个时间冲突"`) while preserving all existing keys and full conflict titles in tooltip `.help(...)`.

## Verification & Acceptance Criteria
1. `bash scripts/check-file-lines.sh` passes with `MeetingsAgendaHubView.swift` ≤ 450 lines and all new files well under 800 lines.
2. `bash scripts/test-all.sh --swift-only --filter PlumeProductivityKitTests` passes, testing `MeetingsAgendaCardPresentation` badge ordering, compact multi-conflict formatting + full tooltip text, primary/secondary action sets for cancelled/active/with-join-url meetings, and EN/ZH localization parity in `MeetingsAgendaL10n`.
3. Zero-Hijack UI verification on `--demo --lang zh-Hans --view unified_inbox` and `--demo --lang en --view unified_inbox` (opening the Meetings sheet via background peekaboo AX click on the sidebar Meetings row) confirms zero truncated tabs, spacious search field, clean wrapping badges, and unclipped action buttons in both languages.
