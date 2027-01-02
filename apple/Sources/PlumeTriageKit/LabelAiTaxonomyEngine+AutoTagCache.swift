import Foundation
import PlumeModels

// MARK: - Short-Lived Per-Scope SQLite KV Cache for Inbox Auto-Tagger (15-Minute TTL)

extension LabelAiTaxonomyEngine {
    /// 15-minute (900s) short-lived SQLite KV cache TTL for per-scope auto-tagger batches.
    public static let autoTagCacheTTLSeconds: TimeInterval = 15 * 60

    private struct AutoTagCacheEnvelope: Codable, Sendable {
        let cachedAtTs: TimeInterval
        let report: LabelAiAutoTagBatchReport
    }

    /// Deterministic per-scope cache key hashing `(scope, sorted label ids/names, recent message ids, targetLanguage)`.
    public static func autoTagCacheKey(
        scope: LabelAiAutoTagScope,
        labels: [MailLabel],
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        var raw = "autotag-v1|\(scope.rawValue)|\(targetLanguage.rawValue)|L:"
        for label in labels.sorted(by: { $0.id < $1.id }) {
            raw += "\(label.id)#\(label.name);"
        }
        raw += "|M:"
        let candidates = candidateMessages(from: messages, scope: scope, limit: 18)
        for msg in candidates {
            let existingIds = msg.labels.map(\.id).sorted().joined(separator: ",")
            raw += "\(msg.id)#[\(existingIds)];"
        }
        return "label_ai_autotag:\(scope.rawValue):\(autoTagFnv1aHex(raw)):\(targetLanguage.rawValue)"
    }

    /// Encodes a fresh auto-tagger batch report inside a timestamped 15-minute TTL envelope.
    public static func encodeAutoTagCache(
        _ report: LabelAiAutoTagBatchReport,
        now: Date = Date()
    ) -> String? {
        var sanitized = report
        sanitized.fromCache = false
        let envelope = AutoTagCacheEnvelope(
            cachedAtTs: now.timeIntervalSince1970,
            report: sanitized
        )
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Decodes a cached auto-tagger batch report if within the 15-minute (900s) TTL window.
    public static func decodeAutoTagCache(
        _ json: String,
        now: Date = Date()
    ) -> LabelAiAutoTagBatchReport? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(AutoTagCacheEnvelope.self, from: data) else {
            return nil
        }
        let age = now.timeIntervalSince1970 - envelope.cachedAtTs
        guard age >= -60, age <= autoTagCacheTTLSeconds else { return nil }
        return envelope.report
    }

    private static func autoTagFnv1aHex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }
}
