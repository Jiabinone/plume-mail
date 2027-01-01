import Foundation
import PlumeModels

/// Thread-safe local persistence store for service migration status overrides
/// (`[normalizedServiceDomain: ServiceMigrationStatus]`) and last-scan timestamp.
///
/// Supports injectable `UserDefaults` and enforces pure in-memory isolation when `--demo`
/// is active so real user preferences are never read or mutated.
public final class ServiceFootprintStore: @unchecked Sendable {
    public static let statusesUserDefaultsKey = "plume.service_footprint.statuses.v1"
    public static let lastScanUserDefaultsKey = "plume.service_footprint.last_scan_ts.v1"
    public static let didChangeNotification = Notification.Name("PlumeServiceFootprintStoreDidChange")

    private static let sharedLive = ServiceFootprintStore(isDemoMode: false)
    private static let sharedDemo = ServiceFootprintStore(isDemoMode: true)

    public static func shared(isDemoMode: Bool) -> ServiceFootprintStore {
        isDemoMode ? sharedDemo : sharedLive
    }

    private let lock = NSLock()
    private let userDefaults: UserDefaults
    private let statusesKey: String
    private let lastScanKey: String
    public let isDemoMode: Bool

    private var statusesMap: [String: ServiceMigrationStatus] = [:]
    private var storedLastScanAtTs: Int64?

    public init(
        userDefaults: UserDefaults = .standard,
        statusesKey: String = ServiceFootprintStore.statusesUserDefaultsKey,
        lastScanKey: String = ServiceFootprintStore.lastScanUserDefaultsKey,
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

    public func allStatuses() -> [String: ServiceMigrationStatus] {
        lock.lock()
        let copy = statusesMap
        lock.unlock()
        return copy
    }

    public func status(for domain: String) -> ServiceMigrationStatus {
        let norm = Self.normalizeDomain(domain)
        guard !norm.isEmpty else { return .unreviewed }
        lock.lock()
        let result = statusesMap[norm] ?? .unreviewed
        lock.unlock()
        return result
    }

    public func setStatus(_ status: ServiceMigrationStatus, for domain: String) {
        let norm = Self.normalizeDomain(domain)
        guard !norm.isEmpty else { return }
        lock.lock()
        if status == .unreviewed {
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

    private static func normalizeDomain(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func loadLocked() {
        if let rawDict = userDefaults.dictionary(forKey: statusesKey) as? [String: String] {
            var loaded: [String: ServiceMigrationStatus] = [:]
            for (domain, rawStatus) in rawDict {
                let norm = Self.normalizeDomain(domain)
                if !norm.isEmpty,
                   let status = ServiceMigrationStatus(rawValue: rawStatus),
                   status != .unreviewed {
                    loaded[norm] = status
                }
            }
            statusesMap = loaded
        }
        if let rawTs = userDefaults.object(forKey: lastScanKey) as? NSNumber {
            storedLastScanAtTs = rawTs.int64Value
        }
    }

    private func persistStatusesLocked() {
        guard !isDemoMode else { return }
        if statusesMap.isEmpty {
            userDefaults.removeObject(forKey: statusesKey)
            return
        }
        let encoded = statusesMap.mapValues(\.rawValue)
        userDefaults.set(encoded, forKey: statusesKey)
    }
}
