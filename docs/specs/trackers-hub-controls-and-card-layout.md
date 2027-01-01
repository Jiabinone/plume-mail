# Trackers Hub: Responsive Controls Bar & Non-Truncating Card Layout

## Background & Problem Statement
Auditing `apple/Sources/PlumePrivacyUI/Views/TrackersHubSheetView.swift` (771 lines, fixed `740 × 580` sheet, launched from the sidebar Trackers / 追踪中心 row) reveals concrete horizontal crowding, label truncation, and visual-hierarchy defects across both `en` and `zh-Hans` locales:
1. **Controls bar horizontal collision**: `controlsBar` places a 4-tab segmented `categoryTabs` (`All N`, `Packages N`, `Trips N`, `Bills N` — none with `.lineLimit(1)` or `.fixedSize(horizontal: true, vertical: false)`), a full `TextField` search input, and `showHiddenToggle` (`Show Hidden (N)` — no `.fixedSize(horizontal: true, vertical: false)`) into a single `HStack` inside `708pt` inner width. In English, the 4 tabs + hidden toggle consume ~540pt, starving the search box to a narrow slit and forcing tab labels or the hidden toggle to wrap vertically or truncate.
2. **Card footer single-line congestion**: `cardFooterRow` places envelope icon + `senderName` + `·` + `subject` + primary `Copy` button + optional secondary copy button (`PNR` / `Invoice #`) + `Open Email` button + Hide/Restore icon button in ONE rigid `HStack` (~680pt inner card width). None of the text buttons carry `.fixedSize(horizontal: true, vertical: false)`, so long senders/subjects collide with action pills and squeeze `Copy` / `Open Email` into truncated labels.
3. **Header badge & metadata fragility**: `cardHeaderRow` puts category badge, status pill, `Hidden`/`Sample` badge, and right-aligned timestamp in a non-wrapping `HStack` without `.lineLimit(1)` or `.fixedSize(horizontal: true, vertical: false)`. In `cardMainDetails`, right-aligned ETA, departure time, and bill amount lack `.fixedSize(horizontal: true, vertical: false)` protection, allowing long tracking numbers, routes, or invoice IDs to collide with them. `headerBar` `demo_badge` and `Close` button likewise lack `.fixedSize(horizontal: true, vertical: false)`.
4. **File-size redline risk**: `TrackersHubSheetView.swift` is already 771 lines (redline: 800 lines) and must be decomposed cleanly into sibling views.

## Goals
- Eliminate horizontal crowding, vertical pill wrapping, and action-button truncation in `TrackersHubSheetView` across `zh-Hans` and `en` (light and dark appearances).
- Decouple `controlsBar` into a breathable two-row toolbar: Row 1 spacious search field + non-truncating `Show Hidden (N)` toggle + active filter badge/reset affordance; Row 2 full-width non-truncating `PlumeFlowLayout` category tabs (`All`, `Packages`, `Trips`, `Bills`) with count pills.
- Refactor tracker cards into a crisp, non-colliding hierarchy: wrapping `PlumeFlowLayout` header badges paired with a protected top-right timestamp, collision-free primary entity details (parcel/travel/bill) with protected right-aligned ETA/departure/amount, and a responsive footer (`ViewThatFits(in: .horizontal)`) that keeps source sender/subject readable while guaranteeing `Copy`, secondary copy, `Open Email`, and Hide/Restore buttons never truncate.
- Widen the sheet comfortably from `740 × 580` to `780 × 590` with generous bottom scroll padding (`PlumeMetrics.space4`), slim `TrackersHubSheetView.swift` to ≤ 380 lines, and back presentation logic with pure unit tests in `PlumePrivacyKitTests`.

## Non-Goals
- Do not modify `TrackersHubEngine` entity extraction heuristics, `TrackersHubDismissalStore` persistence, or sidebar entry wiring.
- Do not touch files outside `PlumePrivacyKit`, `PlumePrivacyUI`, and `PlumePrivacyKitTests`.

## Detailed Design

### 1. Pure Presentation Model (`PlumePrivacyKit/TrackersHubPresentationModel.swift`)
Create a pure, `Sendable` presentation helper `TrackersHubCardPresentation`:
- `TrackersHubBadgeDescriptor`: `id`, `title`, `systemImage`, `tone` (`.entityAccent`, `.success`, `.warning`, `.otp`, `.neutral`) — computes deterministic ordered badges for parcel, travel, and bill items (category badge, optional status pill, optional `Hidden` / `Sample` badge).
- `TrackersHubCopyActionDescriptor`: `tokenId`, `value`, `label`, `isPrimary` — builds ordered copy actions (primary tracking/flight/invoice token + optional secondary PNR/amount/invoice field) plus `openEmailLabel` and `toggleVisibilityLabel`.
- `TrackersHubControlsPresentation`: computes `hasActiveFilters(category:query:showHidden:)`, localized active-filter count summary, and formatted `showHiddenLabel(dismissedCount:localeCode:)`.
- `TrackersHubCardPresentation.sourceSummary(senderName:subject:)`: builds a clean single-line source summary and full accessibility/tooltip string so truncated subjects remain inspectable on hover.

### 2. Extracted Controls Bar (`PlumePrivacyUI/Views/TrackersHubControlsBarView.swift`)
- **Row 1 (Search & Visibility Toggle)**: Full-width search `TextField` (comfortable width ≥ 340pt in both EN and ZH) + clear button + `Show Hidden (N)` toggle protected with `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`.
- **Row 2 (Category Tabs & Active Reset)**: All 4 `TrackersHubCategory` tabs (`All`, `Packages`, `Trips`, `Bills`) rendered inside `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6)` (or a spacious pill strip where every tab title + numeric count badge carries `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`), paired with an inline reset pill when non-default filters/search are active.

### 3. Extracted Tracker Card (`PlumePrivacyUI/Views/TrackersHubCardView.swift`)
- **Header Row**: Left-aligned `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5)` of badges (every pill `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`) + top-right aligned formatted timestamp (`.lineLimit(1).fixedSize(horizontal: true, vertical: false)`).
- **Main Details**:
  - Parcel / Travel / Bill primary title & monospaced code on the left with clean truncation + `.help(...)` tooltip; right-aligned ETA / departure time / formatted bill amount protected with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)` so right-side highlights never clip or wrap vertically.
  - Secondary metadata (tracking number label+code, PNR, invoice number + date) laid out cleanly with `PlumeFlowLayout(horizontalSpacing: 10, verticalSpacing: 4)` when wide values appear.
- **Footer Row**: Responsive `ViewThatFits(in: .horizontal)` that renders source email (`senderName · subject` with `.help(...)`) and the action cluster (`Copy`, optional secondary copy button, `Open Email`, Hide/Restore icon) side-by-side when space permits, and drops the action cluster cleanly onto a dedicated aligned row when 2 copy buttons + long labels appear. Every text button carries `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.

### 4. Sheet Shell & Localization (`TrackersHubSheetView.swift` & `TrackersHubL10n.swift`)
- Reduce `TrackersHubSheetView.swift` from 771 lines to ≤ 380 lines by delegating to `TrackersHubControlsBarView` and `TrackersHubCardView`.
- Protect `headerBar` `demo_badge` and `Close` button with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.
- Resize sheet frame from `740 × 580` to `780 × 590` and give the cards `ScrollView` comfortable bottom padding (`PlumeMetrics.space4`) so the last card never clips tight against the sheet bottom.
- Add any new symmetric EN/ZH key (e.g., `"trackers.controls.clear_filters"` EN `"Clear Filters"` / ZH `"重置条件"`) in `TrackersHubL10n.swift`, preserving all existing keys.

## Verification & Acceptance Criteria
1. `bash scripts/check-file-lines.sh` passes with `TrackersHubSheetView.swift` ≤ 400 lines and all new files well under 800 lines.
2. `bash scripts/test-all.sh --swift-only --filter PlumePrivacyKitTests` passes, covering `TrackersHubCardPresentation` badge ordering across parcel/travel/bill/dismissed/demo states, primary+secondary copy action descriptors, active-filter detection, and EN/ZH localization parity in `TrackersHubL10n`.
3. Zero-Hijack UI verification (`--demo --lang zh-Hans --view unified_inbox`, `--demo --lang en --view unified_inbox`, and dark mode, opening Trackers Hub via background peekaboo AX click on the sidebar Trackers row) passes `decision-gate` `ui-qa` with zero truncated category tabs, spacious search field, clean wrapping badges, and unclipped card action buttons.
