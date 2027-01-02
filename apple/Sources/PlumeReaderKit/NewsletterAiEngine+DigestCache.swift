import Foundation
import PlumeModels

/// Short-TTL SQLite cache envelope for compiled Newsletter Cross-Issue Digests.
public struct NewsletterCachedDigestEnvelope: Codable, Sendable, Equatable {
    public let savedAtTs: Int64
    public let digest: NewsletterCrossIssueDigest

    public init(savedAtTs: Int64, digest: NewsletterCrossIssueDigest) {
        self.savedAtTs = savedAtTs
        self.digest = digest
    }
}

extension NewsletterAiEngine {
    /// 6-hour default TTL for cross-issue digest cache entries.
    public static let defaultDigestCacheTTLSeconds: Int64 = 6 * 3600

    /// Deterministic FNV-1a 64-bit hex hash (stable across launches; avoids Swift's randomized `Hasher`).
    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    /// Computes a stable fingerprint over enabled glossary entries (returns `"none"` when empty).
    public static func glossaryFingerprint(for entries: [TranslationGlossaryEntry]) -> String {
        var normalized: [String] = []
        for entry in entries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { continue }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let preserve = entry.effectivePreserveOriginal
            normalized.append("\(src.lowercased())|\(preserve ? "" : tgt)|\(preserve ? "1" : "0")")
        }
        guard !normalized.isEmpty else { return "none" }
        let sorted = Array(Set(normalized)).sorted()
        return fnv1a64Hex(sorted.joined(separator: "\n"))
    }

    /// Deterministic SQLite cache key for a cross-issue digest compilation.
    public static func digestCacheKey(
        candidateIds: [String],
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String
    ) -> String {
        let cleanedIds = Array(
            Set(
                candidateIds
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
        ).sorted()
        let idsHash = cleanedIds.isEmpty ? "empty" : fnv1a64Hex(cleanedIds.joined(separator: "\n"))
        let cleanedGlossary = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        let glossaryPart = cleanedGlossary.isEmpty ? "none" : cleanedGlossary
        return "nl_digest:\(idsHash):\(targetLanguage.rawValue):\(glossaryPart)"
    }

    /// Encodes a digest together with its save timestamp into a compact JSON cache payload.
    public static func encodeDigestCache(
        _ digest: NewsletterCrossIssueDigest,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        let envelope = NewsletterCachedDigestEnvelope(savedAtTs: nowTs, digest: digest)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(envelope)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Decodes a cached digest JSON payload, returning `nil` if malformed or expired past `ttlSeconds`.
    public static func decodeDigestCache(
        _ rawJson: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = defaultDigestCacheTTLSeconds
    ) -> NewsletterCrossIssueDigest? {
        guard ttlSeconds > 0,
              let data = rawJson.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(NewsletterCachedDigestEnvelope.self, from: data)
        else {
            return nil
        }
        guard (nowTs - envelope.savedAtTs) <= ttlSeconds else {
            return nil
        }
        return envelope.digest
    }
}
