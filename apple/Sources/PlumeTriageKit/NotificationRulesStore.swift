import Foundation
import PlumeModels
import Observation

/// Observable store managing `NotificationRulesConfig` with `UserDefaults` persistence
/// and strict `--demo` in-memory isolation.
@MainActor
@Observable
public final class NotificationRulesStore {
    public static let shared = NotificationRulesStore()
    public static let defaultsKey = "plume.notificationRules.config.v1"

    private let defaults: UserDefaults
    public private(set) var isDemoMode: Bool
    private var hasMutatedDemoState: Bool = false

    public var config: NotificationRulesConfig {
        didSet {
            guard oldValue != config else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                Self.saveConfig(config, to: defaults)
            }
        }
    }

    public init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.config = Self.demoDefaultConfig()
        } else {
            self.config = Self.loadConfig(from: defaults)
        }
    }

    /// Switches into in-memory demo mode without reading or mutating `UserDefaults`.
    public func configureDemoModeIfNeeded(isDemo: Bool, accountIds: [String] = []) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            config = Self.demoDefaultConfig(accountIds: accountIds)
            hasMutatedDemoState = false
            return
        }
        if !hasMutatedDemoState && config.accountModes.isEmpty && accountIds.count >= 2 {
            var seeded = config
            seeded.accountModes[accountIds[1]] = .primaryAndVip
            config = seeded
            hasMutatedDemoState = false
        }
    }

    public func setDeliveryMode(_ mode: NotificationDeliveryMode, for category: NotificationRuleCategory) {
        var updated = config
        updated.categoryModes[category] = mode
        config = updated
    }

    public func setAccountMode(_ mode: AccountNotificationMode, for accountId: String) {
        guard !accountId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var updated = config
        if mode == .inherit {
            updated.accountModes.removeValue(forKey: accountId)
        } else {
            updated.accountModes[accountId] = mode
        }
        config = updated
    }

    public func setContentPrivacy(_ privacy: NotificationContentPrivacy) {
        var updated = config
        updated.contentPrivacy = privacy
        config = updated
    }

    /// Normalizes, validates, and inserts or updates a sender/domain exception rule.
    /// Returns `nil` when `rawPattern` is invalid.
    @discardableResult
    public func upsertSenderRule(
        pattern rawPattern: String,
        action: SenderNotificationAction,
        isEnabled: Bool = true
    ) -> SenderNotificationRule? {
        guard let normalized = SenderNotificationRule.normalizePattern(rawPattern) else {
            return nil
        }
        var updated = config
        if let idx = updated.senderRules.firstIndex(where: { $0.pattern == normalized }) {
            updated.senderRules[idx].action = action
            updated.senderRules[idx].isEnabled = isEnabled
            let rule = updated.senderRules[idx]
            config = updated
            return rule
        }
        let rule = SenderNotificationRule(
            pattern: normalized,
            action: action,
            isEnabled: isEnabled
        )
        updated.senderRules.insert(rule, at: 0)
        config = updated
        return rule
    }

    public func removeSenderRule(id: String) {
        var updated = config
        updated.senderRules.removeAll { $0.id == id }
        config = updated
    }

    public func toggleSenderRuleEnabled(id: String) {
        var updated = config
        guard let idx = updated.senderRules.firstIndex(where: { $0.id == id }) else { return }
        updated.senderRules[idx].isEnabled.toggle()
        config = updated
    }

    public func toggleSenderRuleAction(id: String) {
        var updated = config
        guard let idx = updated.senderRules.firstIndex(where: { $0.id == id }) else { return }
        updated.senderRules[idx].action = updated.senderRules[idx].action == .always ? .muted : .always
        config = updated
    }

    public func resetToDefaults(accountIds: [String] = []) {
        if isDemoMode {
            hasMutatedDemoState = true
            config = Self.demoDefaultConfig(accountIds: accountIds)
        } else {
            defaults.removeObject(forKey: Self.defaultsKey)
            config = .default
        }
    }

    public func evaluate(
        _ input: NotificationEvalInput,
        focusDecision: NotificationDeliveryDecision = .deliver
    ) -> NotificationEvalResult {
        NotificationRulesEngine.evaluate(
            config: config,
            input: input,
            focusDecision: focusDecision
        )
    }

    public static func demoDefaultConfig(accountIds: [String] = []) -> NotificationRulesConfig {
        var accountModes: [String: AccountNotificationMode] = [:]
        if accountIds.count >= 2 {
            accountModes[accountIds[1]] = .primaryAndVip
        }
        return NotificationRulesConfig(
            categoryModes: NotificationRulesConfig.defaultCategoryModes,
            accountModes: accountModes,
            senderRules: [
                SenderNotificationRule(
                    id: "demo-ceo-always",
                    pattern: "ceo@acme.io",
                    action: .always,
                    isEnabled: true
                ),
                SenderNotificationRule(
                    id: "demo-promo-muted",
                    pattern: "@promo.example",
                    action: .muted,
                    isEnabled: true
                ),
            ],
            contentPrivacy: .senderAndSubject
        )
    }

    private static func loadConfig(from defaults: UserDefaults) -> NotificationRulesConfig {
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(NotificationRulesConfig.self, from: data) else {
            return .default
        }
        return decoded
    }

    private static func saveConfig(_ config: NotificationRulesConfig, to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(config) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}
