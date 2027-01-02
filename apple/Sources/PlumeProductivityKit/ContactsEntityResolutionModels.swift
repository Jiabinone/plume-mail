import Foundation
import PlumeModels

public enum ContactMatchSignalKind: String, Codable, Sendable, CaseIterable, Hashable {
    case transliterationMatch = "transliteration_match"
    case plusAliasVariant = "plus_alias_variant"
    case diacriticOrOrderFlip = "diacritic_or_order_flip"
    case domainSiblingOverlap = "domain_sibling_overlap"
    case homonymRisk = "homonym_risk"
}

public enum ContactEntityVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case confirmedSamePerson = "confirmed_same_person"
    case likelyAliasOrMove = "likely_alias_or_move"
    case distinctHomonym = "distinct_homonym"

    public var id: String { rawValue }
}

public enum ContactEntityVerdictFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case safeToMerge
    case needsCheck
    case homonymWarning

    public var id: String { rawValue }

    public func matches(_ verdict: ContactEntityVerdict) -> Bool {
        switch self {
        case .all:
            true
        case .safeToMerge:
            verdict == .confirmedSamePerson
        case .needsCheck:
            verdict == .likelyAliasOrMove
        case .homonymWarning:
            verdict == .distinctHomonym
        }
    }
}

public struct ContactCandidateRecord: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String { email }
    public let email: String
    public let displayName: String
    public let interactionCount: Int
    public let lastUsedTs: Int64
    public let isVip: Bool
    public let isPinned: Bool
    public let source: DirectoryContactSource
    public let departmentHint: String?

    public init(
        email: String,
        displayName: String = "",
        interactionCount: Int = 0,
        lastUsedTs: Int64 = 0,
        isVip: Bool = false,
        isPinned: Bool = false,
        source: DirectoryContactSource = .mailbox,
        departmentHint: String? = nil
    ) {
        let normalized = ContactsDirectoryBuilder.normalizeEmail(email)
        self.email = normalized
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normalized)
        self.interactionCount = max(0, interactionCount)
        self.lastUsedTs = lastUsedTs
        self.isVip = isVip
        self.isPinned = isPinned
        self.source = source
        let trimmedHint = departmentHint?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.departmentHint = (trimmedHint?.isEmpty == false) ? trimmedHint : nil
    }

    public init(from record: DirectoryContactRecord, departmentHint: String? = nil) {
        self.init(
            email: record.email,
            displayName: record.displayName,
            interactionCount: record.interactionCount,
            lastUsedTs: record.lastUsedTs,
            isVip: record.isVip,
            isPinned: record.isPinned,
            source: record.source,
            departmentHint: departmentHint
        )
    }

    public var domain: String {
        guard let atIdx = email.lastIndex(of: "@") else { return "" }
        return String(email[email.index(after: atIdx)...])
    }

    public var effectiveTitle: String {
        displayName.isEmpty ? email : displayName
    }

    public var formattedRecipient: String {
        let clean = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return email }
        return "\(clean) <\(email)>"
    }
}

public struct ContactDuplicateCluster: Identifiable, Codable, Equatable, Sendable, Hashable {
    public let id: String
    public let members: [ContactCandidateRecord]
    public let signals: [ContactMatchSignalKind]
    public let initialConfidence: Int
    public let isDemoSample: Bool
    public let sharedScriptHint: String

    public init(
        id: String? = nil,
        members: [ContactCandidateRecord],
        signals: [ContactMatchSignalKind],
        initialConfidence: Int,
        isDemoSample: Bool = false,
        sharedScriptHint: String = ""
    ) {
        let sortedEmails = members.map(\.email).sorted()
        self.id = id ?? sortedEmails.joined(separator: "|")
        self.members = members
        self.signals = signals
        self.initialConfidence = min(100, max(0, initialConfidence))
        self.isDemoSample = isDemoSample
        self.sharedScriptHint = sharedScriptHint
    }

    public var pairKeys: [String] {
        ContactsEntityExclusionStore.pairKeys(for: members.map(\.email))
    }

    public var hasHomonymRisk: Bool {
        signals.contains(.homonymRisk)
    }

    public var defaultPrimaryEmail: String {
        let ranked = members.sorted { lhs, rhs in
            if lhs.isVip != rhs.isVip { return lhs.isVip && !rhs.isVip }
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
            let lhsPlus = lhs.email.contains("+")
            let rhsPlus = rhs.email.contains("+")
            if lhsPlus != rhsPlus { return !lhsPlus && rhsPlus }
            if lhs.interactionCount != rhs.interactionCount {
                return lhs.interactionCount > rhs.interactionCount
            }
            if lhs.lastUsedTs != rhs.lastUsedTs {
                return lhs.lastUsedTs > rhs.lastUsedTs
            }
            return lhs.email < rhs.email
        }
        return ranked.first?.email ?? members.first?.email ?? ""
    }
}

public struct ContactClusterAiAssessment: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String { clusterId }
    public let clusterId: String
    public let verdict: ContactEntityVerdict
    public let confidencePercent: Int
    public let rationale: String
    public let canonicalDisplayName: String
    public let recommendedPrimaryEmail: String
    public let preservedAliasEmails: [String]
    public let shouldInheritVip: Bool
    public let verificationNoteDraft: String?

    public init(
        clusterId: String,
        verdict: ContactEntityVerdict,
        confidencePercent: Int,
        rationale: String,
        canonicalDisplayName: String,
        recommendedPrimaryEmail: String,
        preservedAliasEmails: [String],
        shouldInheritVip: Bool,
        verificationNoteDraft: String? = nil
    ) {
        self.clusterId = clusterId
        self.verdict = verdict
        self.confidencePercent = min(100, max(0, confidencePercent))
        self.rationale = rationale
        self.canonicalDisplayName = canonicalDisplayName
        self.recommendedPrimaryEmail = ContactsDirectoryBuilder.normalizeEmail(recommendedPrimaryEmail)
        self.preservedAliasEmails = preservedAliasEmails.map(ContactsDirectoryBuilder.normalizeEmail)
        self.shouldInheritVip = shouldInheritVip
        let trimmedNote = verificationNoteDraft?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.verificationNoteDraft = (trimmedNote?.isEmpty == false) ? trimmedNote : nil
    }
}

public struct ContactsEntityResolutionReport: Codable, Equatable, Sendable {
    public let clusters: [ContactDuplicateCluster]
    public let assessmentsByClusterId: [String: ContactClusterAiAssessment]
    public let outputLanguage: TranslationTargetLanguage
    public let usedAi: Bool
    public let modelName: String?
    public let latencyMs: Int?
    public let generatedAtTs: Int64

    public init(
        clusters: [ContactDuplicateCluster],
        assessmentsByClusterId: [String: ContactClusterAiAssessment],
        outputLanguage: TranslationTargetLanguage,
        usedAi: Bool,
        modelName: String? = nil,
        latencyMs: Int? = nil,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.clusters = clusters
        self.assessmentsByClusterId = assessmentsByClusterId
        self.outputLanguage = outputLanguage
        self.usedAi = usedAi
        self.modelName = modelName
        self.latencyMs = latencyMs
        self.generatedAtTs = generatedAtTs
    }

    public var totalClusters: Int { clusters.count }

    public var safeMergeCount: Int {
        clusters.filter { assessment(for: $0.id)?.verdict == .confirmedSamePerson }.count
    }

    public var needsCheckCount: Int {
        clusters.filter { assessment(for: $0.id)?.verdict == .likelyAliasOrMove }.count
    }

    public var homonymTrapCount: Int {
        clusters.filter { assessment(for: $0.id)?.verdict == .distinctHomonym }.count
    }

    public func assessment(for clusterId: String) -> ContactClusterAiAssessment? {
        assessmentsByClusterId[clusterId]
    }
}

public struct ContactMergeUndoSnapshot: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let clusterId: String
    public let canonicalName: String
    public let primaryEmail: String
    public let previousPrimarySuggestion: ContactSuggestion?
    public let primaryExistedBefore: Bool
    public let removedSuggestions: [ContactSuggestion]
    public let mergedMemberEmails: [String]
    public let inheritedVip: Bool
    public let previousVipEmails: [String]
    public let isDemoSample: Bool
    public let mergedAtTs: Int64

    public init(
        id: UUID = UUID(),
        clusterId: String,
        canonicalName: String,
        primaryEmail: String,
        previousPrimarySuggestion: ContactSuggestion?,
        primaryExistedBefore: Bool,
        removedSuggestions: [ContactSuggestion],
        mergedMemberEmails: [String],
        inheritedVip: Bool,
        previousVipEmails: [String],
        isDemoSample: Bool,
        mergedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.clusterId = clusterId
        self.canonicalName = canonicalName
        self.primaryEmail = ContactsDirectoryBuilder.normalizeEmail(primaryEmail)
        self.previousPrimarySuggestion = previousPrimarySuggestion
        self.primaryExistedBefore = primaryExistedBefore
        self.removedSuggestions = removedSuggestions
        self.mergedMemberEmails = mergedMemberEmails.map(ContactsDirectoryBuilder.normalizeEmail)
        self.inheritedVip = inheritedVip
        self.previousVipEmails = previousVipEmails.map(ContactsDirectoryBuilder.normalizeEmail)
        self.isDemoSample = isDemoSample
        self.mergedAtTs = mergedAtTs
    }
}

/// Thread-safe JSON persistence for contact email pairs explicitly marked as distinct people.
public final class ContactsEntityExclusionStore: @unchecked Sendable {
    private struct PersistedPayload: Codable {
        var version: Int = 1
        var excludedPairs: [String]
    }

    private let lock = NSLock()
    private let storageURL: URL
    private var pairs: Set<String> = []

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        let demoActive = isDemoMode || commandLineArguments.contains("--demo")
        let fileName = demoActive ? "contact-entity-exclusions-demo.json" : "contact-entity-exclusions.json"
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

    public static func pairKey(_ emailA: String, _ emailB: String) -> String {
        let normA = ContactsDirectoryBuilder.normalizeEmail(emailA)
        let normB = ContactsDirectoryBuilder.normalizeEmail(emailB)
        return normA <= normB ? "\(normA)|\(normB)" : "\(normB)|\(normA)"
    }

    public static func pairKeys(for emails: [String]) -> [String] {
        let normalized = Array(Set(emails.map(ContactsDirectoryBuilder.normalizeEmail).filter { !$0.isEmpty })).sorted()
        guard normalized.count >= 2 else { return [] }
        var keys: [String] = []
        for i in 0..<(normalized.count - 1) {
            for j in (i + 1)..<normalized.count {
                keys.append(pairKey(normalized[i], normalized[j]))
            }
        }
        return keys
    }

    public func excludedPairs() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return pairs
    }

    public func isClusterExcluded(emails: [String]) -> Bool {
        let keys = Self.pairKeys(for: emails)
        guard !keys.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        return keys.allSatisfy { pairs.contains($0) }
    }

    public func markDistinct(emails: [String]) {
        let keys = Self.pairKeys(for: emails)
        guard !keys.isEmpty else { return }
        lock.lock()
        var changed = false
        for key in keys {
            if pairs.insert(key).inserted {
                changed = true
            }
        }
        if changed {
            persistLocked()
        }
        lock.unlock()
    }

    public func removeExclusion(emails: [String]) {
        let keys = Self.pairKeys(for: emails)
        guard !keys.isEmpty else { return }
        lock.lock()
        var changed = false
        for key in keys where pairs.remove(key) != nil {
            changed = true
        }
        if changed {
            persistLocked()
        }
        lock.unlock()
    }

    public func clearAll() {
        lock.lock()
        pairs.removeAll()
        persistLocked()
        lock.unlock()
    }

    private func loadFromDiskLocked() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        pairs = Set(payload.excludedPairs)
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(excludedPairs: pairs.sorted())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
