import Foundation
import PlumeModels

/// Selectable cross-language enrichment pack for macOS CoreSpotlight indexing.
public enum SpotlightBilingualLanguagePack: String, Codable, CaseIterable, Identifiable, Sendable {
    case zhEn = "zh-Hans_en"
    case zhEnJa = "zh-Hans_en_ja"
    case enDeFr = "en_de_fr"
    case enEsKo = "en_es_ko"

    public var id: String { rawValue }

    public var languageCodes: [String] {
        switch self {
        case .zhEn: ["zh-Hans", "en"]
        case .zhEnJa: ["zh-Hans", "en", "ja"]
        case .enDeFr: ["en", "de", "fr"]
        case .enEsKo: ["en", "es", "ko"]
        }
    }

    public var shortBadge: String {
        switch self {
        case .zhEn: "中 ↔ EN"
        case .zhEnJa: "中 ↔ EN ↔ JA"
        case .enDeFr: "EN ↔ DE / FR"
        case .enEsKo: "EN ↔ ES / KO"
        }
    }

    public var outputLanguageHint: String {
        switch self {
        case .zhEn: "zh-Hans, en"
        case .zhEnJa: "zh-Hans, en, ja"
        case .enDeFr: "en, de, fr"
        case .enEsKo: "en, es, ko"
        }
    }

    public func displayName(localeCode: String) -> String {
        switch self {
        case .zhEn: SpotlightAiBilingualL10n.string("spotlight_ai.pack.zh_en", localeCode: localeCode)
        case .zhEnJa: SpotlightAiBilingualL10n.string("spotlight_ai.pack.zh_en_ja", localeCode: localeCode)
        case .enDeFr: SpotlightAiBilingualL10n.string("spotlight_ai.pack.en_de_fr", localeCode: localeCode)
        case .enEsKo: SpotlightAiBilingualL10n.string("spotlight_ai.pack.en_es_ko", localeCode: localeCode)
        }
    }

    public static func defaultPack(for localeCode: String) -> SpotlightBilingualLanguagePack {
        let _ = localeCode
        return .zhEn
    }
}

/// Provenance of a Spotlight bilingual enrichment entry.
public enum SpotlightEnrichmentSource: String, Codable, Sendable {
    case ai
    case localFallback
}

/// Persisted cross-language search enrichment entry attached to a message ID.
public struct SpotlightBilingualEnrichmentEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: String { messageId }
    public let messageId: String
    public var detectedLanguage: String
    public var bilingualTitle: String
    public var crossLanguageKeywords: [String]
    public var bilingualSnippet: String?
    public var semanticCategory: String
    public var privacySubjectOnly: Bool
    public var enrichedAt: Date
    public var source: SpotlightEnrichmentSource

    public init(
        messageId: String,
        detectedLanguage: String,
        bilingualTitle: String,
        crossLanguageKeywords: [String],
        bilingualSnippet: String? = nil,
        semanticCategory: String,
        privacySubjectOnly: Bool,
        enrichedAt: Date = Date(),
        source: SpotlightEnrichmentSource
    ) {
        self.messageId = messageId
        self.detectedLanguage = detectedLanguage
        self.bilingualTitle = bilingualTitle
        self.crossLanguageKeywords = crossLanguageKeywords
        self.bilingualSnippet = privacySubjectOnly ? nil : bilingualSnippet
        self.semanticCategory = semanticCategory
        self.privacySubjectOnly = privacySubjectOnly
        self.enrichedAt = enrichedAt
        self.source = source
    }
}

/// Single email match inside the Before vs. After Spotlight Recall Simulator.
public struct SpotlightAiRecallHit: Equatable, Sendable, Identifiable {
    public var id: String { messageId }
    public let messageId: String
    public let subject: String
    public let senderDisplay: String
    public let matchedRawFields: [String]
    public let matchedAiKeywords: [String]
    public let isRawMatch: Bool
    public let isEnrichedMatch: Bool

    public var isRescuedByAi: Bool {
        !isRawMatch && isEnrichedMatch
    }

    public init(
        messageId: String,
        subject: String,
        senderDisplay: String,
        matchedRawFields: [String],
        matchedAiKeywords: [String],
        isRawMatch: Bool,
        isEnrichedMatch: Bool
    ) {
        self.messageId = messageId
        self.subject = subject
        self.senderDisplay = senderDisplay
        self.matchedRawFields = matchedRawFields
        self.matchedAiKeywords = matchedAiKeywords
        self.isRawMatch = isRawMatch
        self.isEnrichedMatch = isEnrichedMatch
    }
}

/// Summary of a simulated Before vs. After CoreSpotlight query probe.
public struct SpotlightAiRecallProbeReport: Equatable, Sendable {
    public let query: String
    public let rawHitCount: Int
    public let enrichedHitCount: Int
    public let netGainCount: Int
    public let hits: [SpotlightAiRecallHit]

    public init(
        query: String,
        rawHitCount: Int,
        enrichedHitCount: Int,
        netGainCount: Int,
        hits: [SpotlightAiRecallHit]
    ) {
        self.query = query
        self.rawHitCount = rawHitCount
        self.enrichedHitCount = enrichedHitCount
        self.netGainCount = netGainCount
        self.hits = hits
    }
}

/// Quick-test query chip for the Recall Probe Lab.
public struct SpotlightAiProbeChip: Identifiable, Equatable, Sendable {
    public var id: String { query }
    public let query: String
    public let hint: String

    public init(query: String, hint: String) {
        self.query = query
        self.hint = hint
    }
}

/// Persistence layer for Spotlight AI bilingual enrichments, honoring `--demo` isolation.
public enum SpotlightAiEnrichmentStore {
    public static let defaultsKey = "plume.spotlight.ai_enrichments.v1"
    public static let packDefaultsKey = "plume.spotlight.ai_language_pack.v1"

    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> [String: SpotlightBilingualEnrichmentEntry] {
        guard !isDemoMode,
              let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([SpotlightBilingualEnrichmentEntry].self, from: data) else {
            return [:]
        }
        var map: [String: SpotlightBilingualEnrichmentEntry] = [:]
        map.reserveCapacity(decoded.count)
        for entry in decoded {
            map[entry.messageId] = entry
        }
        return map
    }

    public static func save(
        _ entriesById: [String: SpotlightBilingualEnrichmentEntry],
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode else { return }
        let sorted = entriesById.values.sorted { $0.messageId < $1.messageId }
        guard let data = try? JSONEncoder().encode(sorted) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    public static func clear(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode else { return }
        defaults.removeObject(forKey: defaultsKey)
    }

    public static func loadLanguagePack(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        localeCode: String
    ) -> SpotlightBilingualLanguagePack {
        guard !isDemoMode,
              let raw = defaults.string(forKey: packDefaultsKey),
              let pack = SpotlightBilingualLanguagePack(rawValue: raw) else {
            return SpotlightBilingualLanguagePack.defaultPack(for: localeCode)
        }
        return pack
    }

    public static func saveLanguagePack(
        _ pack: SpotlightBilingualLanguagePack,
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode else { return }
        defaults.set(pack.rawValue, forKey: packDefaultsKey)
    }
}
