import Foundation
import PlumeModels

public struct LocalDraftSnapshot: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String { sessionKey }
    public var sessionKey: String
    public var accountId: String
    public var to: String
    public var cc: String
    public var bcc: String
    public var subject: String
    public var body: String
    public var updatedAtTs: Int64
    public var remoteDraftId: String?
    public var remoteDraftUpdatedAtTs: Int64?

    public init(
        sessionKey: String,
        accountId: String,
        to: String,
        cc: String,
        bcc: String,
        subject: String,
        body: String,
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        remoteDraftId: String? = nil,
        remoteDraftUpdatedAtTs: Int64? = nil
    ) {
        self.sessionKey = sessionKey
        self.accountId = accountId
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.body = body
        self.updatedAtTs = updatedAtTs
        self.remoteDraftId = remoteDraftId
        self.remoteDraftUpdatedAtTs = remoteDraftUpdatedAtTs
    }

    public var characterCount: Int {
        body.count
    }

    public func previewText(maxLength: Int = 120) -> String {
        let singleLineBody = body
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate: String
        if !trimmedSubject.isEmpty && !singleLineBody.isEmpty {
            candidate = "\(trimmedSubject) — \(singleLineBody)"
        } else if !singleLineBody.isEmpty {
            candidate = singleLineBody
        } else if !trimmedSubject.isEmpty {
            candidate = trimmedSubject
        } else {
            candidate = [to, cc, bcc]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""
        }

        guard maxLength > 0 else {
            return ""
        }
        guard candidate.count > maxLength else {
            return candidate
        }
        if maxLength == 1 {
            return String(candidate.prefix(1))
        }
        return String(candidate.prefix(maxLength - 1)) + "…"
    }

    public func hasMeaningfulContent(ignoringSignature signature: String? = nil) -> Bool {
        let hasHeaderContent = [to, cc, bcc, subject].contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if hasHeaderContent {
            return true
        }

        var remainingBody = body
        if let normalizedSignature = ComposeSignatureHelper.normalize(signature) {
            let split = ComposeSignatureHelper.splitBodyAndSignature(
                body,
                signature: normalizedSignature
            )
            if !split.trailingSignatureBlock.isEmpty {
                remainingBody = split.editableBody
            } else {
                let normalizedBody = remainingBody
                    .replacingOccurrences(of: "\r\n", with: "\n")
                    .replacingOccurrences(of: "\r", with: "\n")
                if let range = normalizedBody.range(of: normalizedSignature) {
                    var stripped = normalizedBody
                    stripped.removeSubrange(range)
                    remainingBody = stripped
                } else if let rawSig = signature?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !rawSig.isEmpty,
                          let range = remainingBody.range(of: rawSig) {
                    remainingBody.removeSubrange(range)
                }
            }
        }
        return !remainingBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum DraftRecoveryStatus: Equatable, Sendable {
    case none
    case recoverable(LocalDraftSnapshot)
    case remoteNewerConflict(snapshot: LocalDraftSnapshot, remoteUpdatedAtTs: Int64)

    public var snapshot: LocalDraftSnapshot? {
        switch self {
        case .none:
            return nil
        case .recoverable(let snapshot):
            return snapshot
        case .remoteNewerConflict(let snapshot, _):
            return snapshot
        }
    }
}

public final class LocalDraftRecoveryStore: @unchecked Sendable {
    private struct PersistedPayload: Codable {
        var version: Int = 1
        var snapshots: [LocalDraftSnapshot]
    }

    private let lock = NSLock()
    private let storageURL: URL
    private var snapshotsByKey: [String: LocalDraftSnapshot] = [:]

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent("compose-draft-recovery.json")
        }
        if isDemoMode || commandLineArguments.contains("--demo") {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-demo-\(pid)", isDirectory: true)
                .appendingPathComponent("compose-draft-recovery.json")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("compose-draft-recovery.json")
    }

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        loadFromDisk()
    }

    @discardableResult
    public func saveSnapshot(
        _ snapshot: LocalDraftSnapshot,
        ignoringSignature signature: String? = nil
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard snapshot.hasMeaningfulContent(ignoringSignature: signature) else {
            if snapshotsByKey.removeValue(forKey: snapshot.sessionKey) != nil {
                persistLocked()
            }
            return false
        }

        snapshotsByKey[snapshot.sessionKey] = snapshot
        persistLocked()
        return true
    }

    public func loadSnapshot(sessionKey: String) -> LocalDraftSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return snapshotsByKey[sessionKey]
    }

    public func latestRecoverableSnapshot(excludingSessionKey: String? = nil) -> LocalDraftSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return snapshotsByKey.values
            .filter { $0.sessionKey != excludingSessionKey && $0.hasMeaningfulContent() }
            .sorted {
                if $0.updatedAtTs != $1.updatedAtTs {
                    return $0.updatedAtTs > $1.updatedAtTs
                }
                return $0.sessionKey < $1.sessionKey
            }
            .first
    }

    public func allSnapshots() -> [LocalDraftSnapshot] {
        lock.lock()
        defer { lock.unlock() }
        return snapshotsByKey.values.sorted { $0.updatedAtTs > $1.updatedAtTs }
    }

    public func clearSnapshot(sessionKey: String) {
        lock.lock()
        defer { lock.unlock() }
        if snapshotsByKey.removeValue(forKey: sessionKey) != nil {
            persistLocked()
        }
    }

    public func clearSnapshot(remoteDraftId: String) {
        lock.lock()
        defer { lock.unlock() }
        let keysToRemove = snapshotsByKey.values
            .filter { $0.remoteDraftId == remoteDraftId }
            .map(\.sessionKey)
        guard !keysToRemove.isEmpty else { return }
        for key in keysToRemove {
            snapshotsByKey.removeValue(forKey: key)
        }
        persistLocked()
    }

    public func clearAllSnapshots() {
        lock.lock()
        defer { lock.unlock() }
        guard !snapshotsByKey.isEmpty else { return }
        snapshotsByKey.removeAll()
        persistLocked()
    }

    public func evaluateRecovery(
        for sessionKey: String?,
        remoteDraftId: String? = nil,
        remoteUpdatedAtTs: Int64? = nil
    ) -> DraftRecoveryStatus {
        lock.lock()
        defer { lock.unlock() }

        let matchedSnapshot: LocalDraftSnapshot? = {
            if let key = sessionKey, let direct = snapshotsByKey[key], direct.hasMeaningfulContent() {
                return direct
            }
            if let remoteId = remoteDraftId, !remoteId.isEmpty {
                return snapshotsByKey.values
                    .filter { $0.remoteDraftId == remoteId && $0.hasMeaningfulContent() }
                    .sorted { $0.updatedAtTs > $1.updatedAtTs }
                    .first
            }
            return snapshotsByKey.values
                .filter { $0.sessionKey != sessionKey && $0.hasMeaningfulContent() }
                .sorted {
                    if $0.updatedAtTs != $1.updatedAtTs {
                        return $0.updatedAtTs > $1.updatedAtTs
                    }
                    return $0.sessionKey < $1.sessionKey
                }
                .first
        }()

        guard let snapshot = matchedSnapshot else {
            return .none
        }

        if let effectiveRemoteTs = remoteUpdatedAtTs ?? snapshot.remoteDraftUpdatedAtTs,
           effectiveRemoteTs > snapshot.updatedAtTs {
            return .remoteNewerConflict(snapshot: snapshot, remoteUpdatedAtTs: effectiveRemoteTs)
        }

        return .recoverable(snapshot)
    }

    // MARK: - Persistence

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var map: [String: LocalDraftSnapshot] = [:]
        for item in payload.snapshots where item.hasMeaningfulContent() {
            map[item.sessionKey] = item
        }
        snapshotsByKey = map
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(
            snapshots: snapshotsByKey.values.sorted { $0.updatedAtTs > $1.updatedAtTs }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
