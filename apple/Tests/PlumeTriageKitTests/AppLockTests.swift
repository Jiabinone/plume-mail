import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private struct MockAppLockAuthenticator: AppLockAuthenticating {
    let capability: AppLockBiometryKind
    let nextResult: AppLockAuthResult

    func biometryAvailability() -> AppLockBiometryKind {
        capability
    }

    func authenticate(localizedReason: String) async -> AppLockAuthResult {
        nextResult
    }
}

@Suite("AppLock Policy, Persistence, Auth & L10n Tests")
struct AppLockTests {
    // MARK: - Auto-Lock Policy Matrix

    @Test func shouldAutoLockCoversAllTimeoutsAndBoundaries() {
        let baseTs: TimeInterval = 1_750_000_000

        // Disabled config never locks regardless of elapsed time.
        let disabled = AppLockConfig(isEnabled: false, timeout: .oneMinute)
        #expect(!AppLockPolicyEngine.shouldAutoLock(
            config: disabled,
            lastActivityTs: baseTs,
            nowTs: baseTs + 3_600,
            isDemoMode: false
        ))

        // .never timeout never auto-locks even when enabled.
        let neverConfig = AppLockConfig(isEnabled: true, timeout: .never)
        #expect(!AppLockPolicyEngine.shouldAutoLock(
            config: neverConfig,
            lastActivityTs: baseTs,
            nowTs: baseTs + 86_400,
            isDemoMode: false
        ))

        // Negative clock skew never triggers a false lock.
        let oneMinConfig = AppLockConfig(isEnabled: true, timeout: .oneMinute)
        #expect(!AppLockPolicyEngine.shouldAutoLock(
            config: oneMinConfig,
            lastActivityTs: baseTs,
            nowTs: baseTs - 30,
            isDemoMode: false
        ))

        // --demo always suppresses automatic timeout locking.
        #expect(!AppLockPolicyEngine.shouldAutoLock(
            config: oneMinConfig,
            lastActivityTs: baseTs,
            nowTs: baseTs + 600,
            isDemoMode: true
        ))

        // Exact boundary checks across all timed presets.
        let presets: [(AppLockTimeout, TimeInterval)] = [
            (.oneMinute, 60),
            (.fiveMinutes, 300),
            (.fifteenMinutes, 900),
            (.thirtyMinutes, 1800),
        ]
        for (timeout, expectedSeconds) in presets {
            let cfg = AppLockConfig(isEnabled: true, timeout: timeout)
            #expect(timeout.seconds == expectedSeconds)
            #expect(!AppLockPolicyEngine.shouldAutoLock(
                config: cfg,
                lastActivityTs: baseTs,
                nowTs: baseTs + expectedSeconds - 0.1,
                isDemoMode: false
            ))
            #expect(AppLockPolicyEngine.shouldAutoLock(
                config: cfg,
                lastActivityTs: baseTs,
                nowTs: baseTs + expectedSeconds,
                isDemoMode: false
            ))
            #expect(AppLockPolicyEngine.shouldAutoLock(
                config: cfg,
                lastActivityTs: baseTs,
                nowTs: baseTs + expectedSeconds + 12,
                isDemoMode: false
            ))
        }
    }

    @Test func sleepAndInactiveVeilPolicyRules() {
        let activeConfig = AppLockConfig(
            isEnabled: true,
            timeout: .fiveMinutes,
            lockOnSleep: true,
            blurWhenInactive: true
        )
        #expect(AppLockPolicyEngine.shouldLockOnSleep(config: activeConfig, isDemoMode: false))
        #expect(!AppLockPolicyEngine.shouldLockOnSleep(config: activeConfig, isDemoMode: true))

        #expect(AppLockPolicyEngine.shouldShowInactiveVeil(config: activeConfig, isAppActive: false, isLocked: false))
        #expect(!AppLockPolicyEngine.shouldShowInactiveVeil(config: activeConfig, isAppActive: true, isLocked: false))
        #expect(!AppLockPolicyEngine.shouldShowInactiveVeil(config: activeConfig, isAppActive: false, isLocked: true))

        let disabledConfig = AppLockConfig(isEnabled: false, blurWhenInactive: true)
        #expect(!AppLockPolicyEngine.shouldShowInactiveVeil(config: disabledConfig, isAppActive: false, isLocked: false))
    }

    // MARK: - UserDefaults Persistence & Demo Isolation

    @Test func configPersistenceRoundTripAndDemoIsolation() {
        let suiteName = "plume.applock.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let custom = AppLockConfig(
            isEnabled: true,
            timeout: .fifteenMinutes,
            lockOnSleep: false,
            blurWhenInactive: true
        )

        // Saving in demo mode must not write to UserDefaults.
        AppLockConfig.save(custom, to: defaults, isDemoMode: true)
        #expect(defaults.data(forKey: AppLockConfig.defaultsKey) == nil)
        #expect(AppLockConfig.load(from: defaults, isDemoMode: false) == AppLockConfig())

        // Normal save & load round-trip.
        AppLockConfig.save(custom, to: defaults, isDemoMode: false)
        #expect(AppLockConfig.load(from: defaults, isDemoMode: false) == custom)

        // Loading in demo mode must ignore persisted defaults and return clean defaults.
        #expect(AppLockConfig.load(from: defaults, isDemoMode: true) == AppLockConfig())
    }

    // MARK: - Capability Mapping & Mock Authentication Transitions

    @Test func biometryCapabilityMappingCoversHardwareAndFallbacks() {
        #expect(AppLockPolicyEngine.mapBiometryCapability(
            canEvaluateBiometrics: true,
            hardwareBiometry: .touchID,
            canEvaluateOwnerAuth: true
        ) == .touchID)

        #expect(AppLockPolicyEngine.mapBiometryCapability(
            canEvaluateBiometrics: true,
            hardwareBiometry: .opticID,
            canEvaluateOwnerAuth: true
        ) == .opticID)

        #expect(AppLockPolicyEngine.mapBiometryCapability(
            canEvaluateBiometrics: true,
            hardwareBiometry: .faceID,
            canEvaluateOwnerAuth: true
        ) == .faceID)

        #expect(AppLockPolicyEngine.mapBiometryCapability(
            canEvaluateBiometrics: false,
            hardwareBiometry: .touchID,
            canEvaluateOwnerAuth: true
        ) == .passcodeOnly)

        #expect(AppLockPolicyEngine.mapBiometryCapability(
            canEvaluateBiometrics: false,
            hardwareBiometry: .none,
            canEvaluateOwnerAuth: false
        ) == .unavailable)
    }

    @Test func mockAuthenticatorHandlesSuccessCancelAndFailureEscalation() async {
        let successMock = MockAppLockAuthenticator(capability: .touchID, nextResult: .success)
        #expect(successMock.biometryAvailability() == .touchID)
        let okEval = await AppLockPolicyEngine.performUnlock(
            using: successMock,
            currentAttemptCount: 2,
            localizedReason: "Unlock"
        )
        #expect(okEval.shouldUnlock)
        #expect(okEval.nextAttemptCount == 0)
        #expect(okEval.errorKey == nil)

        let cancelMock = MockAppLockAuthenticator(capability: .touchID, nextResult: .cancelled)
        let cancelEval = await AppLockPolicyEngine.performUnlock(
            using: cancelMock,
            currentAttemptCount: 1,
            localizedReason: "Unlock"
        )
        #expect(!cancelEval.shouldUnlock)
        #expect(cancelEval.nextAttemptCount == 1)
        #expect(cancelEval.errorKey == "app_lock.error.cancelled")
        #expect(!cancelEval.suggestPasscodeFallback)

        let failMock = MockAppLockAuthenticator(capability: .passcodeOnly, nextResult: .failed(message: "bad"))
        let fail1 = await AppLockPolicyEngine.performUnlock(
            using: failMock,
            currentAttemptCount: 0,
            localizedReason: "Unlock"
        )
        #expect(!fail1.shouldUnlock)
        #expect(fail1.nextAttemptCount == 1)
        #expect(fail1.errorKey == "app_lock.error.failed")
        #expect(!fail1.suggestPasscodeFallback)

        let fail3 = await AppLockPolicyEngine.performUnlock(
            using: failMock,
            currentAttemptCount: 2,
            localizedReason: "Unlock"
        )
        #expect(!fail3.shouldUnlock)
        #expect(fail3.nextAttemptCount == 3)
        #expect(fail3.errorKey == "app_lock.error.passcode_fallback")
        #expect(fail3.suggestPasscodeFallback)
        #expect(fail3.localizedErrorMessage(localeCode: "en")?.contains("3") == true)
        #expect(fail3.localizedErrorMessage(localeCode: "zh-Hans")?.contains("3") == true)
    }

    // MARK: - Localization Parity

    @Test func appLockL10nHasExactEnAndZhKeyAndPlaceholderParity() {
        let enKeys = Set(AppLockL10n.enTable.keys)
        let zhKeys = Set(AppLockL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let placeholderRegex = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|d|@|f)")

        func placeholders(in text: String) -> [String] {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            return placeholderRegex.matches(in: text, range: range).compactMap { match in
                Range(match.range, in: text).map { String(text[$0]) }
            }
        }

        for key in enKeys {
            let en = AppLockL10n.enTable[key] ?? ""
            let zh = AppLockL10n.zhHansTable[key] ?? ""
            #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(placeholders(in: en) == placeholders(in: zh))
        }

        for timeout in AppLockTimeout.allCases {
            #expect(!timeout.localizedTitle(localeCode: "en").isEmpty)
            #expect(!timeout.localizedTitle(localeCode: "zh-Hans").isEmpty)
        }
        for reason in [AppLockReason.manual, .inactivityTimeout, .systemSleep, .preview] {
            #expect(!reason.localizedTitle(localeCode: "en").isEmpty)
            #expect(!reason.localizedTitle(localeCode: "zh-Hans").isEmpty)
        }
        for kind in [AppLockBiometryKind.touchID, .opticID, .faceID, .passcodeOnly, .unavailable] {
            #expect(!kind.badgeTitle(localeCode: "en").isEmpty)
            #expect(!kind.unlockButtonTitle(localeCode: "zh-Hans").isEmpty)
        }
    }
}
