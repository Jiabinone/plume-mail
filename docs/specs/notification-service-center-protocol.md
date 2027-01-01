# NotificationService UserNotificationCenter Protocol & Mock-Center Tests

## Context & Problem
`NotificationService` (`apple/Sources/PlumeApp/Services/NotificationService.swift`, 371 lines) currently invokes `UNUserNotificationCenter.current()` directly in 9 places (`configure`, `fetchAuthorizationStatus`, `removeDeliveredOtpNotifications`, `requestAuthorization`, `sendTestNotification`, `notifyOtp`, `dismissOtpNotifications`, `notifyNewMail`, `notifySnoozeExpired`, `notifyFollowUpDue`, and `dispatchRoute`). Because all delivery calls are gated behind `isAppBundle`, unit tests running via `swift test` cannot exercise the end-to-end notification payload construction, authorization state transitions, rule-matrix sound/suppression/privacy decisions, OTP dismissal cleanup, or non-activating mail action removal.

This cleanup ticket digests `CLOSING_CLEANUP_QUEUE` item `[8]` from `notification-rules-matrix-01` by introducing a lightweight internal delivery protocol with a system adapter and comprehensive mock-center unit tests.

## Goals
1. Abstract all `UNUserNotificationCenter` interactions inside `NotificationService.swift` behind a minimal `NotificationCenterClient` protocol (`Sendable`).
2. Keep `NotificationService.shared` and every existing internal/public method signature 100% source-compatible with all current callers (`AppStore+*`, `SettingsView+General`, `MainSplitView`, `AuditRegressionTests`).
3. Allow injecting a mock `NotificationCenterClient` and a bundle-check override (`isAppBundleOverride` or `isDeliveryEnabled`) via an internal initializer on `NotificationService` so `swift test` can run full end-to-end notification tests without a `.app` bundle.
4. Add `apple/Tests/PlumeAppTests/NotificationServiceTests.swift` verifying:
   - `configure(localeCode:)` assigns delegate, registers the 3 expected categories (`otp`, `mail`, `reminder`) with localized actions, and requests `[.alert, .sound, .badge]` authorization.
   - `authorizationStatus()` and `requestAuthorization()` short-circuit to `.notDetermined` when delivery is disabled (non-bundle), and forward to the client when enabled.
   - `sendTestNotification(localeCode:)` handles: non-bundle (`.failed`), `.notDetermined` upgrading to `.authorized` (`.sent`), `.denied` (`.denied`), and thrown add error (`.failed`).
   - `notifyOtp(...)` respects Focus Mode hold (does not enqueue to center), respects `NotificationRulesStore` suppression/silent sound flag, and attaches `otp_code` userInfo + `otp` category + identifier `otp-<code>`.
   - `notifyNewMail(...)` attaches `message_id` userInfo, `plume-inbox` threadIdentifier, `mail` category, and respects silent/suppressed rule decisions.
   - `notifySnoozeExpired(...)` and `notifyFollowUpDue(...)` handle blank subjects via `common.no_subject`, respect Focus Mode hold, and enqueue with `reminder` category & `plume-reminders` threadIdentifier.
   - `dismissOtpNotifications(forCode:)` trims whitespace, ignores blank codes, removes `otp-<code>` immediately, and removes any delivered notifications whose `userInfo["otp_code"]` matches.
   - `dispatchRoute(_:notificationIdentifier:)` (exposed as `internal` for testing) removes the delivered notification only for non-activating `.mail` actions when delivery is enabled, and calls `onMailAction` / `onOpenMessage` appropriately.

## Non-Goals
- Do not change any notification UX, `NotificationRulesStore` matching semantics, `FocusModeController` policy, or localized strings (`Localizable.strings` is untouched).
- Do not add any third-party Swift packages.
- Do not alter `NotificationService.shared` behavior in the real `.app` bundle.

## Design
### Protocol (`NotificationCenterClient`)
Keep the abstraction minimal and colocated in `apple/Sources/PlumeApp/Services/NotificationService.swift` (well within the 800-line ceiling):

```swift
struct DeliveredNotificationSnapshot: Sendable, Equatable {
    let identifier: String
    let otpCode: String?
}

protocol NotificationCenterClient: AnyObject, Sendable {
    func setDelegate(_ delegate: UNUserNotificationCenterDelegate?)
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func requestAuthorization(
        options: UNAuthorizationOptions,
        completionHandler: @escaping @Sendable (Bool, Error?) -> Void
    )
    func authorizationStatus() async -> UNAuthorizationStatus
    func add(_ request: UNNotificationRequest) async throws
    func add(_ request: UNNotificationRequest)
    func deliveredNotifications() async -> [DeliveredNotificationSnapshot]
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
}
```

### System Adapter (`SystemNotificationCenterClient`)
- Wraps `UNUserNotificationCenter.current()` with `@unchecked Sendable` (or fetches `.current()` lazily per call rather than storing non-Sendable state across isolation boundaries).
- Wait: avoid calling `UNUserNotificationCenter.current()` in SwiftPM CLI test runs when `isAppBundle` is false — so `NotificationService.shared` should lazily resolve the system adapter only when `isAppBundle == true` (or construct `SystemNotificationCenterClient` lazily without invoking `.current()` in `init()`).
- Maps `UNNotification` to `DeliveredNotificationSnapshot(identifier: $0.request.identifier, otpCode: $0.request.content.userInfo["otp_code"] as? String)`.

### Injectable Initializer
```swift
init(
    centerClient: (any NotificationCenterClient)? = nil,
    isAppBundleProvider: @escaping @Sendable () -> Bool = {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }
)
```
Note: `private lazy var resolvedClient: any NotificationCenterClient` or a helper `private func activeCenter() -> (any NotificationCenterClient)?` that returns `nil` whenever `!isAppBundleProvider()`, and otherwise returns the injected `centerClient` or a `SystemNotificationCenterClient()`.

### File Size Compliance
- `apple/Sources/PlumeApp/Services/NotificationService.swift`: ~371 -> ~460 lines (limit 800).
- `apple/Tests/PlumeAppTests/NotificationServiceTests.swift`: new file, ~260–380 lines (limit 1,000).

## Verification Plan
- `swift build --package-path apple` (compiles cleanly with zero warnings).
- `bash scripts/check-file-lines.sh`.
- Optional/release gate: `swift test --package-path apple --disable-xctest --filter NotificationServiceTests`.
