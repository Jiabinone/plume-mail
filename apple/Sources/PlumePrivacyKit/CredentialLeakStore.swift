import Foundation
import PlumeModels

/// Thread-safe local persistence store for credential leak rotation/dismissal ledger
/// (`[fingerprint: CredentialLeakStatus]`) and last-scan timestamp.
///
/// Zero-plaintext guarantee: only opaque SHA-256 fingerprint prefixes and status enums
/// are persisted. Supports injectable `UserDefaults` and strictly isolates `--demo` mode
/// in memory so real user preferences are never read or mutated.
public final class CredentialLeakStore: @unchecked Sendable {
    public static let statusesUserDefaultsKey = "plume.credential_leak.statuses.v1"
    public static let lastScanUserDefaultsKey = "plume.credential_leak.last_scan_ts.v1"
    public static let didChangeNotification = Notification.Name("PlumeCredentialLeakStoreDidChange")

    private static let sharedLive = CredentialLeakStore(isDemoMode: false)
    private static let sharedDemo = CredentialLeakStore(isDemoMode: true)

    public static func shared(isDemoMode: Bool) -> CredentialLeakStore {
        isDemoMode ? sharedDemo : sharedLive
    }

    private let lock = NSLock()
    private let userDefaults: UserDefaults
    private let statusesKey: String
    private let lastScanKey: String
    public let isDemoMode: Bool

    private var statusesMap: [String: CredentialLeakStatus] = [:]
    private var storedLastScanAtTs: Int64?

    public init(
        userDefaults: UserDefaults = .standard,
        statusesKey: String = CredentialLeakStore.statusesUserDefaultsKey,
        lastScanKey: String = CredentialLeakStore.lastScanUserDefaultsKey,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments
    ) {
        self.userDefaults = userDefaults
        self.statusesKey = statusesKey
        self.lastScanKey = lastScanKey
        self.isDemoMode = isDemoMode || commandLineArguments.contains("--demo")
        if !self.isDemoMode {
            loadLocked()
        }
    }

    public func allStatuses() -> [String: CredentialLeakStatus] {
        lock.lock()
        let copy = statusesMap
        lock.unlock()
        return copy
    }

    public func status(for fingerprint: String) -> CredentialLeakStatus {
        let norm = Self.normalizeFingerprint(fingerprint)
        guard !norm.isEmpty else { return .active }
        lock.lock()
        let result = statusesMap[norm] ?? .active
        lock.unlock()
        return result
    }

    public func setStatus(_ status: CredentialLeakStatus, for fingerprint: String) {
        let norm = Self.normalizeFingerprint(fingerprint)
        guard !norm.isEmpty else { return }
        lock.lock()
        if status == .active {
            statusesMap.removeValue(forKey: norm)
        } else {
            statusesMap[norm] = status
        }
        persistStatusesLocked()
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    public func lastScanAtTs() -> Int64? {
        lock.lock()
        let ts = storedLastScanAtTs
        lock.unlock()
        return ts
    }

    public func recordScan(at timestamp: Int64 = Int64(Date().timeIntervalSince1970)) {
        lock.lock()
        storedLastScanAtTs = timestamp
        if !isDemoMode {
            userDefaults.set(timestamp, forKey: lastScanKey)
        }
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    public func clearAll() {
        lock.lock()
        statusesMap.removeAll()
        storedLastScanAtTs = nil
        if !isDemoMode {
            userDefaults.removeObject(forKey: statusesKey)
            userDefaults.removeObject(forKey: lastScanKey)
        }
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    // MARK: - Helpers

    private static func normalizeFingerprint(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func loadLocked() {
        if let rawDict = userDefaults.dictionary(forKey: statusesKey) as? [String: String] {
            var loaded: [String: CredentialLeakStatus] = [:]
            for (fp, rawStatus) in rawDict {
                let norm = Self.normalizeFingerprint(fp)
                if !norm.isEmpty,
                   let status = CredentialLeakStatus(rawValue: rawStatus),
                   status != .active {
                    loaded[norm] = status
                }
            }
            statusesMap = loaded
        } else if let data = userDefaults.data(forKey: statusesKey),
                  let decoded = try? JSONDecoder().decode([String: CredentialLeakStatus].self, from: data) {
            statusesMap = decoded.filter { $0.value != .active }
        }

        if let num = userDefaults.object(forKey: lastScanKey) as? NSNumber {
            storedLastScanAtTs = num.int64Value
        } else {
            storedLastScanAtTs = nil
        }
    }

    private func persistStatusesLocked() {
        guard !isDemoMode else { return }
        if statusesMap.isEmpty {
            userDefaults.removeObject(forKey: statusesKey)
            return
        }
        let raw = statusesMap.mapValues(\.rawValue)
        userDefaults.set(raw, forKey: statusesKey)
    }
}
