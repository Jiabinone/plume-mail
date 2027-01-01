import Foundation
import PlumeModels

/// Persists manual recipient email and `@domain` timezone overrides in `UserDefaults`,
/// while keeping `--demo` mode strictly isolated in memory.
public final class RecipientTimezoneStore: @unchecked Sendable {
    public static let didChangeNotification = Notification.Name("PlumeRecipientTimezoneStoreDidChange")

    private static let storageKey = "plume.compose.recipientTimezone.overrides.v1"

    private let lock = NSLock()
    private let userDefaults: UserDefaults
    private let isDemoMode: Bool
    private var overridesByKey: [String: RecipientTimezoneOverride] = [:]

    public init(
        userDefaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments
    ) {
        self.userDefaults = userDefaults
        self.isDemoMode = isDemoMode || commandLineArguments.contains("--demo")
        if !self.isDemoMode {
            loadLocked()
        }
    }

    public func allOverrides() -> [RecipientTimezoneOverride] {
        lock.lock()
        let items = Array(overridesByKey.values)
        lock.unlock()
        return items.sorted { $0.scopeKey < $1.scopeKey }
    }

    public func overridesMap() -> [String: RecipientTimezoneOverride] {
        lock.lock()
        let copy = overridesByKey
        lock.unlock()
        return copy
    }

    public func setOverride(
        emailOrDomain: String,
        isDomain: Bool,
        timeZoneId: String,
        now: Date = Date()
    ) {
        let normalizedKey = RecipientTimezoneOverride.normalizeScopeKey(emailOrDomain, isDomainScope: isDomain)
        let normalizedTz = timeZoneId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedKey.isEmpty, TimeZone(identifier: normalizedTz) != nil else { return }

        let record = RecipientTimezoneOverride(
            scopeKey: normalizedKey,
            isDomainScope: isDomain,
            timeZoneId: normalizedTz,
            updatedAt: now
        )
        lock.lock()
        overridesByKey[normalizedKey] = record
        persistLocked()
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    public func removeOverride(scopeKey: String) {
        let trimmed = scopeKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let withoutAt = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed

        lock.lock()
        let removedDirect = overridesByKey.removeValue(forKey: trimmed) != nil
        let removedDomain = withoutAt != trimmed && overridesByKey.removeValue(forKey: withoutAt) != nil
        if removedDirect || removedDomain {
            persistLocked()
        }
        lock.unlock()

        if removedDirect || removedDomain {
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
    }

    public func removeOverride(emailOrDomain: String, isDomain: Bool) {
        let key = RecipientTimezoneOverride.normalizeScopeKey(emailOrDomain, isDomainScope: isDomain)
        removeOverride(scopeKey: key)
    }

    public func clearAll() {
        lock.lock()
        let hadEntries = !overridesByKey.isEmpty
        overridesByKey.removeAll()
        if hadEntries {
            persistLocked()
        }
        lock.unlock()
        if hadEntries {
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
    }

    /// Seeds the demo `@bayarea-labs.com` -> `America/Los_Angeles` mapping into memory when in demo mode.
    public func applyDemoSeedOverrides(now: Date = Date()) {
        let demoOverrides = RecipientTimezoneEngine.demoSeedOverrides(now: now)
        lock.lock()
        for (key, value) in demoOverrides {
            overridesByKey[key] = value
        }
        persistLocked()
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    // MARK: - Private Persistence (Caller holds `lock`)

    private func loadLocked() {
        guard let data = userDefaults.data(forKey: Self.storageKey) else { return }
        guard let decoded = try? JSONDecoder().decode([RecipientTimezoneOverride].self, from: data) else {
            return
        }
        var map: [String: RecipientTimezoneOverride] = [:]
        for item in decoded where TimeZone(identifier: item.timeZoneId) != nil {
            map[item.scopeKey] = item
        }
        overridesByKey = map
    }

    private func persistLocked() {
        guard !isDemoMode else { return }
        let sorted = overridesByKey.values.sorted { $0.scopeKey < $1.scopeKey }
        if sorted.isEmpty {
            userDefaults.removeObject(forKey: Self.storageKey)
            return
        }
        if let data = try? JSONEncoder().encode(sorted) {
            userDefaults.set(data, forKey: Self.storageKey)
        }
    }
}
