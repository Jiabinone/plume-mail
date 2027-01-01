import Foundation
import PlumeModels

/// Thread-safe local persistence store for SaaS Renewal Radar user overrides,
/// respecting `PLUME_HOME` and `--demo` directory isolation.
public final class RenewalRadarStore: @unchecked Sendable {
    private struct PersistedPayload: Codable {
        var version: Int = 1
        var overrides: [String: RenewalRadarOverride]
    }

    private let lock = NSLock()
    public let storageURL: URL
    private var overrides: [String: RenewalRadarOverride] = [:]

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines), !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent("renewal-radar-overrides.json")
        }
        if isDemoMode || commandLineArguments.contains("--demo") {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-demo-\(pid)", isDirectory: true)
                .appendingPathComponent("renewal-radar-overrides.json")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("renewal-radar-overrides.json")
    }

    public init(storageURL: URL? = nil, isDemoMode: Bool = false) {
        self.storageURL = storageURL ?? Self.defaultStorageURL(isDemoMode: isDemoMode)
        loadFromDisk()
    }

    public func loadOverrides() -> [String: RenewalRadarOverride] {
        lock.lock()
        defer { lock.unlock() }
        return overrides
    }

    public func override(for id: String) -> RenewalRadarOverride? {
        lock.lock()
        defer { lock.unlock() }
        return overrides[id]
    }

    @discardableResult
    public func setReviewed(_ id: String, value: Bool, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> [String: RenewalRadarOverride] {
        mutateOverride(for: id, nowTs: nowTs) { ov in
            ov.isReviewed = value
        }
    }

    @discardableResult
    public func setCancelled(_ id: String, value: Bool, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> [String: RenewalRadarOverride] {
        mutateOverride(for: id, nowTs: nowTs) { ov in
            ov.isCancelled = value
        }
    }

    @discardableResult
    public func setDismissed(_ id: String, value: Bool, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> [String: RenewalRadarOverride] {
        mutateOverride(for: id, nowTs: nowTs) { ov in
            ov.isDismissed = value
        }
    }

    @discardableResult
    public func saveOverride(_ id: String, override: RenewalRadarOverride) -> [String: RenewalRadarOverride] {
        lock.lock()
        defer { lock.unlock() }
        if !override.isReviewed && !override.isCancelled && !override.isDismissed {
            overrides.removeValue(forKey: id)
        } else {
            overrides[id] = override
        }
        persistLocked()
        return overrides
    }

    @discardableResult
    public func resetAll() -> [String: RenewalRadarOverride] {
        lock.lock()
        defer { lock.unlock() }
        overrides = [:]
        if FileManager.default.fileExists(atPath: storageURL.path) {
            try? FileManager.default.removeItem(at: storageURL)
        }
        return overrides
    }

    private func mutateOverride(
        for id: String,
        nowTs: Int64,
        mutation: (inout RenewalRadarOverride) -> Void
    ) -> [String: RenewalRadarOverride] {
        lock.lock()
        defer { lock.unlock() }
        var current = overrides[id] ?? RenewalRadarOverride()
        mutation(&current)
        current.updatedAtTs = nowTs
        if !current.isReviewed && !current.isCancelled && !current.isDismissed {
            overrides.removeValue(forKey: id)
        } else {
            overrides[id] = current
        }
        persistLocked()
        return overrides
    }

    private func loadFromDisk() {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        overrides = payload.overrides
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(version: 1, overrides: overrides)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: [.atomic])
    }
}
