# Ticket 01: Focus Mode, Quiet Hours & VIP/OTP Break-Through

- **Ticket ID**: `focus-mode-and-quiet-hours-01`
- **Spec**: `docs/specs/focus-mode-and-quiet-hours.md`
- **Complexity**: `standard`
- **Needs UI QA**: `true`

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/FocusModeModels.swift`
- `apple/Sources/PlumeModels/FocusModeL10n.swift`
- `apple/Sources/PlumeApp/State/FocusModeController.swift`
- `apple/Sources/PlumeApp/Services/NotificationService.swift`
- `apple/Sources/PlumeApp/Views/FocusModePopoverView.swift`
- `apple/Sources/PlumeApp/Views/MainSplitView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+General.swift`
- `apple/Tests/PlumeModelsTests/FocusModeTests.swift`

## Implementation Checklist
1. **Domain Models & Evaluator (`PlumeModels`)**:
   - Create `FocusModeModels.swift` with `FocusModeConfig`, `FocusSessionPreset`, `FocusSession`, `HeldNotificationRecord`, `FocusActiveReason`, `NotificationDeliveryDecision`, and `FocusModeEvaluator`.
   - Create `FocusModeL10n.swift` with complete EN / ZH-Hans strings and helper `string(_:localeCode:)`.
2. **Controller & Notification Integration (`PlumeApp`)**:
   - Create `FocusModeController.swift` (`@MainActor @Observable`, `UserDefaults` persistence, `--demo` in-memory isolation so real preferences are untouched, bounded 50-item held queue).
   - Integrate `FocusModeController.shared` into `NotificationService.swift` so non-breakthrough mail notifications are silently held during active Focus/Quiet Hours while VIP & OTP break-through deliver normally.
3. **SwiftUI UI**:
   - Create `FocusModePopoverView.swift` (status header, 25m/50m/90m/Until Tomorrow presets, End Focus button, Quiet Hours schedule controls, VIP/OTP break-through toggles, held-messages digest list with click-to-open and clear).
   - Add Focus Mode toolbar button + popover trigger in `MainSplitView.swift`.
   - Add **Focus & Quiet Hours** settings card in `SettingsView+General.swift` (reusing compact controls from `FocusModePopoverView.swift` to stay well under 800 lines).
4. **Unit Tests (`PlumeModelsTests`)**:
   - Create `FocusModeTests.swift` testing midnight-wrapping quiet hours, same-day quiet hours, weekend all-day quiet mode, active/expired timed sessions, VIP & OTP break-through combinations, held queue cap (50), Codable round-trips, and 100% EN/ZH L10n key & placeholder parity.

## Acceptance Criteria
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (every file ≤ 800 lines prod / ≤ 1000 lines test).
- Zero-Hijack UI QA in `--demo` (light/dark × EN/ZH) confirms toolbar Focus button, Focus popover, and Settings → General Focus card render cleanly with `decision-gate` `ui-qa` PASS.
