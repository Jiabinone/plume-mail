# Ticket: Recurring Emails Studio Responsive Editor & Action Footer

- **ID**: `recurring-studio-responsive-editor-and-footer-01`
- **Spec**: `docs/specs/recurring-studio-responsive-editor-and-footer.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Objective
Fix horizontal collisions and label truncation in `RecurringEmailsStudioSheetView` (`780 × 560`) across the Stop Conditions row, Cadence/Timezone/Enable row, Footer Action Bar + validation error, and Sidebar status badges in both EN and ZH (light & dark), while decomposing into sibling views with pure unit tests.

## Owned Paths
- `apple/Sources/PlumeModels/RecurringEmailL10n.swift`
- `apple/Sources/PlumeProductivityKit/RecurringEmailsPresentationModel.swift`
- `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsSidebarView.swift`
- `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsEditorCardsView.swift`
- `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsStudioSheetView.swift`
- `apple/Tests/PlumeProductivityKitTests/RecurringEmailsPresentationTests.swift`

## Implementation Tasks
1. **Pure Presentation Model (`PlumeProductivityKit/RecurringEmailsPresentationModel.swift`)**:
   - Implement `RecurringScheduleStatusKind`, `RecurringSidebarSummary`, `RecurringFooterState`, and `RecurringTimeFormatter` (`Sendable`).
   - Resolve active/paused/completed badge states, pause/resume enablement, footer action visibility/disabled flags, UTC offset string formatting, and run-count labels.
2. **Symmetric Localization (`PlumeModels/RecurringEmailL10n.swift`)**:
   - Add any new symmetric EN/ZH keys (e.g., `"rec.field.enabled_hint"`) to both `enTable` and `zhHansTable`, preserving all existing keys.
3. **Extracted Sidebar (`PlumeProductivityUI/Views/RecurringEmailsSidebarView.swift`)**:
   - Render the `256pt` schedules sidebar with header count pill and `scheduleRow` cards whose status capsule carries `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.
4. **Extracted Editor Cards (`PlumeProductivityUI/Views/RecurringEmailsEditorCardsView.swift`)**:
   - Separate `Cadence & Time` into clean rows with a dedicated `Enable automatic scheduling` toggle row (preventing collision with `Hour`/`Minute`/`Timezone`).
   - Split `Stop Conditions` (`Stop after date` + `DatePicker` and `Limit total sends` + `Stepper`) into two stacked, right-aligned control rows so enabling both never collides.
   - Protect `Delivery History` status pills and `Outbox` badges with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.
5. **Slim `RecurringEmailsStudioSheetView.swift` (≤ 340 lines)**:
   - Import `PlumeProductivityKit`, widen sheet frame to `820 × 590`, protect `headerBar` and `footerActionBar` buttons with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`, and render `validationError` in a dedicated full-width warning strip above the footer buttons so it never truncates or squishes action buttons.
6. **Unit Tests (`PlumeProductivityKitTests/RecurringEmailsPresentationTests.swift`)**:
   - Test status resolution, sidebar count aggregation, footer action/validation states (new vs saved vs completed vs invalid draft), UTC offset formatting, and full EN/ZH localization parity in `RecurringEmailL10n`.

## Verification
- `bash scripts/check-file-lines.sh`
- `bash scripts/test-all.sh --swift-only --filter PlumeProductivityKitTests`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack macOS UI verification + `decision-gate` (`ui-qa`) in `zh-Hans` light, `en` light, and `zh-Hans` dark (launch `--demo --view unified_inbox`, open Recurring Sends via background peekaboo AX click on sidebar row).
