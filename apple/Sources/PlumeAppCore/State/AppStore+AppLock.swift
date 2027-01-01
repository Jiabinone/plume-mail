import AppKit
import Foundation
import Observation
import PlumeModels
import PlumeTriageKit

@MainActor
@Observable
package final class AppLockRuntime {
    package var config: AppLockConfig = AppLockConfig()
    package var hasInitializedConfig: Bool = false
    package var configuredDemoMode: Bool? = nil

    package var isLocked: Bool = false
    package var lockReason: AppLockReason? = nil
    package var isAuthenticating: Bool = false
    package var unlockAttemptCount: Int = 0
    package var unlockErrorMessage: String? = nil
    package var isAppActive: Bool = true
    package var biometryKind: AppLockBiometryKind = .unavailable
    package var lastActivityTs: TimeInterval = Date().timeIntervalSince1970

    @ObservationIgnored
    nonisolated(unsafe) var idleCheckTask: Task<Void, Never>? = nil

    @ObservationIgnored
    nonisolated(unsafe) var sleepObserver: NSObjectProtocol? = nil

    @ObservationIgnored
    nonisolated(unsafe) var activeObserver: NSObjectProtocol? = nil

    @ObservationIgnored
    nonisolated(unsafe) var resignObserver: NSObjectProtocol? = nil

    @ObservationIgnored
    nonisolated(unsafe) var eventMonitor: Any? = nil

    @ObservationIgnored
    package var isMonitoringStarted: Bool = false

    deinit {
        idleCheckTask?.cancel()
        idleCheckTask = nil
        if let sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver)
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
        if let monitor = eventMonitor {
            if Thread.isMainThread {
                NSEvent.removeMonitor(monitor)
            } else {
                DispatchQueue.main.async {
                    NSEvent.removeMonitor(monitor)
                }
            }
        }
    }
}

@MainActor
private enum AppLockRuntimeRegistry {
    static let table = NSMapTable<AppStore, AppLockRuntime>.weakToStrongObjects()

    static func runtime(for store: AppStore) -> AppLockRuntime {
        if let existing = table.object(forKey: store) {
            return existing
        }
        let created = AppLockRuntime()
        table.setObject(created, forKey: store)
        return created
    }
}

package extension AppStore {
    var isAppLockDemoActive: Bool {
        isDemoMode || launchDemoMode
    }

    var appLockRuntime: AppLockRuntime {
        let runtime = AppLockRuntimeRegistry.runtime(for: self)
        let demoActive = isAppLockDemoActive
        if !runtime.hasInitializedConfig || runtime.configuredDemoMode != demoActive {
            runtime.config = AppLockConfig.load(isDemoMode: demoActive)
            runtime.configuredDemoMode = demoActive
            runtime.hasInitializedConfig = true
        }
        return runtime
    }

    var appLockConfig: AppLockConfig {
        get { appLockRuntime.config }
        set {
            let runtime = appLockRuntime
            guard runtime.config != newValue else { return }
            runtime.config = newValue
            AppLockConfig.save(newValue, isDemoMode: isAppLockDemoActive)
            runtime.lastActivityTs = Date().timeIntervalSince1970
            rescheduleAppLockIdleTimerIfNeeded()
        }
    }

    var isAppLocked: Bool {
        appLockRuntime.isLocked
    }

    var appLockReason: AppLockReason? {
        appLockRuntime.lockReason
    }

    var isAppLockPreviewing: Bool {
        let runtime = appLockRuntime
        return runtime.isLocked && runtime.lockReason == .preview
    }

    var isAppAuthenticating: Bool {
        appLockRuntime.isAuthenticating
    }

    var appLockErrorMessage: String? {
        appLockRuntime.unlockErrorMessage
    }

    var appLockBiometryKind: AppLockBiometryKind {
        appLockRuntime.biometryKind
    }

    var isAppInactiveBlurActive: Bool {
        let runtime = appLockRuntime
        return AppLockPolicyEngine.shouldShowInactiveVeil(
            config: runtime.config,
            isAppActive: runtime.isAppActive,
            isLocked: runtime.isLocked
        )
    }

    func refreshAppLockBiometryAvailability() {
        appLockRuntime.biometryKind = AppLockService.shared.biometryAvailability()
    }

    func recordAppLockActivity(nowTs: TimeInterval = Date().timeIntervalSince1970) {
        let runtime = appLockRuntime
        guard !runtime.isLocked else { return }
        if nowTs - runtime.lastActivityTs >= 5.0 || nowTs < runtime.lastActivityTs {
            runtime.lastActivityTs = nowTs
        }
    }

    func lockAppNow(reason: AppLockReason = .manual) {
        let runtime = appLockRuntime
        refreshAppLockBiometryAvailability()
        runtime.isLocked = true
        runtime.lockReason = reason
        runtime.unlockErrorMessage = nil
        runtime.unlockAttemptCount = 0
    }

    func enterLockPreview() {
        let runtime = appLockRuntime
        refreshAppLockBiometryAvailability()
        runtime.isLocked = true
        runtime.lockReason = .preview
        runtime.unlockErrorMessage = nil
        runtime.unlockAttemptCount = 0
    }

    func exitLockPreview() {
        let runtime = appLockRuntime
        guard runtime.lockReason == .preview else { return }
        runtime.isLocked = false
        runtime.lockReason = nil
        runtime.unlockErrorMessage = nil
        runtime.unlockAttemptCount = 0
        runtime.lastActivityTs = Date().timeIntervalSince1970
    }

    func unlockApp() async {
        let runtime = appLockRuntime
        if runtime.lockReason == .preview {
            exitLockPreview()
            return
        }
        guard runtime.isLocked, !runtime.isAuthenticating else { return }
        runtime.isAuthenticating = true
        defer { runtime.isAuthenticating = false }

        let evaluation = await AppLockService.shared.authenticate(
            currentAttemptCount: runtime.unlockAttemptCount,
            localeCode: effectiveLocaleCode
        )
        if evaluation.shouldUnlock {
            runtime.isLocked = false
            runtime.lockReason = nil
            runtime.unlockAttemptCount = 0
            runtime.unlockErrorMessage = nil
            runtime.lastActivityTs = Date().timeIntervalSince1970
            refreshAppLockBiometryAvailability()
        } else {
            runtime.unlockAttemptCount = evaluation.nextAttemptCount
            runtime.unlockErrorMessage = evaluation.localizedErrorMessage(localeCode: effectiveLocaleCode)
        }
    }

    func handleAppLockDemoModeTransition(isDemo: Bool) {
        let runtime = appLockRuntime
        if isDemo {
            runtime.configuredDemoMode = true
            runtime.config = AppLockConfig.load(isDemoMode: true)
            runtime.hasInitializedConfig = true
            if runtime.isLocked && runtime.lockReason != .preview {
                runtime.isLocked = false
                runtime.lockReason = nil
                runtime.unlockErrorMessage = nil
                runtime.unlockAttemptCount = 0
            }
        }
        rescheduleAppLockIdleTimerIfNeeded()
    }

    func handleAppDidBecomeActive() {
        let runtime = appLockRuntime
        runtime.isAppActive = true
        evaluateIdleAutoLockIfNeeded()
    }

    func handleAppDidResignActive() {
        appLockRuntime.isAppActive = false
    }

    func evaluateIdleAutoLockIfNeeded(nowTs: TimeInterval = Date().timeIntervalSince1970) {
        let runtime = appLockRuntime
        guard !runtime.isLocked else { return }
        if AppLockPolicyEngine.shouldAutoLock(
            config: runtime.config,
            lastActivityTs: runtime.lastActivityTs,
            nowTs: nowTs,
            isDemoMode: isAppLockDemoActive
        ) {
            lockAppNow(reason: .inactivityTimeout)
        }
    }

    func startAppLockMonitoring() {
        let runtime = appLockRuntime
        refreshAppLockBiometryAvailability()
        runtime.isAppActive = NSApp?.isActive ?? true
        runtime.lastActivityTs = Date().timeIntervalSince1970

        if isAppLockDemoActive && runtime.isLocked && runtime.lockReason != .preview {
            runtime.isLocked = false
            runtime.lockReason = nil
        }

        if !runtime.isMonitoringStarted {
            runtime.isMonitoringStarted = true

            runtime.sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if AppLockPolicyEngine.shouldLockOnSleep(
                        config: self.appLockConfig,
                        isDemoMode: self.isAppLockDemoActive
                    ) {
                        self.lockAppNow(reason: .systemSleep)
                    }
                }
            }

            runtime.activeObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleAppDidBecomeActive()
                }
            }

            runtime.resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleAppDidResignActive()
                }
            }

            runtime.eventMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]
            ) { [weak self] event in
                self?.recordAppLockActivity()
                return event
            }
        }

        rescheduleAppLockIdleTimerIfNeeded()
    }

    func stopAppLockMonitoring() {
        let runtime = AppLockRuntimeRegistry.table.object(forKey: self)
        guard let runtime else { return }
        runtime.idleCheckTask?.cancel()
        runtime.idleCheckTask = nil
        if let observer = runtime.sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            runtime.sleepObserver = nil
        }
        if let observer = runtime.activeObserver {
            NotificationCenter.default.removeObserver(observer)
            runtime.activeObserver = nil
        }
        if let observer = runtime.resignObserver {
            NotificationCenter.default.removeObserver(observer)
            runtime.resignObserver = nil
        }
        if let monitor = runtime.eventMonitor {
            NSEvent.removeMonitor(monitor)
            runtime.eventMonitor = nil
        }
        runtime.isMonitoringStarted = false
    }

    func rescheduleAppLockIdleTimerIfNeeded() {
        let runtime = appLockRuntime
        runtime.idleCheckTask?.cancel()
        runtime.idleCheckTask = nil

        guard runtime.isMonitoringStarted,
              !isAppLockDemoActive,
              runtime.config.isEnabled,
              runtime.config.timeout.seconds != nil else {
            return
        }

        runtime.idleCheckTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self else { break }
                self.evaluateIdleAutoLockIfNeeded()
            }
        }
    }
}
