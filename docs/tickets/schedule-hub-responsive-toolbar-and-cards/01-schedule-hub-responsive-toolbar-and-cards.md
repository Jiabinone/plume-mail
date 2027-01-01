# Ticket: Unified Schedule Hub Responsive Toolbar & Month-Pane Cards

- **ID**: `schedule-hub-responsive-toolbar-and-cards-01`
- **Spec**: `docs/specs/schedule-hub-responsive-toolbar-and-cards.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Objective
Fix header crowding, 7-pill kind filter overflow, and severe 340pt Month-view side-pane card clipping in `UnifiedScheduleCalendarSheetView` (`880 × 620`, currently 796 lines), splitting the file well below the 800-line redline with pure unit tests in `PlumeProductivityKitTests`.

## Owned Paths
- `apple/Sources/PlumeProductivityKit/UnifiedScheduleCalendarL10n.swift`
- `apple/Sources/PlumeProductivityKit/UnifiedSchedulePresentationModel.swift`
- `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleToolbarView.swift`
- `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleEventCardView.swift`
- `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleCalendarSheetView.swift`
- `apple/Tests/PlumeProductivityKitTests/UnifiedSchedulePresentationTests.swift`

## Implementation Tasks
1. **Pure Presentation Model (`PlumeProductivityKit/UnifiedSchedulePresentationModel.swift`)**:
   - Define `UnifiedScheduleCardDensity` (`.regular`, `.compactSidePane`), `UnifiedScheduleBadgeDescriptor`, `UnifiedScheduleActionDescriptor`, `UnifiedScheduleCardPresentation`, and `UnifiedScheduleToolbarPresentation`.
   - Compute ordered badges (`kind`, `overdue`, `conflict`, `badgeText`, `sample`), action lists (handling safe vs unsafe meeting join URLs, `openEmail`, `viewScheduled`, `viewRecurring`), and active-filter reset state.
2. **Symmetric Localization (`PlumeProductivityKit/UnifiedScheduleCalendarL10n.swift`)**:
   - Add any new symmetric EN/ZH key cleanly in both `enTable` and `zhHansTable`, preserving all existing keys.
3. **Extracted Toolbar (`PlumeProductivityUI/Views/UnifiedScheduleToolbarView.swift`)**:
   - Decongest `headerBar` so title, `Demo Showcase` badge, and subtitle share space only with `Export Markdown`, Refresh, and `Close` (all `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`).
   - Move the 3 KPI stat pills (`Today`, `Overdue`, `Conflicts`) into the controls area with clear spacing and optional click-to-toggle `attentionOnly` feedback.
   - Render `kindFilterStrip` (`All`, 5 kinds, `Overdue & Conflicts`, optional inline reset) in `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6)` so pills wrap cleanly with zero clipping in EN and ZH.
4. **Extracted Event Card (`PlumeProductivityUI/Views/UnifiedScheduleEventCardView.swift`)**:
   - Support `.regular` (Week/Agenda) and `.compactSidePane` (Month view 340pt inspector) densities.
   - Use `PlumeFlowLayout` for badges, stacked 2-line title + time row in `.compactSidePane` (`ViewThatFits` in `.regular`), and non-clipping `PlumeFlowLayout`/`ViewThatFits` action pills (`Join Meeting`, `Open Email`, etc.).
5. **Slim `UnifiedScheduleCalendarSheetView.swift` (≤ 420 lines)**:
   - Delegate toolbar and card rendering to the new sibling views; wrap `selectedDayAgendaList` day header badges cleanly for the 340pt Month pane; add bottom scroll padding (`PlumeMetrics.space4`).
6. **Unit Tests (`PlumeProductivityKitTests/UnifiedSchedulePresentationTests.swift`)**:
   - Test badge generation, action resolution (safe/unsafe join link, scheduled/recurring/email-backed events), compact vs regular presentation rules, active-filter detection, and EN/ZH localization parity in `UnifiedScheduleCalendarL10n`.

## Verification
- `bash scripts/check-file-lines.sh`
- `bash scripts/test-all.sh --swift-only --filter PlumeProductivityKitTests`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack macOS UI verification + `decision-gate` (`ui-qa`) in `zh-Hans` light, `en` light, and `en` dark (launch `--demo --view unified_inbox`, open Schedule Hub via background peekaboo AX click on sidebar row, verify Week + Month + Agenda views).
