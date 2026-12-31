# Ticket 01: Compose Footer Toolbar Responsive Layout Polish

- **ID**: `compose-footer-bar-responsive-layout-01`
- **Spec**: `docs/specs/compose-footer-bar-responsive-layout.md`
- **Complexity**: `standard`
- **Cleanup**: `true` (targets `CLOSING_CLEANUP_QUEUE` `#21` footer density feedback)
- **Touches UI**: `true`

## Scope & Owned Paths
Only create or modify:
- `apple/Sources/PlumeModels/ComposeFooterLayoutMode.swift`
- `apple/Tests/PlumeModelsTests/ComposeFooterLayoutModeTests.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Translation.swift`
- `docs/specs/compose-footer-bar-responsive-layout.md`
- `docs/tickets/compose-footer-bar-responsive-layout/01-compose-footer-bar-responsive-layout.md`

## Implementation Checklist
1. **Create `ComposeFooterLayoutMode.swift` in `PlumeModels`** (zero third-party dependencies, `Sendable`, pure Swift):
   - Define `public enum ComposeFooterDensityTier: String, CaseIterable, Equatable, Sendable` with cases `.regular`, `.compactSecondary`, `.compactAllSecondary`.
   - Expose computed properties:
     - `showsTemplatesLabel: Bool` (`true` only in `.regular`)
     - `showsPolishLabel: Bool` (`true` only in `.regular`)
     - `showsTranslateLabel: Bool` (`true` only in `.regular`)
     - `showsScheduleLabel: Bool` (`true` in `.regular` and `.compactSecondary`, `false` in `.compactAllSecondary`)
     - `itemSpacing: Double` (`6`, `5`, `4`)
     - `spacerMinLength: Double` (`10`, `6`, `4`)
   - Expose `public static func recommendedTier(availableWidth: Double, hasFollowUpPicker: Bool, hasSchedulePicker: Bool, isStreaming: Bool) -> ComposeFooterDensityTier` using clean additive width budgets so unit tests can lock the exact transitions.
2. **Add unit tests in `ComposeFooterLayoutModeTests.swift`** using Swift Testing (`import Testing`, `@testable import PlumeModels`):
   - Assert exact label visibility flags for all 3 tiers.
   - Assert `recommendedTier` returns `.regular` on wide windows (e.g. `860`), `.compactSecondary` at `660` default width, and `.compactAllSecondary` at `580` or when `hasSchedulePicker` / `isStreaming` / `hasFollowUpPicker` increases horizontal pressure.
   - Assert spacing and spacerMinLength monotonically decrease from `.regular` -> `.compactSecondary` -> `.compactAllSecondary`.
3. **Update `ComposeWindowView+Polish.swift` & `ComposeWindowView+Translation.swift`**:
   - Convert `var polishMenu: some View` into `func polishMenu(compact: Bool = false) -> some View` (hide the `"Polish"` text when `compact` is `true`, keep sparkles/spinner icon + tiny chevron, tighten horizontal padding slightly, and always attach `.help(store.l("compose.polish.button"))` and `.accessibilityLabel(store.l("compose.polish.button"))`).
   - Convert `var translateMenu: some View` into `func translateMenu(compact: Bool = false) -> some View` (hide the `"Translate"` text when `compact` is `true`, keep translate/spinner icon + tiny chevron, tighten horizontal padding slightly, and always attach `.help(store.l("compose.translate.button"))` and `.accessibilityLabel(store.l("compose.translate.button"))`).
4. **Update `ComposeWindowView+Toolbar.swift`**:
   - Convert `private var scheduleMenu: some View` into `private func scheduleMenu(compact: Bool = false) -> some View` (hide `"Schedule"` text when `compact` is `true`, keep calendar-clock icon + tiny chevron, and always attach `.help(store.l("compose.schedule"))` and `.accessibilityLabel(store.l("compose.schedule"))`).
   - Update `footerToolbar` to use `ViewThatFits(in: .horizontal)` over `.regular`, `.compactSecondary`, and `.compactAllSecondary`, calling `footerToolbarRow(tier:)`.
   - Pass `tier.itemSpacing`, `tier.spacerMinLength`, `!tier.showsTemplatesLabel`, `!tier.showsPolishLabel`, `!tier.showsTranslateLabel`, and `!tier.showsScheduleLabel` into the corresponding controls while keeping `sendPrimaryButton` always full-label.

## Acceptance Criteria
- `swift test --package-path apple --disable-xctest --filter ComposeFooterLayoutModeTests` passes.
- `swift build --package-path apple` succeeds cleanly with zero warnings in touched files.
- `bash scripts/check-file-lines.sh` passes (all production files <= 800 lines, test files <= 1,000 lines).
- No third-party packages added; no edits outside `owned_paths`.
