# Focus Mode, Quiet Hours & VIP/OTP Break-Through (`focus-mode-and-quiet-hours`)

## Problem Statement
Heavy email users lose deep-work flow to constant desktop notifications and unread anxiety during focus blocks or after-hours — yet they cannot afford to miss an urgent 2FA/OTP code or a message from a VIP sender. Plume Mail needs a native, local-first Focus Mode & Quiet Hours engine with deterministic VIP/OTP break-through and a post-focus held-messages digest.

## Architecture & Scope

### 1. Pure Swift Domain Models (`apple/Sources/PlumeModels/FocusModeModels.swift`)
- Zero third-party dependencies.
- `FocusModeConfig` (`Codable`, `Equatable`, `Sendable`):
  - `quietHoursEnabled: Bool` (default `false`)
  - `quietStartMinute: Int` (0..1439, default `1320` = 22:00)
  - `quietEndMinute: Int` (0..1439, default `480` = 08:00)
  - `quietWeekendsAllDay: Bool` (default `false`)
  - `allowVipBreakthrough: Bool` (default `true`)
  - `allowOtpBreakthrough: Bool` (default `true`)
  - `hideUnreadBadgesInFocus: Bool` (default `true`)
- `FocusSessionPreset`: `minutes25`, `minutes50`, `minutes90`, `untilTomorrowMorning`.
- `FocusSession` (`Codable`, `Equatable`, `Sendable`): `startedAt: Date`, `endsAt: Date`, `preset: FocusSessionPreset`.
- `HeldNotificationRecord` (`Codable`, `Equatable`, `Sendable`, `Identifiable`): `id` (messageId), `senderName`, `subject`, `receivedAt`.
- `FocusModeEvaluator`:
  - `isQuietHoursActive(at: Date, config: FocusModeConfig, calendar: Calendar) -> Bool` — accurately handles midnight-wrapping windows (e.g. `22:00 -> 08:00`), same-day windows (e.g. `13:00 -> 15:00`), and weekend all-day quiet mode.
  - `isFocusActive(at: Date, config: FocusModeConfig, session: FocusSession?, calendar: Calendar) -> FocusActiveReason?` (`session(remainingMinutes:)` | `quietHours` | `weekendQuiet`).
  - `shouldDeliverNotification(at: Date, config: FocusModeConfig, session: FocusSession?, isVip: Bool, isOtp: Bool, calendar: Calendar) -> NotificationDeliveryDecision` (`deliver` | `deliverBreakthrough(reason)` | `hold(reason)`).

### 2. Self-Contained Localization (`apple/Sources/PlumeModels/FocusModeL10n.swift`)
- Complete EN / ZH-Hans dictionary with 100% key and format-specifier parity.

### 3. Controller & Notification Integration (`apple/Sources/PlumeApp/`)
- `FocusModeController.swift` (`@MainActor @Observable final class FocusModeController`, `static let shared`):
  - Persists `FocusModeConfig` & active `FocusSession` to `UserDefaults` (isolated under a dedicated key prefix; in `--demo` mode uses in-memory state seeded with realistic quiet schedule defaults & sample held notifications when toggled, without mutating real user preferences).
  - Bounded `heldNotifications: [HeldNotificationRecord]` (max 50, FIFO eviction).
  - Methods: `startSession(_ preset:)`, `endSession()`, `recordHeldNotification(...)`, `clearHeldNotifications()`, `isActive(now:)`, `remainingSummary(localeCode:)`.
- `NotificationService.swift`:
  - Consults `FocusModeController.shared` before posting incoming mail notifications; delivers immediately if VIP/OTP break-through applies, otherwise holds and records into `FocusModeController.shared.recordHeldNotification(...)`.

### 4. SwiftUI Interface
- `FocusModePopoverView.swift`:
  - Plume Atelier popover showing live Focus status (Active / Off + remaining timer), quick-start preset pills (`25m`, `50m`, `90m`, `Until Tomorrow`), End Focus button, Quiet Hours toggle + start/end time selectors, VIP & OTP break-through toggles, and Held Messages digest list (click a held item to open it in inbox, or clear all).
- `MainSplitView.swift`:
  - Adds a compact Focus Mode toolbar button (`moon.fill` / `moon`) in the primary toolbar with subtle active accent tint and held count badge when Focus/Quiet Hours is active, opening `FocusModePopoverView`.
- `SettingsView+General.swift`:
  - Adds a concise **Focus & Quiet Hours** section so users can manage their daily quiet window, weekend quiet mode, and VIP/OTP break-through directly in General Settings.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; no `try!`/`fatalError`/`as!` in non-test code.
- Production files ≤ 800 lines; test files ≤ 1000 lines.
- Respect `accessibilityReduceMotion` and light/dark Atelier palettes.
