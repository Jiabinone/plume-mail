# Ticket 01: NotificationService UserNotificationCenter Protocol & Mock-Center Tests

- **ID**: `notification-service-center-protocol-01`
- **Slug**: `notification-service-center-protocol`
- **Spec**: `docs/specs/notification-service-center-protocol.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **Is Cleanup**: `true`
- **Digested Queue Item**:
  - `[8] [notification-rules-matrix-01] NotificationService 底层调用 UNUserNotificationCenter.current() 仅在 .app bundle 环境触发系统通知投递；如后续需要针对 NotificationService 构建全链路 mock center 单测，可为 UNUserNotificationCenter 抽象轻量投递协议。`

## Owned Paths
- `apple/Sources/PlumeApp/Services/NotificationService.swift`
- `apple/Tests/PlumeAppTests/NotificationServiceTests.swift`

## Strict Constraints
- Do NOT edit `en.lproj/Localizable.strings`, `zh-Hans.lproj/Localizable.strings`, or any file outside Owned Paths.
- Do NOT add any third-party Swift dependencies.
- Keep `NotificationService.swift` ≤ 800 lines and `NotificationServiceTests.swift` ≤ 1,000 lines.
- Ensure `SystemNotificationCenterClient` never calls `UNUserNotificationCenter.current()` when `isAppBundleProvider()` returns `false` (prevents crashes in `swift test` CLI host).
- Preserve 100% source compatibility for `NotificationService.shared` and all existing callers.

## Implementation Checklist
1. In `apple/Sources/PlumeApp/Services/NotificationService.swift`:
   - Define `DeliveredNotificationSnapshot` (`Sendable`, `Equatable`), `NotificationCenterClient` protocol, and `SystemNotificationCenterClient` adapter.
   - Add injectable `init(centerClient:isAppBundleProvider:)` on `NotificationService` while keeping `static let shared = NotificationService()`.
   - Replace all direct `UNUserNotificationCenter.current()` calls with the injected/adapter client gated by `isAppBundleProvider()`.
   - Expose `dispatchRoute(_ route: NotificationRouteResult, notificationIdentifier: String)` as `internal` (removing `private`) so tests can verify notification removal & callback routing directly.
   - Keep `dismissOtpNotifications(forCode:)` deterministic: capture the client before spawning the utility Task so async removal uses the same mock center (never leaks to `UNUserNotificationCenter.current()`).
2. Add `apple/Tests/PlumeAppTests/NotificationServiceTests.swift` using Swift Testing (`import Testing`, `@MainActor`, locked thread-safe `MockNotificationCenterClient`):
   - `configure` registers `otp`, `mail`, `reminder` categories, assigns delegate, and requests auth.
   - Non-bundle mode returns `.notDetermined` for auth queries, `.failed` for `sendTestNotification`, and never invokes client methods.
   - `sendTestNotification` covers `.authorized`, `.notDetermined` -> `.authorized`, `.denied`, and thrown error.
   - `notifyOtp`, `notifyNewMail`, `notifySnoozeExpired`, `notifyFollowUpDue` verify payloads (identifier, category, threadIdentifier, userInfo, sound, localized empty-subject fallback) and Focus Mode hold behavior.
   - `notifyNewMail` / `notifyOtp` verify `NotificationRulesStore` integration (restore global store state in `defer`!).
   - `dismissOtpNotifications(forCode:)` removes exact identifier and delivered snapshots matching trimmed `otp_code`, ignoring blank codes.
   - `dispatchRoute` removes delivered notification for non-activating `.mail` actions (e.g. `.markRead`) and retains it for activating `.open` action.
3. Verify:
   - `bash scripts/check-file-lines.sh`
   - `swift build --package-path apple`
   - (If running tests in worker) `swift test --package-path apple --disable-xctest --filter NotificationServiceTests`
   - Note: Because `FocusModeController.shared` and `NotificationRulesStore.shared` are global singletons, serialize/restore state cleanly inside each test via `defer`.

## Acceptance Criteria
- Zero direct `UNUserNotificationCenter.current()` calls remain inside `NotificationService` methods (confined to `SystemNotificationCenterClient`).
- All existing callers compile unchanged.
- `NotificationServiceTests` runs cleanly under `swift test --disable-xctest` without needing a `.app` bundle or macOS notification permissions.
- Production file ≤ 800 lines, test file ≤ 1,000 lines.
