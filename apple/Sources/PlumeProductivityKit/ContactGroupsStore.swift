import Foundation
import PlumeModels

public enum ContactGroupValidationError: Error, Equatable, LocalizedError, Sendable {
    case emptyName
    case invalidHandle
    case duplicateHandle(String)
    case invalidMemberEmail(String)
    case duplicateMemberEmail(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Group name cannot be empty."
        case .invalidHandle:
            return "Group handle must use letters, numbers, hyphens, or underscores."
        case .duplicateHandle(let handle):
            return "A group with @\(handle) already exists."
        case .invalidMemberEmail(let raw):
            return "Invalid member email: \(raw)"
        case .duplicateMemberEmail(let email):
            return "Duplicate member email: \(email)"
        }
    }
}

public final class ContactGroupsStore: @unchecked Sendable {
    public static let didChangeNotification = Notification.Name("PlumeContactGroupsStoreDidChange")

    private struct PersistedPayload: Codable {
        var version: Int = 1
        var groups: [ContactGroupRecord]
    }

    private enum MatchTier: Int, Comparable {
        case handleExact = 0
        case handlePrefix = 1
        case handleSubstring = 2
        case nameMatch = 3
        case memberMatch = 4

        static func < (lhs: MatchTier, rhs: MatchTier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private let lock = NSLock()
    private let storageURL: URL
    private var groupsById: [UUID: ContactGroupRecord] = [:]

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        let demoActive = isDemoMode || commandLineArguments.contains("--demo")
        let fileName = demoActive ? "contact-groups-demo.json" : "contact-groups.json"
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent(fileName)
        }
        if demoActive {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-demo-\(pid)", isDirectory: true)
                .appendingPathComponent(fileName)
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        loadFromDiskLocked()
    }

    public func reload() {
        lock.lock()
        loadFromDiskLocked()
        lock.unlock()
    }

    public func allGroups() -> [ContactGroupRecord] {
        lock.lock()
        let items = Array(groupsById.values)
        lock.unlock()
        return Self.sortGroups(items)
    }

    public func group(id: UUID) -> ContactGroupRecord? {
        lock.lock()
        defer { lock.unlock() }
        return groupsById[id]
    }

    public func group(handle: String) -> ContactGroupRecord? {
        let norm = ContactGroupRecord.normalizeHandle(handle)
        guard !norm.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return groupsById.values.first { $0.handle.caseInsensitiveCompare(norm) == .orderedSame }
    }

    @discardableResult
    public func save(_ group: ContactGroupRecord) throws -> ContactGroupRecord {
        let validated = try validateAndNormalize(
            id: group.id,
            name: group.name,
            rawHandle: group.handle,
            color: group.color,
            defaultRole: group.defaultRole,
            rawMembers: group.members,
            updatedAtTs: group.updatedAtTs
        )
        return try persistValidatedGroup(validated)
    }

    @discardableResult
    public func saveDraft(
        id: UUID = UUID(),
        name: String,
        handle: String,
        color: ContactGroupColor,
        defaultRole: ContactGroupDefaultRole,
        members: [String],
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) throws -> ContactGroupRecord {
        let validated = try validateAndNormalize(
            id: id,
            name: name,
            rawHandle: handle,
            color: color,
            defaultRole: defaultRole,
            rawMembers: members,
            updatedAtTs: updatedAtTs
        )
        return try persistValidatedGroup(validated)
    }

    @discardableResult
    public func delete(id: UUID) -> Bool {
        lock.lock()
        let removed = groupsById.removeValue(forKey: id) != nil
        if removed {
            persistLocked()
        }
        lock.unlock()
        if removed {
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
        return removed
    }

    @discardableResult
    public func seedDemoGroupsIfEmpty(
        isDemoMode: Bool,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Bool {
        guard isDemoMode else { return false }
        lock.lock()
        guard groupsById.isEmpty else {
            lock.unlock()
            return false
        }
        for seed in Self.demoSeedGroups(now: now) {
            groupsById[seed.id] = seed
        }
        persistLocked()
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return true
    }

    public func search(query: String, limit: Int = 6) -> [ContactGroupRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }

        let hasAtPrefix = trimmed.hasPrefix("@")
        let bareQuery = hasAtPrefix
            ? String(trimmed.drop(while: { $0 == "@" })).trimmingCharacters(in: .whitespacesAndNewlines)
            : trimmed

        lock.lock()
        let candidates = Array(groupsById.values)
        lock.unlock()

        if hasAtPrefix && bareQuery.isEmpty {
            return Array(Self.sortGroups(candidates).prefix(limit))
        }

        let foldedQuery = Self.foldSearchText(bareQuery)
        guard !foldedQuery.isEmpty else { return [] }

        var scored: [(group: ContactGroupRecord, tier: MatchTier)] = []
        for group in candidates {
            guard let tier = Self.matchTier(for: group, foldedQuery: foldedQuery) else { continue }
            scored.append((group, tier))
        }

        scored.sort { lhs, rhs in
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            if lhs.group.updatedAtTs != rhs.group.updatedAtTs {
                return lhs.group.updatedAtTs > rhs.group.updatedAtTs
            }
            return lhs.group.handle < rhs.group.handle
        }

        return Array(scored.prefix(limit).map(\.group))
    }

    public static func demoSeedGroups(now: Int64 = Int64(Date().timeIntervalSince1970)) -> [ContactGroupRecord] {
        [
            ContactGroupRecord(
                name: "Product · 产品组",
                handle: "product",
                color: .blue,
                defaultRole: .to,
                members: [
                    "Lin Zhiyao <zhiyao.lin@studio.example.com>",
                    "Maya Patel <maya.patel@horizon.ai>",
                    "David Wu <david@partner.dev>",
                ],
                updatedAtTs: now - 300
            ),
            ContactGroupRecord(
                name: "Engineering · 工程团队",
                handle: "engineering",
                color: .emerald,
                defaultRole: .to,
                members: [
                    "Liam Okafor <liam.okafor@horizon.ai>",
                    "Sophia Chen <sophia.chen@partner.dev>",
                    "Alex Chen <alex.chen@gmail.com>",
                ],
                updatedAtTs: now - 600
            ),
            ContactGroupRecord(
                name: "Investors · 投资人",
                handle: "investors",
                color: .amber,
                defaultRole: .bcc,
                members: [
                    "Claire Dubois <claire.dubois@studio.example.com>",
                    "Hana Sato <hana.sato@acme.jp>",
                ],
                updatedAtTs: now - 900
            ),
        ]
    }

    // MARK: - Validation & Persistence

    private func validateAndNormalize(
        id: UUID,
        name: String,
        rawHandle: String,
        color: ContactGroupColor,
        defaultRole: ContactGroupDefaultRole,
        rawMembers: [String],
        updatedAtTs: Int64
    ) throws -> ContactGroupRecord {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw ContactGroupValidationError.emptyName
        }

        guard ContactGroupRecord.isValidHandle(rawHandle) else {
            throw ContactGroupValidationError.invalidHandle
        }
        let normalizedHandle = ContactGroupRecord.normalizeHandle(rawHandle)

        var normalizedMembers: [String] = []
        var seenMemberEmails = Set<String>()
        for raw in rawMembers {
            let trimmedRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedRaw.isEmpty else { continue }
            guard let formatted = ContactGroupRecord.formatMemberRecipient(trimmedRaw),
                  let email = ContactGroupRecord.memberEmail(from: formatted) else {
                throw ContactGroupValidationError.invalidMemberEmail(trimmedRaw)
            }
            guard seenMemberEmails.insert(email).inserted else {
                throw ContactGroupValidationError.duplicateMemberEmail(email)
            }
            normalizedMembers.append(formatted)
        }

        return ContactGroupRecord(
            id: id,
            name: trimmedName,
            handle: normalizedHandle,
            color: color,
            defaultRole: defaultRole,
            members: normalizedMembers,
            updatedAtTs: updatedAtTs
        )
    }

    private func persistValidatedGroup(_ group: ContactGroupRecord) throws -> ContactGroupRecord {
        lock.lock()
        let duplicate = groupsById.values.first { existing in
            existing.id != group.id
                && existing.handle.caseInsensitiveCompare(group.handle) == .orderedSame
        }
        if let duplicate {
            lock.unlock()
            throw ContactGroupValidationError.duplicateHandle(duplicate.handle)
        }
        groupsById[group.id] = group
        persistLocked()
        lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        return group
    }

    private static func sortGroups(_ groups: [ContactGroupRecord]) -> [ContactGroupRecord] {
        groups.sorted { lhs, rhs in
            if lhs.updatedAtTs != rhs.updatedAtTs {
                return lhs.updatedAtTs > rhs.updatedAtTs
            }
            return lhs.handle < rhs.handle
        }
    }

    private static func foldSearchText(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func matchTier(for group: ContactGroupRecord, foldedQuery q: String) -> MatchTier? {
        let handle = foldSearchText(group.handle)
        let name = foldSearchText(group.name)

        if handle == q {
            return .handleExact
        }
        if handle.hasPrefix(q) {
            return .handlePrefix
        }
        if handle.contains(q) {
            return .handleSubstring
        }
        if name.contains(q) {
            return .nameMatch
        }
        if group.members.contains(where: { foldSearchText($0).contains(q) }) {
            return .memberMatch
        }
        return nil
    }

    private func loadFromDiskLocked() {
        groupsById = [:]
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var seenHandles = Set<String>()
        for item in payload.groups {
            let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let normHandle = ContactGroupRecord.normalizeHandle(item.handle)
            guard !trimmedName.isEmpty,
                  ContactGroupRecord.isValidNormalizedHandle(normHandle),
                  seenHandles.insert(normHandle).inserted else {
                continue
            }
            groupsById[item.id] = ContactGroupRecord(
                id: item.id,
                name: trimmedName,
                handle: normHandle,
                color: item.color,
                defaultRole: item.defaultRole,
                members: item.members,
                updatedAtTs: item.updatedAtTs
            )
        }
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(
            groups: Self.sortGroups(Array(groupsById.values))
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
