import Foundation
import Observation
import PlumeModels
import PlumeTriageKit

@MainActor
@Observable
package final class FocusModeController {
    package static let shared = FocusModeController()

    private enum Keys {
        static let prefix = "plume.focusMode."
        static let config = prefix + "config"
        static let session = prefix + "session"
        static let held = prefix + "heldNotifications"
    }

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let nowProvider: () -> Date
    private let refreshInterval: Duration
    package private(set) var isDemoMode: Bool
    private var hasMutatedDemoState: Bool = false
    private var hasSeededDemoHeld: Bool = false
    private var hasSeededDemoHeldFromMessages: Bool = false
    private var refreshTask: Task<Void, Never>?

    package var config: FocusModeConfig {
        didSet {
            guard oldValue != config else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                persistConfig()
            }
            scheduleRefreshIfNeeded()
        }
    }

    package var activeSession: FocusSession? {
        didSet {
            guard oldValue != activeSession else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                persistSession()
            }
            scheduleRefreshIfNeeded()
        }
    }

    package private(set) var heldNotifications: [HeldNotificationRecord] {
        didSet {
            guard oldValue != heldNotifications else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                persistHeldNotifications()
            }
        }
    }

    /// Lightweight tick updated periodically while a timed session or quiet schedule is enabled so SwiftUI views refresh across schedule boundaries.
    package private(set) var clockTick: Date = Date()

    package init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        calendar: Calendar = .current,
        nowProvider: @escaping () -> Date = Date.init,
        refreshInterval: Duration = .seconds(30)
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        self.calendar = calendar
        self.nowProvider = nowProvider
        self.refreshInterval = refreshInterval

        if isDemoMode {
            self.config = Self.defaultDemoConfig()
            self.activeSession = nil
            self.heldNotifications = Self.defaultDemoHeldNotifications(
                localeCode: AppLanguage.system.resolveLocaleCode()
            )
        } else {
            self.config = Self.loadConfig(from: defaults)
            self.activeSession = Self.loadActiveSession(from: defaults, now: nowProvider())
            self.heldNotifications = Self.loadHeldNotifications(from: defaults)
        }
        self.clockTick = nowProvider()

        scheduleRefreshIfNeeded()
    }

    package func configureDemoModeIfNeeded(isDemo: Bool, localeCode: String) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            config = Self.defaultDemoConfig()
            activeSession = nil
            if !hasSeededDemoHeld {
                heldNotifications = Self.defaultDemoHeldNotifications(localeCode: localeCode)
            }
            hasMutatedDemoState = false
            return
        }
        if !hasMutatedDemoState && !hasSeededDemoHeld {
            heldNotifications = Self.defaultDemoHeldNotifications(localeCode: localeCode)
            hasMutatedDemoState = false
        }
    }

    /// Seeds realistic `--demo` held notifications strictly in memory (never persisted to `UserDefaults`),
    /// binding to loaded `MessageSummary` records when available and respecting user clears/mutations.
    package func seedDemoHeldIfNeeded(
        messages: [MessageSummary],
        isDemoMode: Bool,
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        guard isDemoMode else { return }
        if !self.isDemoMode {
            self.isDemoMode = true
        }
        guard !hasMutatedDemoState else {
            hasSeededDemoHeld = true
            return
        }
        let shouldUpgradeFromMessages = !messages.isEmpty && !hasSeededDemoHeldFromMessages
        let shouldInitialSeed = !hasSeededDemoHeld && heldNotifications.isEmpty
        guard shouldUpgradeFromMessages || shouldInitialSeed else { return }

        let previousMutated = hasMutatedDemoState
        heldNotifications = FocusCatchUpEngine.demoHeldNotifications(
            messages: messages,
            now: nowProvider(),
            localeCode: localeCode
        )
        hasMutatedDemoState = previousMutated
        hasSeededDemoHeld = true
        if !messages.isEmpty {
            hasSeededDemoHeldFromMessages = true
        }
    }

    package func startSession(_ preset: FocusSessionPreset, now: Date = Date()) {
        let endsAt = preset.endDate(from: now, calendar: calendar)
        activeSession = FocusSession(startedAt: now, endsAt: endsAt, preset: preset)
        clockTick = now
        if isDemoMode && heldNotifications.isEmpty && !hasMutatedDemoState {
            heldNotifications = Self.defaultDemoHeldNotifications(
                localeCode: AppLanguage.system.resolveLocaleCode()
            )
        }
    }

    package func endSession() {
        activeSession = nil
        clockTick = nowProvider()
    }

    package func recordHeldNotification(
        messageId: String,
        senderName: String,
        subject: String,
        receivedAt: Date = Date()
    ) {
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSender = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = HeldNotificationRecord(
            id: messageId,
            senderName: trimmedSender.isEmpty ? messageId : trimmedSender,
            subject: trimmedSubject,
            receivedAt: receivedAt
        )
        heldNotifications = HeldNotificationQueue.append(record, to: heldNotifications)
    }

    package func removeHeldNotification(id: String) {
        hasSeededDemoHeld = true
        heldNotifications.removeAll { $0.id == id }
    }

    package func removeHeldNotifications(ids: Set<String>) {
        guard !ids.isEmpty else { return }
        hasSeededDemoHeld = true
        heldNotifications.removeAll { ids.contains($0.id) }
    }

    package func clearHeldNotifications() {
        hasSeededDemoHeld = true
        heldNotifications = []
    }

    package func activeReason(now: Date = Date()) -> FocusActiveReason? {
        if let session = activeSession, !session.isActive(at: now) {
            activeSession = nil
        }
        return FocusModeEvaluator.isFocusActive(
            at: now,
            config: config,
            session: activeSession,
            calendar: calendar
        )
    }

    package func isActive(now: Date = Date()) -> Bool {
        activeReason(now: now) != nil
    }

    package var shouldHideUnreadBadges: Bool {
        _ = clockTick
        return config.hideUnreadBadgesInFocus && isActive(now: nowProvider())
    }

    package func remainingSummary(localeCode: String, now: Date = Date()) -> String? {
        guard let reason = activeReason(now: now) else { return nil }
        switch reason {
        case .session(let remainingMinutes):
            return FocusModeL10n.format(
                "focus.status.session_remaining",
                localeCode: localeCode,
                Int64(remainingMinutes)
            )
        case .quietHours:
            return FocusModeL10n.string("focus.status.quiet_hours", localeCode: localeCode)
        case .weekendQuiet:
            return FocusModeL10n.string("focus.status.weekend_quiet", localeCode: localeCode)
        }
    }

    package func shouldDeliverNotification(
        isVip: Bool,
        isOtp: Bool,
        now: Date = Date()
    ) -> NotificationDeliveryDecision {
        if let session = activeSession, !session.isActive(at: now) {
            activeSession = nil
        }
        return FocusModeEvaluator.shouldDeliverNotification(
            at: now,
            config: config,
            session: activeSession,
            isVip: isVip,
            isOtp: isOtp,
            calendar: calendar
        )
    }

    // MARK: - Persistence & Periodic Refresh

    private var needsPeriodicRefresh: Bool {
        activeSession != nil || config.quietHoursEnabled || config.quietWeekendsAllDay
    }

    private func scheduleRefreshIfNeeded() {
        refreshTask?.cancel()
        refreshTask = nil

        let now = nowProvider()
        if let session = activeSession, !session.isActive(at: now) {
            activeSession = nil
            return
        }

        guard needsPeriodicRefresh else { return }

        let interval = refreshInterval
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard let self, !Task.isCancelled else { break }
                let tickNow = self.nowProvider()
                self.clockTick = tickNow
                if let current = self.activeSession, !current.isActive(at: tickNow) {
                    self.activeSession = nil
                    break
                }
                if !self.needsPeriodicRefresh {
                    break
                }
            }
        }
    }

    private func persistConfig() {
        guard let data = try? JSONEncoder().encode(config) else { return }
        defaults.set(data, forKey: Keys.config)
    }

    private func persistSession() {
        if let activeSession, let data = try? JSONEncoder().encode(activeSession) {
            defaults.set(data, forKey: Keys.session)
        } else {
            defaults.removeObject(forKey: Keys.session)
        }
    }

    private func persistHeldNotifications() {
        if let data = try? JSONEncoder().encode(heldNotifications) {
            defaults.set(data, forKey: Keys.held)
        }
    }

    private static func loadConfig(from defaults: UserDefaults) -> FocusModeConfig {
        guard let data = defaults.data(forKey: Keys.config),
              let decoded = try? JSONDecoder().decode(FocusModeConfig.self, from: data) else {
            return FocusModeConfig()
        }
        return decoded
    }

    private static func loadActiveSession(from defaults: UserDefaults, now: Date = Date()) -> FocusSession? {
        guard let data = defaults.data(forKey: Keys.session),
              let decoded = try? JSONDecoder().decode(FocusSession.self, from: data),
              decoded.isActive(at: now) else {
            return nil
        }
        return decoded
    }

    private static func loadHeldNotifications(from defaults: UserDefaults) -> [HeldNotificationRecord] {
        guard let data = defaults.data(forKey: Keys.held),
              let decoded = try? JSONDecoder().decode([HeldNotificationRecord].self, from: data) else {
            return []
        }
        return Array(decoded.suffix(HeldNotificationQueue.maxCount))
    }

    private static func defaultDemoConfig() -> FocusModeConfig {
        FocusModeConfig(
            quietHoursEnabled: true,
            quietStartMinute: FocusModeConfig.defaultQuietStartMinute,
            quietEndMinute: FocusModeConfig.defaultQuietEndMinute,
            quietWeekendsAllDay: false,
            allowVipBreakthrough: true,
            allowOtpBreakthrough: true,
            hideUnreadBadgesInFocus: true
        )
    }

    private static func defaultDemoHeldNotifications(localeCode: String) -> [HeldNotificationRecord] {
        let now = Date()
        return [
            HeldNotificationRecord(
                id: "gmail:INBOX:103",
                senderName: FocusModeL10n.string("focus.demo.held_sender_1", localeCode: localeCode),
                subject: FocusModeL10n.string("focus.demo.held_subject_1", localeCode: localeCode),
                receivedAt: now.addingTimeInterval(-18 * 60)
            ),
            HeldNotificationRecord(
                id: "gmail:INBOX:110",
                senderName: FocusModeL10n.string("focus.demo.held_sender_2", localeCode: localeCode),
                subject: FocusModeL10n.string("focus.demo.held_subject_2", localeCode: localeCode),
                receivedAt: now.addingTimeInterval(-6 * 60)
            ),
        ]
    }
}
