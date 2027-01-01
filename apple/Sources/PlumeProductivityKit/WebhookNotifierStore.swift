import Foundation
import PlumeModels
import Observation
import Security

/// Abstraction for persisting outbound webhook HMAC signing secrets outside `UserDefaults`.
public protocol WebhookSecretStoring: Sendable {
    func getSecret(forRuleId ruleId: String) -> String?
    @discardableResult
    func setSecret(_ secret: String, forRuleId ruleId: String) -> Bool
    func deleteSecret(forRuleId ruleId: String)
}

/// Thread-safe in-memory secret store used for unit tests and isolated sandboxes.
public final class InMemoryWebhookSecretStore: WebhookSecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var secrets: [String: String] = [:]

    public init() {}

    public func getSecret(forRuleId ruleId: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return secrets[ruleId]
    }

    @discardableResult
    public func setSecret(_ secret: String, forRuleId ruleId: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            secrets.removeValue(forKey: ruleId)
        } else {
            secrets[ruleId] = trimmed
        }
        return true
    }

    public func deleteSecret(forRuleId ruleId: String) {
        lock.lock()
        defer { lock.unlock() }
        secrets.removeValue(forKey: ruleId)
    }
}

/// macOS Keychain-backed store for webhook HMAC signing secrets.
public final class SystemWebhookSecretKeychain: WebhookSecretStoring, Sendable {
    public static let shared = SystemWebhookSecretKeychain()
    public static let service = "com.plumemail.webhook.signing-secret"

    public init() {}

    public func getSecret(forRuleId ruleId: String) -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrAccount: ruleId,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8)
        else {
            return nil
        }
        return value
    }

    @discardableResult
    public func setSecret(_ secret: String, forRuleId ruleId: String) -> Bool {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            deleteSecret(forRuleId: ruleId)
            return true
        }
        guard let data = trimmed.data(using: .utf8) else { return false }

        let baseQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrAccount: ruleId,
        ]
        let attributes: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            for (k, v) in attributes { addQuery[k] = v }
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }
        return false
    }

    public func deleteSecret(forRuleId ruleId: String) {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrAccount: ruleId,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// Observable store managing outbound webhook rules and bounded delivery audit logs,
/// with strict `--demo` in-memory isolation, `UserDefaults` config persistence,
/// and macOS Keychain storage for `signingSecret`.
@MainActor
@Observable
public final class WebhookNotifierStore {
    public static let shared = WebhookNotifierStore()
    public static let rulesDefaultsKey = "plume.webhookNotifier.rules.v1"
    public static let logsDefaultsKey = "plume.webhookNotifier.logs.v1"
    public static let maxLogEntries = 100

    private let defaults: UserDefaults
    private let secretStore: WebhookSecretStoring
    public private(set) var isDemoMode: Bool
    private var hasMutatedDemoState: Bool = false
    private var previousRuleIdsWithSecrets: Set<String> = []

    public var rules: [WebhookRule] {
        didSet {
            guard oldValue != rules else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                previousRuleIdsWithSecrets = Self.saveRules(
                    rules,
                    to: defaults,
                    secretStore: secretStore,
                    previousRuleIdsWithSecrets: previousRuleIdsWithSecrets
                )
            }
        }
    }

    public private(set) var logs: [WebhookDeliveryRecord] {
        didSet {
            guard oldValue != logs else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                Self.saveLogs(logs, to: defaults)
            }
        }
    }

    public init(
        defaults: UserDefaults = .standard,
        secretStore: WebhookSecretStoring = SystemWebhookSecretKeychain.shared,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.defaults = defaults
        self.secretStore = secretStore
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.rules = WebhookNotifierEngine.demoShowcaseRules()
            self.logs = WebhookNotifierEngine.demoShowcaseLogs()
        } else {
            let loaded = Self.loadRules(from: defaults, secretStore: secretStore)
            self.rules = loaded.rules
            self.previousRuleIdsWithSecrets = loaded.secretRuleIds
            self.logs = Self.loadLogs(from: defaults)
        }
    }

    /// Switches into in-memory demo mode without reading or mutating `UserDefaults` or Keychain.
    public func configureDemoModeIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            rules = WebhookNotifierEngine.demoShowcaseRules()
            logs = WebhookNotifierEngine.demoShowcaseLogs()
            hasMutatedDemoState = false
        } else if !hasMutatedDemoState && rules.isEmpty && logs.isEmpty {
            rules = WebhookNotifierEngine.demoShowcaseRules()
            logs = WebhookNotifierEngine.demoShowcaseLogs()
            hasMutatedDemoState = false
        }
    }

    public func upsertRule(_ rule: WebhookRule) {
        var sanitized = rule
        sanitized.cooldownSeconds = WebhookRule.clampedCooldown(rule.cooldownSeconds)
        if let idx = rules.firstIndex(where: { $0.id == sanitized.id }) {
            rules[idx] = sanitized
        } else {
            rules.insert(sanitized, at: 0)
        }
    }

    public func deleteRule(id: String) {
        rules.removeAll { $0.id == id }
    }

    public func toggleRuleEnabled(id: String) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[idx].enabled.toggle()
    }

    public func appendLog(_ record: WebhookDeliveryRecord) {
        var updated = logs
        updated.insert(record, at: 0)
        if updated.count > Self.maxLogEntries {
            updated = Array(updated.prefix(Self.maxLogEntries))
        }
        logs = updated
    }

    public func clearLogs() {
        logs = []
    }

    public func resetDemoDefaults() {
        guard isDemoMode else { return }
        hasMutatedDemoState = false
        rules = WebhookNotifierEngine.demoShowcaseRules()
        logs = WebhookNotifierEngine.demoShowcaseLogs()
        hasMutatedDemoState = false
    }

    // MARK: - Persistence Helpers

    private static func loadRules(
        from defaults: UserDefaults,
        secretStore: WebhookSecretStoring
    ) -> (rules: [WebhookRule], secretRuleIds: Set<String>) {
        guard let data = defaults.data(forKey: rulesDefaultsKey),
              var decoded = try? JSONDecoder().decode([WebhookRule].self, from: data) else {
            return ([], [])
        }
        var migratedPlaintext = false
        var secretRuleIds: Set<String> = []
        for idx in decoded.indices {
            let ruleId = decoded[idx].id
            let legacySecret = decoded[idx].signingSecret.trimmingCharacters(in: .whitespacesAndNewlines)
            if !legacySecret.isEmpty {
                if secretStore.setSecret(legacySecret, forRuleId: ruleId) {
                    migratedPlaintext = true
                    secretRuleIds.insert(ruleId)
                }
                decoded[idx].signingSecret = legacySecret
            } else if let stored = secretStore.getSecret(forRuleId: ruleId), !stored.isEmpty {
                decoded[idx].signingSecret = stored
                secretRuleIds.insert(ruleId)
            }
        }
        if migratedPlaintext {
            writeSanitizedRules(decoded, to: defaults)
        }
        return (decoded, secretRuleIds)
    }

    private static func saveRules(
        _ rules: [WebhookRule],
        to defaults: UserDefaults,
        secretStore: WebhookSecretStoring,
        previousRuleIdsWithSecrets: Set<String>
    ) -> Set<String> {
        var nextSecretIds: Set<String> = []
        for rule in rules {
            let trimmed = rule.signingSecret.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                if secretStore.setSecret(trimmed, forRuleId: rule.id) {
                    nextSecretIds.insert(rule.id)
                }
            } else if previousRuleIdsWithSecrets.contains(rule.id) {
                secretStore.deleteSecret(forRuleId: rule.id)
            }
        }
        let removedIds = previousRuleIdsWithSecrets.subtracting(rules.map(\.id))
        for removedId in removedIds {
            secretStore.deleteSecret(forRuleId: removedId)
        }
        writeSanitizedRules(rules, to: defaults)
        return nextSecretIds
    }

    private static func writeSanitizedRules(_ rules: [WebhookRule], to defaults: UserDefaults) {
        let sanitized = rules.map { rule -> WebhookRule in
            var copy = rule
            copy.signingSecret = ""
            return copy
        }
        guard let data = try? JSONEncoder().encode(sanitized) else { return }
        defaults.set(data, forKey: rulesDefaultsKey)
    }

    private static func loadLogs(from defaults: UserDefaults) -> [WebhookDeliveryRecord] {
        guard let data = defaults.data(forKey: logsDefaultsKey),
              let decoded = try? JSONDecoder().decode([WebhookDeliveryRecord].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(maxLogEntries))
    }

    private static func saveLogs(_ logs: [WebhookDeliveryRecord], to defaults: UserDefaults) {
        let bounded = Array(logs.prefix(maxLogEntries))
        guard let data = try? JSONEncoder().encode(bounded) else { return }
        defaults.set(data, forKey: logsDefaultsKey)
    }
}
