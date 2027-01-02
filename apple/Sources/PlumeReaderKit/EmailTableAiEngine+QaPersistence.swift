import Foundation
import PlumeModels

/// Table-scoped SQLite KV cache key & JSON persistence codec for `EmailTableAiQaTurn` histories.
extension EmailTableAiEngine {
    public static let maxPersistedQaTurns = 30

    private struct PersistedQaTurnDTO: Codable, Sendable {
        let id: String
        let question: String
        let answer: String
        let citedRows: [Int]
        let createdAtTs: Double

        init(from turn: EmailTableAiQaTurn) {
            self.id = turn.id
            self.question = turn.question
            self.answer = turn.answer
            self.citedRows = turn.citedRows
            self.createdAtTs = turn.createdAt.timeIntervalSince1970
        }

        func toModel() -> EmailTableAiQaTurn {
            EmailTableAiQaTurn(
                id: id,
                question: question,
                answer: answer,
                citedRows: citedRows,
                createdAt: Date(timeIntervalSince1970: createdAtTs)
            )
        }
    }

    /// Builds a deterministic FNV-1a table-scoped KV cache key for persisted Q&A turns.
    public static func qaCacheKey(
        for table: ExtractedEmailTable,
        subject: String = "",
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        "table_ai_qa:\(tableFingerprint(table: table, subject: subject)):\(targetLanguage.rawValue)"
    }

    /// Encodes Q&A turns into a versioned SQLite KV cache payload; returns `nil` when `isDemo` is `true`
    /// so `--demo` fixtures are never written to persistent storage.
    public static func encodeQaTurns(
        _ turns: [EmailTableAiQaTurn],
        isDemo: Bool = false,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard !isDemo else { return nil }
        let bounded = Array(turns.suffix(maxPersistedQaTurns)).map(PersistedQaTurnDTO.init(from:))
        return encodeCache(bounded, isDemo: false, nowTs: nowTs)
    }

    /// Decodes persisted Q&A turns from a SQLite KV cache payload, honoring TTL and demo isolation.
    public static func decodeQaTurns(
        _ rawJson: String,
        skipDemoEntries: Bool = true,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = defaultCacheTTLSeconds
    ) -> [EmailTableAiQaTurn]? {
        guard let dtos = decodeCache(
            rawJson,
            as: [PersistedQaTurnDTO].self,
            skipDemoEntries: skipDemoEntries,
            nowTs: nowTs,
            ttlSeconds: ttlSeconds
        ) else {
            return nil
        }
        return dtos.map { $0.toModel() }
    }
}
