import Foundation
import PlumeModels

// MARK: - Daemon Translation Glossary DTOs

public struct DaemonTranslationGlossaryRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var sourceTerm: String
    public var targetTerm: String
    public var preserveOriginal: Bool
    public var note: String
    public var domain: String
    public var isEnabled: Bool
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case sourceTerm = "source_term"
        case targetTerm = "target_term"
        case preserveOriginal = "preserve_original"
        case note
        case domain
        case isEnabled = "is_enabled"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String,
        sourceTerm: String,
        targetTerm: String = "",
        preserveOriginal: Bool = false,
        note: String = "",
        domain: String = "general",
        isEnabled: Bool = true,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.domain = domain
        self.isEnabled = isEnabled
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }
}

public struct DaemonTranslationGlossaryUpsertItem: Codable, Sendable, Equatable {
    public var id: String?
    public var sourceTerm: String
    public var targetTerm: String
    public var preserveOriginal: Bool
    public var note: String
    public var domain: String
    public var isEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case sourceTerm = "source_term"
        case targetTerm = "target_term"
        case preserveOriginal = "preserve_original"
        case note
        case domain
        case isEnabled = "is_enabled"
    }

    public init(
        id: String? = nil,
        sourceTerm: String,
        targetTerm: String = "",
        preserveOriginal: Bool = false,
        note: String = "",
        domain: String = "general",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.domain = domain
        self.isEnabled = isEnabled
    }

    public init(entry: TranslationGlossaryEntry, domain: String = "general") {
        let trimmedTarget = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectivePreserve = entry.preserveOriginal || trimmedTarget.isEmpty
        self.id = entry.id.uuidString
        self.sourceTerm = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetTerm = effectivePreserve ? "" : trimmedTarget
        self.preserveOriginal = effectivePreserve
        self.note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.domain = domain
        self.isEnabled = entry.isEnabled
    }
}

public struct DaemonTranslationGlossaryListResult: Codable, Sendable, Equatable {
    public var entries: [DaemonTranslationGlossaryRecord]
    public var enabledCount: Int
    public var isDemoSeeded: Bool

    enum CodingKeys: String, CodingKey {
        case entries
        case enabledCount = "enabled_count"
        case isDemoSeeded = "is_demo_seeded"
    }

    public init(
        entries: [DaemonTranslationGlossaryRecord] = [],
        enabledCount: Int = 0,
        isDemoSeeded: Bool = false
    ) {
        self.entries = entries
        self.enabledCount = enabledCount
        self.isDemoSeeded = isDemoSeeded
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.entries = try c.decodeIfPresent([DaemonTranslationGlossaryRecord].self, forKey: .entries) ?? []
        self.enabledCount = try c.decodeIfPresent(Int.self, forKey: .enabledCount) ?? 0
        self.isDemoSeeded = try c.decodeIfPresent(Bool.self, forKey: .isDemoSeeded) ?? false
    }
}

public struct DaemonTranslationGlossaryUpsertResult: Codable, Sendable, Equatable {
    public var upsertedCount: Int
    public var totalCount: Int
    public var entries: [DaemonTranslationGlossaryRecord]

    enum CodingKeys: String, CodingKey {
        case upsertedCount = "upserted_count"
        case totalCount = "total_count"
        case entries
    }

    public init(
        upsertedCount: Int = 0,
        totalCount: Int = 0,
        entries: [DaemonTranslationGlossaryRecord] = []
    ) {
        self.upsertedCount = upsertedCount
        self.totalCount = totalCount
        self.entries = entries
    }
}

public struct DaemonTranslationGlossarySyncResult: Codable, Sendable, Equatable {
    public var syncedCount: Int
    public var enabledCount: Int
    public var entries: [DaemonTranslationGlossaryRecord]

    enum CodingKeys: String, CodingKey {
        case syncedCount = "synced_count"
        case enabledCount = "enabled_count"
        case entries
    }

    public init(
        syncedCount: Int = 0,
        enabledCount: Int = 0,
        entries: [DaemonTranslationGlossaryRecord] = []
    ) {
        self.syncedCount = syncedCount
        self.enabledCount = enabledCount
        self.entries = entries
    }
}

public struct DaemonTranslationGlossaryDeleteResult: Codable, Sendable, Equatable {
    public var deletedCount: Int

    enum CodingKeys: String, CodingKey {
        case deletedCount = "deleted_count"
    }

    public init(deletedCount: Int = 0) {
        self.deletedCount = deletedCount
    }
}

public struct DaemonTranslationGlossaryMatchPreviewResult: Codable, Sendable, Equatable {
    public var matchedEntries: [DaemonTranslationGlossaryRecord]
    public var totalEnabledInStore: Int
    public var effectiveInjectionCount: Int
    public var isDemoSeeded: Bool

    enum CodingKeys: String, CodingKey {
        case matchedEntries = "matched_entries"
        case totalEnabledInStore = "total_enabled_in_store"
        case effectiveInjectionCount = "effective_injection_count"
        case isDemoSeeded = "is_demo_seeded"
    }

    public init(
        matchedEntries: [DaemonTranslationGlossaryRecord] = [],
        totalEnabledInStore: Int = 0,
        effectiveInjectionCount: Int = 0,
        isDemoSeeded: Bool = false
    ) {
        self.matchedEntries = matchedEntries
        self.totalEnabledInStore = totalEnabledInStore
        self.effectiveInjectionCount = effectiveInjectionCount
        self.isDemoSeeded = isDemoSeeded
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.matchedEntries =
            try c.decodeIfPresent([DaemonTranslationGlossaryRecord].self, forKey: .matchedEntries) ?? []
        self.totalEnabledInStore =
            try c.decodeIfPresent(Int.self, forKey: .totalEnabledInStore) ?? 0
        self.effectiveInjectionCount =
            try c.decodeIfPresent(Int.self, forKey: .effectiveInjectionCount) ?? 0
        self.isDemoSeeded = try c.decodeIfPresent(Bool.self, forKey: .isDemoSeeded) ?? false
    }
}

// MARK: - RPC Parameter Payloads

private struct TranslationGlossaryListRpcParams: Encodable, Sendable {
    let query: String?
    let domain: String?
    let enabled_only: Bool
}

private struct TranslationGlossaryUpsertRpcParams: Encodable, Sendable {
    let entries: [DaemonTranslationGlossaryUpsertItem]
}

private struct TranslationGlossaryDeleteRpcParams: Encodable, Sendable {
    let ids: [String]
}

private struct TranslationGlossarySyncRpcParams: Encodable, Sendable {
    let entries: [DaemonTranslationGlossaryUpsertItem]
}

private struct TranslationGlossaryMatchPreviewRpcParams: Encodable, Sendable {
    let text: String
    let max_items: Int
}

// MARK: - PlumeAPIClient RPC Wrappers

extension PlumeAPIClient {
    /// Lists persisted SQLite translation glossary rules from `plume-daemon`.
    public func listTranslationGlossary(
        query: String? = nil,
        domain: String? = nil,
        enabledOnly: Bool = false
    ) async throws -> DaemonTranslationGlossaryListResult {
        let trimmedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = (trimmedQuery?.isEmpty == false) ? trimmedQuery : nil
        let trimmedDomain = domain?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveDomain =
            (trimmedDomain?.isEmpty == false && trimmedDomain != "all") ? trimmedDomain : nil
        return try await call(
            method: "ai.glossary_list",
            params: TranslationGlossaryListRpcParams(
                query: effectiveQuery,
                domain: effectiveDomain,
                enabled_only: enabledOnly
            )
        )
    }

    /// Upserts one or more glossary entries into SQLite (case-insensitive merge on `source_norm`).
    public func upsertTranslationGlossary(
        entries: [DaemonTranslationGlossaryUpsertItem]
    ) async throws -> DaemonTranslationGlossaryUpsertResult {
        let cleaned = entries.filter {
            !$0.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return try await call(
            method: "ai.glossary_upsert",
            params: TranslationGlossaryUpsertRpcParams(entries: cleaned)
        )
    }

    /// Deletes persisted SQLite translation glossary entries by ID.
    public func deleteTranslationGlossary(
        ids: [String]
    ) async throws -> DaemonTranslationGlossaryDeleteResult {
        let cleaned = ids
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else {
            return DaemonTranslationGlossaryDeleteResult(deletedCount: 0)
        }
        return try await call(
            method: "ai.glossary_delete",
            params: TranslationGlossaryDeleteRpcParams(ids: cleaned)
        )
    }

    /// Atomically replaces the daemon's SQLite glossary table with the supplied snapshot.
    public func syncReplaceTranslationGlossary(
        entries: [DaemonTranslationGlossaryUpsertItem]
    ) async throws -> DaemonTranslationGlossarySyncResult {
        let cleaned = entries.filter {
            !$0.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return try await call(
            method: "ai.glossary_sync_replace",
            params: TranslationGlossarySyncRpcParams(entries: cleaned)
        )
    }

    /// Previews which persisted SQLite glossary rules the daemon will auto-inject for `text`.
    public func previewTranslationGlossaryMatches(
        text: String,
        maxItems: Int = 40
    ) async throws -> DaemonTranslationGlossaryMatchPreviewResult {
        try await call(
            method: "ai.glossary_match_preview",
            params: TranslationGlossaryMatchPreviewRpcParams(
                text: text,
                max_items: max(1, min(maxItems, 100))
            )
        )
    }
}
