import Foundation
import LocalAuthentication
import PlumeModels
import PlumeTriageKit

/// Production `LocalAuthentication` adapter backed by Touch ID / Apple Watch / macOS login password.
package struct LocalAuthenticationAppLockAuthenticator: AppLockAuthenticating {

    package init() {}
    package func biometryAvailability() -> AppLockBiometryKind {
        let context = LAContext()
        var bioError: NSError?
        let canBio = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError)
        let hardware: AppLockHardwareBiometry
        switch context.biometryType {
        case .touchID:
            hardware = .touchID
        case .faceID:
            hardware = .faceID
        case .opticID:
            hardware = .opticID
        case .none:
            hardware = .none
        @unknown default:
            hardware = .none
        }

        var ownerError: NSError?
        let canOwner = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &ownerError)
        return AppLockPolicyEngine.mapBiometryCapability(
            canEvaluateBiometrics: canBio,
            hardwareBiometry: hardware,
            canEvaluateOwnerAuth: canOwner
        )
    }

    package func authenticate(localizedReason: String) async -> AppLockAuthResult {
        let context = LAContext()
        var canEvalError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &canEvalError) else {
            return .unavailable
        }

        do {
            let authenticated = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: localizedReason
            )
            return authenticated ? .success : .failed(message: nil)
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel:
                return .cancelled
            case .biometryNotAvailable, .passcodeNotSet:
                return .unavailable
            default:
                return .failed(message: error.localizedDescription)
            }
        } catch {
            return .failed(message: error.localizedDescription)
        }
    }
}

/// Coordinates native biometric / device-owner authentication for Plume Mail.
@MainActor
package final class AppLockService {
    package static let shared = AppLockService()

    private let authenticator: any AppLockAuthenticating

    package init(authenticator: any AppLockAuthenticating = LocalAuthenticationAppLockAuthenticator()) {
        self.authenticator = authenticator
    }

    package func biometryAvailability() -> AppLockBiometryKind {
        authenticator.biometryAvailability()
    }

    package func authenticate(
        currentAttemptCount: Int,
        localeCode: String
    ) async -> AppLockUnlockEvaluation {
        let reason = AppLockL10n.string("app_lock.prompt.reason", localeCode: localeCode)
        return await AppLockPolicyEngine.performUnlock(
            using: authenticator,
            currentAttemptCount: currentAttemptCount,
            localizedReason: reason
        )
    }
}
