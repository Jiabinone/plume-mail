import Foundation
import PlumeModels

/// Thread-safe local persistence store for bounce hygiene suppressions, resolved message IDs,
/// and optional user notes. Supports injectable `UserDefaults` and strictly isolates `--demo` mode
/// in memory so real user preferences are never touched.
public final class BounceRecoveryStore: @unchecked Sendable {
    public static let didChangeNotification = Notification.Name("PlumeBounceRecoveryStoreDidChange")
    private static let storageKey = "plume.bounce.hygiene.state.v1"
    private static let sharedLive = BounceRecoveryStore(isDemoMode: false)
    private static let sharedDemo = BounceRecoveryStore(isDemoMode: true)

    public static func shared(isDemoMode: Bool) -> BounceRecoveryStore {
        isDemoMode ? sharedDemo : sharedLive
    }

    private struct PersistedPayload: Codable {
        var version: Int = 1
        var suppressedRecipients: [String]
        var resolvedMessageIds: [String]
        var notes: [String: String]
    }

    private let lock = NSLock()
    private let userDefaults: UserDefaults
    public let isDemoMode: Bool

    private var suppressedRecipients: Set<String> = []
    private var resolvedMessageIds: Set<String> = []
    private var notes: [String: String] = [:]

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

    public static func normalizeRecipient(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public func snapshot() -> BounceHygieneSnapshot {
        lock.lock()
        let snap = BounceHygieneSnapshot(
            suppressedRecipients: suppressedRecipients,
            resolvedMessageIds: resolvedMessageIds,
            notes: notes
        )
        lock.unlock()
        return snap
    }

    public func isSuppressed(_ email: String) -> Bool {
        let norm = Self.normalizeRecipient(email)
        guard !norm.isEmpty else { return false }
        lock.lock()
        let result = suppressedRecipients.contains(norm)
        lock.unlock()
        return result
    }

    @discardableResult
    public func setSuppressed(_ email: String, suppressed: Bool) -> BounceHygieneSnapshot {
        let norm = Self.normalizeRecipient(email)
        guard !norm.isEmpty else { return snapshot() }
        lock.lock()
        if suppressed {
            suppressedRecipients.insert(norm)
        } else {
            suppressedRecipients.remove(norm)
        }
        persistLocked()
        let snap = BounceHygieneSnapshot(
            suppressedRecipients: suppressedRecipients,
            resolvedMessageIds: resolvedMessageIds,
            notes: notes
        )
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return snap
    }

    @discardableResult
    public func toggleSuppressed(_ email: String) -> BounceHygieneSnapshot {
        let norm = Self.normalizeRecipient(email)
        guard !norm.isEmpty else { return snapshot() }
        lock.lock()
        if suppressedRecipients.contains(norm) {
            suppressedRecipients.remove(norm)
        } else {
            suppressedRecipients.insert(norm)
        }
        persistLocked()
        let snap = BounceHygieneSnapshot(
            suppressedRecipients: suppressedRecipients,
            resolvedMessageIds: resolvedMessageIds,
            notes: notes
        )
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return snap
    }

    public func isResolved(messageId: String) -> Bool {
        let trimmed = messageId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        lock.lock()
        let result = resolvedMessageIds.contains(trimmed)
        lock.unlock()
        return result
    }

    @discardableResult
    public func setResolved(messageId: String, resolved: Bool) -> BounceHygieneSnapshot {
        let trimmed = messageId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return snapshot() }
        lock.lock()
        if resolved {
            resolvedMessageIds.insert(trimmed)
        } else {
            resolvedMessageIds.remove(trimmed)
        }
        persistLocked()
        let snap = BounceHygieneSnapshot(
            suppressedRecipients: suppressedRecipients,
            resolvedMessageIds: resolvedMessageIds,
            notes: notes
        )
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return snap
    }

    public func note(for key: String) -> String {
        let norm = Self.normalizeRecipient(key)
        guard !norm.isEmpty else { return "" }
        lock.lock()
        let value = notes[norm] ?? ""
        lock.unlock()
        return value
    }

    @discardableResult
    public func setNote(_ text: String, for key: String) -> BounceHygieneSnapshot {
        let norm = Self.normalizeRecipient(key)
        guard !norm.isEmpty else { return snapshot() }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        if trimmed.isEmpty {
            notes.removeValue(forKey: norm)
        } else {
            notes[norm] = trimmed
        }
        persistLocked()
        let snap = BounceHygieneSnapshot(
            suppressedRecipients: suppressedRecipients,
            resolvedMessageIds: resolvedMessageIds,
            notes: notes
        )
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return snap
    }

    @discardableResult
    public func resetAll() -> BounceHygieneSnapshot {
        lock.lock()
        suppressedRecipients.removeAll()
        resolvedMessageIds.removeAll()
        notes.removeAll()
        if !isDemoMode {
            userDefaults.removeObject(forKey: Self.storageKey)
        }
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return .empty
    }

    // MARK: - Private Persistence (Caller holds `lock`)

    private func loadLocked() {
        guard let data = userDefaults.data(forKey: Self.storageKey),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        suppressedRecipients = Set(payload.suppressedRecipients.map(Self.normalizeRecipient).filter { !$0.isEmpty })
        resolvedMessageIds = Set(payload.resolvedMessageIds.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
        var cleanedNotes: [String: String] = [:]
        for (rawKey, rawValue) in payload.notes {
            let norm = Self.normalizeRecipient(rawKey)
            let trimmedVal = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !norm.isEmpty, !trimmedVal.isEmpty {
                cleanedNotes[norm] = trimmedVal
            }
        }
        notes = cleanedNotes
    }

    private func persistLocked() {
        guard !isDemoMode else { return }
        if suppressedRecipients.isEmpty && resolvedMessageIds.isEmpty && notes.isEmpty {
            userDefaults.removeObject(forKey: Self.storageKey)
            return
        }
        let payload = PersistedPayload(
            version: 1,
            suppressedRecipients: suppressedRecipients.sorted(),
            resolvedMessageIds: resolvedMessageIds.sorted(),
            notes: notes
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(payload) {
            userDefaults.set(data, forKey: Self.storageKey)
        }
    }
}
