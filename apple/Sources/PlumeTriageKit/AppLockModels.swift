import Foundation
import PlumeModels

/// Inactivity auto-lock duration presets for native biometric App Lock.
public enum AppLockTimeout: Int, Codable, CaseIterable, Identifiable, Sendable, Equatable {
    case never = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case thirtyMinutes = 1800

    public var id: Int { rawValue }

    /// Idle threshold in seconds, or `nil` when set to `.never`.
    public var seconds: TimeInterval? {
        self == .never ? nil : TimeInterval(rawValue)
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .never: AppLockL10n.string("app_lock.timeout.never", localeCode: localeCode)
        case .oneMinute: AppLockL10n.string("app_lock.timeout.1m", localeCode: localeCode)
        case .fiveMinutes: AppLockL10n.string("app_lock.timeout.5m", localeCode: localeCode)
        case .fifteenMinutes: AppLockL10n.string("app_lock.timeout.15m", localeCode: localeCode)
        case .thirtyMinutes: AppLockL10n.string("app_lock.timeout.30m", localeCode: localeCode)
        }
    }
}

/// Persistent App Lock configuration with strict `--demo` in-memory isolation.
public struct AppLockConfig: Codable, Equatable, Sendable {
    public static let defaultsKey = "plume.privacy.app_lock_config"

    public var isEnabled: Bool
    public var timeout: AppLockTimeout
    public var lockOnSleep: Bool
    public var blurWhenInactive: Bool

    public init(
        isEnabled: Bool = false,
        timeout: AppLockTimeout = .fiveMinutes,
        lockOnSleep: Bool = true,
        blurWhenInactive: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.timeout = timeout
        self.lockOnSleep = lockOnSleep
        self.blurWhenInactive = blurWhenInactive
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        let timeout = try container.decodeIfPresent(AppLockTimeout.self, forKey: .timeout) ?? .fiveMinutes
        let lockOnSleep = try container.decodeIfPresent(Bool.self, forKey: .lockOnSleep) ?? true
        let blurWhenInactive = try container.decodeIfPresent(Bool.self, forKey: .blurWhenInactive) ?? false
        self.init(
            isEnabled: isEnabled,
            timeout: timeout,
            lockOnSleep: lockOnSleep,
            blurWhenInactive: blurWhenInactive
        )
    }

    /// Loads App Lock preferences, returning clean defaults without reading `UserDefaults`
    /// when `--demo` mode is active.
    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> AppLockConfig {
        guard !isDemoMode,
              let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(AppLockConfig.self, from: data) else {
            return AppLockConfig()
        }
        return decoded
    }

    /// Saves App Lock preferences unless `--demo` mode is active.
    public static func save(
        _ config: AppLockConfig,
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode, let data = try? JSONEncoder().encode(config) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}

/// Reason why the App Lock overlay is currently presented.
public enum AppLockReason: String, Codable, Equatable, Sendable {
    case manual
    case inactivityTimeout
    case systemSleep
    case preview

    public var isPreview: Bool {
        self == .preview
    }

    public var systemImage: String {
        switch self {
        case .manual: "lock.fill"
        case .inactivityTimeout: "timer"
        case .systemSleep: "moon.zzz.fill"
        case .preview: "eye.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .manual: AppLockL10n.string("app_lock.reason.manual", localeCode: localeCode)
        case .inactivityTimeout: AppLockL10n.string("app_lock.reason.timeout", localeCode: localeCode)
        case .systemSleep: AppLockL10n.string("app_lock.reason.sleep", localeCode: localeCode)
        case .preview: AppLockL10n.string("app_lock.reason.preview", localeCode: localeCode)
        }
    }
}

/// Framework-agnostic representation of `LABiometryType` so policy mapping stays testable in `PlumeModels`.
public enum AppLockHardwareBiometry: Equatable, Sendable {
    case none
    case touchID
    case faceID
    case opticID
}

/// Hardware-adaptive authentication capability reported to Settings and the Lock Overlay.
public enum AppLockBiometryKind: String, Codable, Equatable, Sendable {
    case touchID
    case opticID
    case faceID
    case passcodeOnly
    case unavailable

    public var systemImage: String {
        switch self {
        case .touchID: "touchid"
        case .opticID: "opticid"
        case .faceID: "faceid"
        case .passcodeOnly: "lock.shield.fill"
        case .unavailable: "exclamationmark.shield.fill"
        }
    }

    public func badgeTitle(localeCode: String) -> String {
        switch self {
        case .touchID: AppLockL10n.string("app_lock.biometry.touch_id", localeCode: localeCode)
        case .opticID: AppLockL10n.string("app_lock.biometry.optic_id", localeCode: localeCode)
        case .faceID: AppLockL10n.string("app_lock.biometry.face_id", localeCode: localeCode)
        case .passcodeOnly: AppLockL10n.string("app_lock.biometry.passcode_only", localeCode: localeCode)
        case .unavailable: AppLockL10n.string("app_lock.biometry.unavailable", localeCode: localeCode)
        }
    }

    public func unlockButtonTitle(localeCode: String) -> String {
        switch self {
        case .touchID: AppLockL10n.string("app_lock.overlay.unlock_touch_id", localeCode: localeCode)
        case .opticID: AppLockL10n.string("app_lock.overlay.unlock_optic_id", localeCode: localeCode)
        case .faceID: AppLockL10n.string("app_lock.overlay.unlock_face_id", localeCode: localeCode)
        case .passcodeOnly: AppLockL10n.string("app_lock.overlay.unlock_password", localeCode: localeCode)
        case .unavailable: AppLockL10n.string("app_lock.overlay.unlock_generic", localeCode: localeCode)
        }
    }
}

/// Outcome of a single authentication attempt.
public enum AppLockAuthResult: Equatable, Sendable {
    case success
    case cancelled
    case failed(message: String?)
    case unavailable
}

/// Mockable authentication provider backed by macOS `LocalAuthentication` in production.
public protocol AppLockAuthenticating: Sendable {
    func biometryAvailability() -> AppLockBiometryKind
    func authenticate(localizedReason: String) async -> AppLockAuthResult
}

/// Deterministic unlock transition result produced by `AppLockPolicyEngine`.
public struct AppLockUnlockEvaluation: Equatable, Sendable {
    public let shouldUnlock: Bool
    public let nextAttemptCount: Int
    public let errorKey: String?
    public let suggestPasscodeFallback: Bool

    public init(
        shouldUnlock: Bool,
        nextAttemptCount: Int,
        errorKey: String?,
        suggestPasscodeFallback: Bool
    ) {
        self.shouldUnlock = shouldUnlock
        self.nextAttemptCount = nextAttemptCount
        self.errorKey = errorKey
        self.suggestPasscodeFallback = suggestPasscodeFallback
    }

    public func localizedErrorMessage(localeCode: String) -> String? {
        guard let errorKey else { return nil }
        switch errorKey {
        case "app_lock.error.failed", "app_lock.error.passcode_fallback":
            return AppLockL10n.format(errorKey, localeCode: localeCode, Int64(max(1, nextAttemptCount)))
        default:
            return AppLockL10n.string(errorKey, localeCode: localeCode)
        }
    }
}

/// Pure, deterministic state-machine rules for auto-lock timing, capability mapping, and unlock retries.
public enum AppLockPolicyEngine: Sendable {
    public static let passcodeFallbackThreshold = 3

    /// Returns `true` when inactivity has reached or exceeded the configured timeout,
    /// suppressing auto-lock when disabled, `.never`, clock skew is negative, or `--demo` is active.
    public static func shouldAutoLock(
        config: AppLockConfig,
        lastActivityTs: TimeInterval,
        nowTs: TimeInterval,
        isDemoMode: Bool
    ) -> Bool {
        guard !isDemoMode, config.isEnabled else { return false }
        guard let threshold = config.timeout.seconds else { return false }
        guard nowTs >= lastActivityTs else { return false }
        return (nowTs - lastActivityTs) >= threshold
    }

    /// Returns `true` when system sleep should engage the App Lock shield.
    public static func shouldLockOnSleep(config: AppLockConfig, isDemoMode: Bool) -> Bool {
        !isDemoMode && config.isEnabled && config.lockOnSleep
    }

    /// Returns `true` when the lightweight non-blocking blur veil should conceal inactive windows.
    public static func shouldShowInactiveVeil(
        config: AppLockConfig,
        isAppActive: Bool,
        isLocked: Bool
    ) -> Bool {
        config.isEnabled && config.blurWhenInactive && !isAppActive && !isLocked
    }

    /// Maps `LAContext` policy evaluation capabilities into a hardware-adaptive `AppLockBiometryKind`.
    public static func mapBiometryCapability(
        canEvaluateBiometrics: Bool,
        hardwareBiometry: AppLockHardwareBiometry,
        canEvaluateOwnerAuth: Bool
    ) -> AppLockBiometryKind {
        if canEvaluateBiometrics {
            switch hardwareBiometry {
            case .touchID: return .touchID
            case .opticID: return .opticID
            case .faceID: return .faceID
            case .none: break
            }
        }
        return canEvaluateOwnerAuth ? .passcodeOnly : .unavailable
    }

    /// Evaluates a failed unlock attempt count and escalates guidance to macOS login password fallback.
    public static func evaluateUnlockFailure(attemptCount: Int) -> AppLockUnlockEvaluation {
        let normalizedAttempts = max(1, attemptCount)
        let suggestFallback = normalizedAttempts >= passcodeFallbackThreshold
        return AppLockUnlockEvaluation(
            shouldUnlock: false,
            nextAttemptCount: normalizedAttempts,
            errorKey: suggestFallback ? "app_lock.error.passcode_fallback" : "app_lock.error.failed",
            suggestPasscodeFallback: suggestFallback
        )
    }

    /// Maps a raw `AppLockAuthResult` into the next lock-screen state transition.
    public static func evaluateUnlockResult(
        _ result: AppLockAuthResult,
        currentAttemptCount: Int
    ) -> AppLockUnlockEvaluation {
        switch result {
        case .success:
            return AppLockUnlockEvaluation(
                shouldUnlock: true,
                nextAttemptCount: 0,
                errorKey: nil,
                suggestPasscodeFallback: false
            )
        case .cancelled:
            return AppLockUnlockEvaluation(
                shouldUnlock: false,
                nextAttemptCount: max(0, currentAttemptCount),
                errorKey: "app_lock.error.cancelled",
                suggestPasscodeFallback: false
            )
        case .unavailable:
            return AppLockUnlockEvaluation(
                shouldUnlock: false,
                nextAttemptCount: max(0, currentAttemptCount),
                errorKey: "app_lock.error.unavailable",
                suggestPasscodeFallback: false
            )
        case .failed:
            return evaluateUnlockFailure(attemptCount: max(0, currentAttemptCount) + 1)
        }
    }

    /// Runs an authentication pass via `authenticator` and resolves the resulting unlock transition.
    public static func performUnlock(
        using authenticator: any AppLockAuthenticating,
        currentAttemptCount: Int,
        localizedReason: String
    ) async -> AppLockUnlockEvaluation {
        let result = await authenticator.authenticate(localizedReason: localizedReason)
        return evaluateUnlockResult(result, currentAttemptCount: currentAttemptCount)
    }
}
