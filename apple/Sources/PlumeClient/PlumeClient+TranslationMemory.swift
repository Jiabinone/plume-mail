import Foundation
import PlumeModels

private struct TranslationMemoryListRpcParams: Encodable, Sendable {
    let query: String?
    let kind: String?
    let target_language: String?
    let limit: Int
    let offset: Int
}

private struct TranslationMemoryDeleteRpcParams: Encodable, Sendable {
    let cache_keys: [String]
}

private struct TranslationMemoryPurgeRpcParams: Encodable, Sendable {
    let kind: String?
    let target_language: String?
    let older_than_days: Int?
}

extension PlumeAPIClient {
    /// Summarizes cached translation entries in SQLite `ai_cache` and sender-level translation overrides.
    public func aiTranslationMemorySummary() async throws -> TranslationMemorySummaryResult {
        try await callEmpty(method: "ai.translation_memory_summary")
    }

    /// Queries paginated translation memory entries with optional search, kind, and language filters.
    public func aiTranslationMemoryList(
        query: String? = nil,
        kind: String? = nil,
        targetLanguage: String? = nil,
        limit: Int = 50,
        offset: Int = 0
    ) async throws -> TranslationMemoryListResult {
        let trimmedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = (trimmedQuery?.isEmpty == false) ? trimmedQuery : nil
        let trimmedKind = kind?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveKind = (trimmedKind?.isEmpty == false && trimmedKind != "all") ? trimmedKind : nil
        let trimmedLang = targetLanguage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLang = (trimmedLang?.isEmpty == false && trimmedLang != "all") ? trimmedLang : nil
        return try await call(
            method: "ai.translation_memory_list",
            params: TranslationMemoryListRpcParams(
                query: effectiveQuery,
                kind: effectiveKind,
                target_language: effectiveLang,
                limit: max(1, min(limit, 200)),
                offset: max(0, offset)
            )
        )
    }

    /// Deletes one or more translation cache entries by `cache_key`.
    public func aiTranslationMemoryDelete(
        cacheKeys: [String]
    ) async throws -> TranslationMemoryMutationResult {
        let cleaned = cacheKeys
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else {
            return TranslationMemoryMutationResult(deletedCount: 0, reclaimedBytes: 0)
        }
        return try await call(
            method: "ai.translation_memory_delete",
            params: TranslationMemoryDeleteRpcParams(cache_keys: cleaned)
        )
    }

    /// Purges translation cache entries matching optional kind, target language, and age criteria.
    public func aiTranslationMemoryPurge(
        kind: String? = nil,
        targetLanguage: String? = nil,
        olderThanDays: Int? = nil
    ) async throws -> TranslationMemoryMutationResult {
        let trimmedKind = kind?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveKind = (trimmedKind?.isEmpty == false && trimmedKind != "all") ? trimmedKind : nil
        let trimmedLang = targetLanguage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLang = (trimmedLang?.isEmpty == false && trimmedLang != "all") ? trimmedLang : nil
        let effectiveDays = olderThanDays.map { max(0, $0) }
        return try await call(
            method: "ai.translation_memory_purge",
            params: TranslationMemoryPurgeRpcParams(
                kind: effectiveKind,
                target_language: effectiveLang,
                older_than_days: effectiveDays
            )
        )
    }
}
