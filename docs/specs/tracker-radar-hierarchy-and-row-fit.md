# Tracker Surveillance Radar: Visual Hierarchy & Row Fit Polish

## Background & Problem Statement
Auditing `apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView.swift` (769 lines, fixed `780 × 580` sheet, launched from Settings → Privacy → Radar Studio) reveals severe horizontal crowding and visual hierarchy collisions:
1. **Category distribution legend overflow**: `categoryDistributionStrip` puts the section title (`Tracker Category Breakdown`) and an `HStack(spacing: 8)` of all active vendor category pills (up to 5 categories with localized labels + counts) on a SINGLE horizontal line without `.lineLimit(1)`, `.fixedSize()`, or `PlumeFlowLayout`. In both EN and ZH demo showcase data, multiple categories wrap vertically or crush the title.
2. **Host row extreme single-line congestion**: `hostRow` places monospaced `item.host` + Vendor badge + Risk badge + Policy badge (which can read `Blocked (inherited from example.com)`) on the left AND 5 controls (`Block`, `Suspicious`, `Trust`, Delete Policy icon, Copy Host icon) on the right of the SAME horizontal row (~724pt inner width). None of the badges or policy action buttons have `.fixedSize(horizontal: true, vertical: false)`, causing hostnames to truncate to unreadable stumps, badges to clip, and policy buttons to squeeze.
3. **Vendor row & controls bar fragility**: `vendorRow` puts icon + vendor name + category badge + risk badge + multi-stat summary (`3 hosts · 14 blocked · 5 emails · 38%`) + chevron in one rigid `HStack`. `viewModeTabs` and the active category filter chip in `controlsBar` lack `.lineLimit(1)` / `.fixedSize(horizontal: true, vertical: false)`.
4. **Footer button protection**: In `footerBar`, long export/policy feedback messages share a row with `Copy Markdown` and `Export CSV` without `.fixedSize(horizontal: true, vertical: false)` on the action buttons.
5. **File-size redline**: `TrackerRadarSheetView.swift` is 769 lines (redline: 800 lines) and must be split into clean sibling views.

## Goals
- Redesign `TrackerRadarSheetView` rows and controls so every hostname, vendor attribution, risk/policy badge, and domain-trust action button is effortlessly scannable with zero truncation or vertical pill wrapping in EN and ZH, light and dark modes.
- Give `categoryDistributionStrip` a wrapping `PlumeFlowLayout` legend that adapts gracefully across 1–5 categories.
- Refactor `hostRow` and `vendorRow` into crisp two-tier card hierarchies separating primary identity + hit metrics from wrapping attribution badges and non-truncating trust-policy actions.
- Split `TrackerRadarSheetView.swift` below 400 lines by extracting `TrackerRadarControlsView.swift`, `TrackerRadarRowViews.swift`, and pure presentation helpers in `PlumePrivacyKit/TrackerRadarPresentationModel.swift`.

## Non-Goals
- Do not change tracker attribution heuristics, domain trust RPC calls, Markdown/CSV export formats, or Privacy Settings dashboard structure.
- Do not touch files outside `PlumePrivacyKit`, `PlumePrivacyUI`, and `PlumePrivacyKitTests`.

## Detailed Design

### 1. Pure Presentation Model (`PlumePrivacyKit/TrackerRadarPresentationModel.swift`)
Create a pure, Sendable helper `TrackerRadarRowPresentation`:
- Builds concise policy badge text + optional full inherited-domain tooltip (`policyBadgeText` + `policyTooltip`) so long inherited domains (`inherited from sub.marketing-platform.example.com`) stay compact inside pills while remaining inspectable on hover/accessibility.
- Determines exact active policy button state (`isExactMatch`, `canRemoveExactPolicy`) and ordered trust-action specs (`Block`, `Suspicious`, `Trust`) for deterministic testing.
- Computes visible category legend items sorted by blocked count descending (with share percentage) for clear visual scanning.

### 2. Extracted Controls & Distribution Strip (`PlumePrivacyUI/Views/TrackerRadarControlsView.swift`)
- **`categoryDistributionStrip`**: Places title on top-left (with active filter reset hint when a category is selected) and renders the interactive category legend chips in `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5)` with `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)` above the proportional stacked bar.
- **`controlsBar`**: Protects `viewModeTabs` (`By Host N` / `By Vendor N`) and active category clear chip with `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)` so the search field retains balanced width and tabs never wrap vertically.

### 3. Extracted Host & Vendor Rows (`PlumePrivacyUI/Views/TrackerRadarRowViews.swift`)
- **`TrackerRadarHostRowView`** (two-tier card hierarchy):
  - **Row 1 (Identity & Telemetry)**: Monospaced `item.host` (`.lineLimit(1)`, `.truncationMode(.middle)`, high horizontal priority) + right-aligned hit summary (`N blocked · M emails · X%`, `.fixedSize(horizontal: true, vertical: false)`) + Copy Host icon button.
  - **Row 2 (Attribution & Policy Controls)**: Left-aligned `PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5)` of Vendor, Risk, and Policy badges (every `badgePill` `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`) paired via `ViewThatFits(in: .horizontal)` with right-aligned trust action buttons (`Block`, `Suspicious`, `Trust`, optional Delete Policy icon — all `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`), dropping cleanly onto a dedicated line if badges are long.
  - **Row 3**: Proportional `hitShareBar`.
- **`TrackerRadarVendorRowView`** (two-tier card hierarchy):
  - **Row 1**: Category icon + Vendor name + right-aligned multi-stat summary (`.fixedSize(horizontal: true, vertical: false)`) + chevron.
  - **Row 2**: Wrapping `PlumeFlowLayout` of category + risk badges + proportional `hitShareBar`.

### 4. Sheet & Footer Polish (`TrackerRadarSheetView.swift`)
- Reduce `TrackerRadarSheetView.swift` from 769 lines to ≤ 400 lines by delegating to `TrackerRadarControlsView` and `TrackerRadarRowViews`.
- Protect `headerBar` badges/buttons and `footerBar` action buttons (`Copy Markdown`, `Export CSV`) with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`, and add bottom scroll padding (`PlumeMetrics.space4`) so the last tracker card never kisses the footer divider.
- Ensure any newly added compact inherited-policy key (e.g., `"tracker_radar.row.policy_inherited_short"`) has symmetric EN/ZH entries in `TrackerRadarL10n.swift`.

## Verification & Acceptance Criteria
1. `bash scripts/check-file-lines.sh` passes with `TrackerRadarSheetView.swift` ≤ 420 lines and all new files well under 800 lines.
2. `bash scripts/test-all.sh --swift-only --filter PlumePrivacyKitTests` passes, testing `TrackerRadarRowPresentation` exact vs inherited policy badge/tooltip resolution, category legend ordering, action button states, and EN/ZH localization parity in `TrackerRadarL10n`.
3. Zero-Hijack UI verification via `--demo --lang zh-Hans --open-settings privacy`, `--demo --lang en --open-settings privacy`, and dark mode (opening `Radar Studio` / `追踪雷达` via background peekaboo AX click) passes `decision-gate` `ui-qa` with crisp two-tier host/vendor rows, wrapping category legend, and zero button/badge truncation.
