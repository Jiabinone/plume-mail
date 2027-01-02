import Foundation
import Observation

// MARK: - Daemon Translation Memory RPC Models

public struct TranslationMemoryKindBreakdown: Codable, Sendable, Equatable, Identifiable {
    public let kind: String
    public let count: UInt64
    public let totalBytes: UInt64

    public var id: String { kind }

    public init(kind: String, count: UInt64, totalBytes: UInt64) {
        self.kind = kind
        self.count = count
        self.totalBytes = totalBytes
    }

    enum CodingKeys: String, CodingKey {
        case kind
        case count
        case totalBytes = "total_bytes"
    }
}

public struct TranslationMemoryLangBreakdown: Codable, Sendable, Equatable, Identifiable {
    public let targetLanguage: String
    public let count: UInt64
    public let totalBytes: UInt64

    public var id: String { targetLanguage }

    public init(targetLanguage: String, count: UInt64, totalBytes: UInt64) {
        self.targetLanguage = targetLanguage
        self.count = count
        self.totalBytes = totalBytes
    }

    enum CodingKeys: String, CodingKey {
        case targetLanguage = "target_language"
        case count
        case totalBytes = "total_bytes"
    }
}

public struct SenderTranslationOverride: Codable, Sendable, Equatable, Identifiable {
    public let senderAddr: String
    public let autoTranslate: Bool?
    public let displayMode: String?
    public let engine: String?
    public let updatedAtTs: Int64

    public var id: String { senderAddr }

    public init(
        senderAddr: String,
        autoTranslate: Bool?,
        displayMode: String?,
        engine: String?,
        updatedAtTs: Int64
    ) {
        self.senderAddr = senderAddr
        self.autoTranslate = autoTranslate
        self.displayMode = displayMode
        self.engine = engine
        self.updatedAtTs = updatedAtTs
    }

    enum CodingKeys: String, CodingKey {
        case senderAddr = "sender_addr"
        case autoTranslate = "auto_translate"
        case displayMode = "display_mode"
        case engine
        case updatedAtTs = "updated_at_ts"
    }
}

public struct TranslationMemorySummaryResult: Codable, Sendable, Equatable {
    public let totalEntries: UInt64
    public let totalBytes: UInt64
    public let oldestCreatedAtTs: Int64?
    public let newestCreatedAtTs: Int64?
    public let byKind: [TranslationMemoryKindBreakdown]
    public let byTargetLanguage: [TranslationMemoryLangBreakdown]
    public let senderOverrides: [SenderTranslationOverride]
    public let isDemoSeeded: Bool

    public static let empty = TranslationMemorySummaryResult(
        totalEntries: 0,
        totalBytes: 0,
        oldestCreatedAtTs: nil,
        newestCreatedAtTs: nil,
        byKind: [],
        byTargetLanguage: [],
        senderOverrides: [],
        isDemoSeeded: false
    )

    public init(
        totalEntries: UInt64,
        totalBytes: UInt64,
        oldestCreatedAtTs: Int64?,
        newestCreatedAtTs: Int64?,
        byKind: [TranslationMemoryKindBreakdown],
        byTargetLanguage: [TranslationMemoryLangBreakdown],
        senderOverrides: [SenderTranslationOverride],
        isDemoSeeded: Bool = false
    ) {
        self.totalEntries = totalEntries
        self.totalBytes = totalBytes
        self.oldestCreatedAtTs = oldestCreatedAtTs
        self.newestCreatedAtTs = newestCreatedAtTs
        self.byKind = byKind
        self.byTargetLanguage = byTargetLanguage
        self.senderOverrides = senderOverrides
        self.isDemoSeeded = isDemoSeeded
    }

    enum CodingKeys: String, CodingKey {
        case totalEntries = "total_entries"
        case totalBytes = "total_bytes"
        case oldestCreatedAtTs = "oldest_created_at_ts"
        case newestCreatedAtTs = "newest_created_at_ts"
        case byKind = "by_kind"
        case byTargetLanguage = "by_target_language"
        case senderOverrides = "sender_overrides"
        case isDemoSeeded = "is_demo_seeded"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.totalEntries = try c.decodeIfPresent(UInt64.self, forKey: .totalEntries) ?? 0
        self.totalBytes = try c.decodeIfPresent(UInt64.self, forKey: .totalBytes) ?? 0
        self.oldestCreatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .oldestCreatedAtTs)
        self.newestCreatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .newestCreatedAtTs)
        self.byKind = try c.decodeIfPresent([TranslationMemoryKindBreakdown].self, forKey: .byKind) ?? []
        self.byTargetLanguage = try c.decodeIfPresent([TranslationMemoryLangBreakdown].self, forKey: .byTargetLanguage) ?? []
        self.senderOverrides = try c.decodeIfPresent([SenderTranslationOverride].self, forKey: .senderOverrides) ?? []
        self.isDemoSeeded = try c.decodeIfPresent(Bool.self, forKey: .isDemoSeeded) ?? false
    }
}

public struct TranslationMemoryEntry: Codable, Sendable, Equatable, Identifiable {
    public let cacheKey: String
    public let kind: String
    public let targetLanguage: String
    public let sourceLanguage: String?
    public let subjectPreview: String
    public let bodyPreview: String
    public let byteSize: UInt64
    public let createdAtTs: Int64

    public var id: String { cacheKey }

    public init(
        cacheKey: String,
        kind: String,
        targetLanguage: String,
        sourceLanguage: String?,
        subjectPreview: String,
        bodyPreview: String,
        byteSize: UInt64,
        createdAtTs: Int64
    ) {
        self.cacheKey = cacheKey
        self.kind = kind
        self.targetLanguage = targetLanguage
        self.sourceLanguage = sourceLanguage
        self.subjectPreview = subjectPreview
        self.bodyPreview = bodyPreview
        self.byteSize = byteSize
        self.createdAtTs = createdAtTs
    }

    enum CodingKeys: String, CodingKey {
        case cacheKey = "cache_key"
        case kind
        case targetLanguage = "target_language"
        case sourceLanguage = "source_language"
        case subjectPreview = "subject_preview"
        case bodyPreview = "body_preview"
        case byteSize = "byte_size"
        case createdAtTs = "created_at_ts"
    }
}

public struct TranslationMemoryListResult: Codable, Sendable, Equatable {
    public let totalMatched: UInt64
    public let entries: [TranslationMemoryEntry]
    public let isDemoSeeded: Bool

    public static let empty = TranslationMemoryListResult(
        totalMatched: 0,
        entries: [],
        isDemoSeeded: false
    )

    public init(
        totalMatched: UInt64,
        entries: [TranslationMemoryEntry],
        isDemoSeeded: Bool = false
    ) {
        self.totalMatched = totalMatched
        self.entries = entries
        self.isDemoSeeded = isDemoSeeded
    }

    enum CodingKeys: String, CodingKey {
        case totalMatched = "total_matched"
        case entries
        case isDemoSeeded = "is_demo_seeded"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.totalMatched = try c.decodeIfPresent(UInt64.self, forKey: .totalMatched) ?? 0
        self.entries = try c.decodeIfPresent([TranslationMemoryEntry].self, forKey: .entries) ?? []
        self.isDemoSeeded = try c.decodeIfPresent(Bool.self, forKey: .isDemoSeeded) ?? false
    }
}

public struct TranslationMemoryMutationResult: Codable, Sendable, Equatable {
    public let deletedCount: UInt64
    public let reclaimedBytes: UInt64

    public init(deletedCount: UInt64, reclaimedBytes: UInt64) {
        self.deletedCount = deletedCount
        self.reclaimedBytes = reclaimedBytes
    }

    enum CodingKeys: String, CodingKey {
        case deletedCount = "deleted_count"
        case reclaimedBytes = "reclaimed_bytes"
    }
}

// MARK: - Domain Auto-Translation Policy Models & Store

public enum TranslationPolicyMatchScope: String, Codable, Sendable, CaseIterable, Identifiable {
    case domain
    case sender

    public var id: String { rawValue }
}

public enum TranslationPolicyAction: String, Codable, Sendable, CaseIterable, Identifiable {
    case autoTranslate = "auto_translate"
    case neverTranslate = "never_translate"

    public var id: String { rawValue }
}

public enum TranslationPolicyTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case natural
    case businessFormal = "business_formal"
    case concise
    case technical

    public var id: String { rawValue }
}

public struct DomainTranslationRule: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var pattern: String
    public var matchScope: TranslationPolicyMatchScope
    public var action: TranslationPolicyAction
    public var targetLanguage: String
    public var displayMode: String
    public var tone: TranslationPolicyTone
    public var note: String
    public var updatedAt: Int64

    public init(
        id: UUID = UUID(),
        pattern: String,
        matchScope: TranslationPolicyMatchScope = .domain,
        action: TranslationPolicyAction = .autoTranslate,
        targetLanguage: String = "zh-Hans",
        displayMode: String = "bilingual",
        tone: TranslationPolicyTone = .natural,
        note: String = "",
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.pattern = pattern
        self.matchScope = matchScope
        self.action = action
        self.targetLanguage = targetLanguage
        self.displayMode = displayMode
        self.tone = tone
        self.note = note
        self.updatedAt = updatedAt
    }

    public static func normalizedPattern(_ raw: String, scope: TranslationPolicyMatchScope) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if scope == .domain && cleaned.hasPrefix("@") {
            cleaned.removeFirst()
        }
        return cleaned
    }
}

@Observable
@MainActor
public final class TranslationPolicyStore {
    public static let shared = TranslationPolicyStore()
    private static let defaultsKey = "plume.translation.domain_policies.v1"

    public var rules: [DomainTranslationRule] = []
    public var isDemoIsolated: Bool = false
    private var hasSeededDemo: Bool = false

    public var activeCount: Int { rules.count }

    public init() {
        loadFromDefaults()
    }

    public func configureForDemoIfNeeded(isDemo: Bool, localeCode: String) {
        if isDemo {
            isDemoIsolated = true
            guard !hasSeededDemo else { return }
            hasSeededDemo = true
            let isZh = localeCode.lowercased().hasPrefix("zh")
            let now = Int64(Date().timeIntervalSince1970)
            rules = [
                DomainTranslationRule(
                    pattern: "*.co.jp",
                    matchScope: .domain,
                    action: .autoTranslate,
                    targetLanguage: "zh-Hans",
                    displayMode: "bilingual",
                    tone: .businessFormal,
                    note: isZh ? "日本商务合作方自动双语翻译（正式敬语）" : "Japanese business partners in formal bilingual view",
                    updatedAt: now - 7_200
                ),
                DomainTranslationRule(
                    pattern: "munich-sensors.de",
                    matchScope: .domain,
                    action: .autoTranslate,
                    targetLanguage: "zh-Hans",
                    displayMode: "bilingual",
                    tone: .technical,
                    note: isZh ? "德国硬件工程团队保留术语直译" : "German hardware engineering lab with technical precision",
                    updatedAt: now - 43_200
                ),
                DomainTranslationRule(
                    pattern: "plume.dev",
                    matchScope: .domain,
                    action: .neverTranslate,
                    targetLanguage: "en",
                    displayMode: "original",
                    tone: .natural,
                    note: isZh ? "内部工程域名保持原文不自动翻译" : "Internal engineering domain stays untranslated",
                    updatedAt: now - 86_400
                ),
            ]
        } else if isDemoIsolated {
            isDemoIsolated = false
            hasSeededDemo = false
            loadFromDefaults()
        }
    }

    @discardableResult
    public func upsertRule(_ candidate: DomainTranslationRule) -> Bool {
        let normalized = DomainTranslationRule.normalizedPattern(candidate.pattern, scope: candidate.matchScope)
        guard !normalized.isEmpty else { return false }
        var updated = candidate
        updated.pattern = normalized
        updated.updatedAt = Int64(Date().timeIntervalSince1970)

        if let idx = rules.firstIndex(where: {
            $0.matchScope == updated.matchScope
                && $0.pattern.caseInsensitiveCompare(normalized) == .orderedSame
        }) {
            rules[idx] = DomainTranslationRule(
                id: rules[idx].id,
                pattern: updated.pattern,
                matchScope: updated.matchScope,
                action: updated.action,
                targetLanguage: updated.targetLanguage,
                displayMode: updated.displayMode,
                tone: updated.tone,
                note: updated.note,
                updatedAt: updated.updatedAt
            )
        } else {
            rules.insert(updated, at: 0)
        }
        persistIfNeeded()
        return true
    }

    public func toggleAction(id: UUID) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        let next: TranslationPolicyAction = rules[idx].action == .autoTranslate ? .neverTranslate : .autoTranslate
        rules[idx].action = next
        if next == .neverTranslate {
            rules[idx].displayMode = "original"
        } else if rules[idx].displayMode == "original" {
            rules[idx].displayMode = "bilingual"
        }
        rules[idx].updatedAt = Int64(Date().timeIntervalSince1970)
        persistIfNeeded()
    }

    public func deleteRule(id: UUID) {
        rules.removeAll { $0.id == id }
        persistIfNeeded()
    }

    @discardableResult
    public func applyRules(_ incoming: [DomainTranslationRule]) -> Int {
        var applied = 0
        for rule in incoming {
            if upsertRule(rule) {
                applied += 1
            }
        }
        return applied
    }

    private func loadFromDefaults() {
        guard let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
              let decoded = try? JSONDecoder().decode([DomainTranslationRule].self, from: data)
        else {
            rules = []
            return
        }
        rules = decoded
    }

    private func persistIfNeeded() {
        guard !isDemoIsolated else { return }
        if let data = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
