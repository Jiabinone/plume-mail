import Foundation
import PlumeModels

/// Synthesis strategy for compiling an AI-enriched bilingual wiki note or cross-vault MOC.
public enum KnowledgeVaultAiStyle: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case executiveBilingual = "executive_bilingual"
    case studyDigest = "study_digest"
    case mocCrossSynthesis = "moc_cross_synthesis"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveBilingual: "doc.text.magnifyingglass"
        case .studyDigest: "book.pages"
        case .mocCrossSynthesis: "point.3.connected.trianglepath.dotted"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        KnowledgeVaultAiL10n.string("vault_ai.style.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        KnowledgeVaultAiL10n.string("vault_ai.style.\(rawValue).desc", localeCode: localeCode)
    }

    public static func from(raw: String?) -> KnowledgeVaultAiStyle {
        guard let raw else { return .executiveBilingual }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "study_digest", "studydigest", "study":
            return .studyDigest
        case "moc_cross_synthesis", "moccrosssynthesis", "moc":
            return .mocCrossSynthesis
        default:
            return .executiveBilingual
        }
    }
}

/// Preview toggle between raw compiled Markdown and AI-enriched bilingual wiki Markdown.
public enum KnowledgeVaultAiPreviewMode: String, CaseIterable, Identifiable, Sendable, Hashable {
    case raw = "raw"
    case aiEnriched = "ai_enriched"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        KnowledgeVaultAiL10n.string("vault_ai.preview_mode.\(rawValue)", localeCode: localeCode)
    }
}

/// A bilingual domain glossary entry extracted from an email thread.
public struct KnowledgeVaultAiGlossaryTerm: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { "\(sourceTerm)|\(translatedTerm)|\(note)" }
    public var sourceTerm: String
    public var translatedTerm: String
    public var note: String

    enum CodingKeys: String, CodingKey {
        case sourceTerm = "source_term"
        case translatedTerm = "translated_term"
        case note
    }

    public init(sourceTerm: String, translatedTerm: String, note: String = "") {
        self.sourceTerm = sourceTerm
        self.translatedTerm = translatedTerm
        self.note = note
    }
}

/// Verification report ensuring critical dates, monetary amounts, IDs, and `plume://` links survive synthesis.
public struct KnowledgeVaultAiFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public var checkedTokens: [String]
    public var missingTokens: [String]
    public var preservedDeepLinks: [String]
    public var isVerified: Bool

    enum CodingKeys: String, CodingKey {
        case checkedTokens = "checked_tokens"
        case missingTokens = "missing_tokens"
        case preservedDeepLinks = "preserved_deep_links"
        case isVerified = "is_verified"
    }

    public init(
        checkedTokens: [String] = [],
        missingTokens: [String] = [],
        preservedDeepLinks: [String] = [],
        isVerified: Bool = true
    ) {
        self.checkedTokens = checkedTokens
        self.missingTokens = missingTokens
        self.preservedDeepLinks = preservedDeepLinks
        self.isVerified = isVerified
    }

    public static let empty = KnowledgeVaultAiFactGuardReport()
}

/// Structured AI bilingual synthesis metadata and content attached to a single `KnowledgeVaultNote`.
public struct KnowledgeVaultAiEnrichment: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { "\(noteRelativePath)::\(targetLanguageCode)::\(style.rawValue)" }

    public let noteRelativePath: String
    public var targetLanguageCode: String
    public var style: KnowledgeVaultAiStyle
    public var bilingualTitle: String
    public var executiveSummary: String
    public var bilingualSummary: String
    public var decisions: [String]
    public var actionItems: [String]
    public var suggestedTags: [String]
    public var suggestedWikiLinks: [String]
    public var glossary: [KnowledgeVaultAiGlossaryTerm]
    public var bilingualQuotes: [String]
    public var factGuard: KnowledgeVaultAiFactGuardReport
    public var fromCache: Bool
    public var isHeuristicFallback: Bool
    public var generatedAtIso: String

    public var targetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: targetLanguageCode)
    }

    enum CodingKeys: String, CodingKey {
        case noteRelativePath = "note_relative_path"
        case targetLanguageCode = "target_language_code"
        case style
        case bilingualTitle = "bilingual_title"
        case executiveSummary = "executive_summary"
        case bilingualSummary = "bilingual_summary"
        case decisions
        case actionItems = "action_items"
        case suggestedTags = "suggested_tags"
        case suggestedWikiLinks = "suggested_wiki_links"
        case glossary
        case bilingualQuotes = "bilingual_quotes"
        case factGuard = "fact_guard"
        case fromCache = "from_cache"
        case isHeuristicFallback = "is_heuristic_fallback"
        case generatedAtIso = "generated_at_iso"
    }

    public init(
        noteRelativePath: String,
        targetLanguage: TranslationTargetLanguage,
        style: KnowledgeVaultAiStyle,
        bilingualTitle: String,
        executiveSummary: String,
        bilingualSummary: String = "",
        decisions: [String] = [],
        actionItems: [String] = [],
        suggestedTags: [String] = [],
        suggestedWikiLinks: [String] = [],
        glossary: [KnowledgeVaultAiGlossaryTerm] = [],
        bilingualQuotes: [String] = [],
        factGuard: KnowledgeVaultAiFactGuardReport = .empty,
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtIso: String = ""
    ) {
        self.noteRelativePath = noteRelativePath
        self.targetLanguageCode = targetLanguage.rawValue
        self.style = style
        self.bilingualTitle = bilingualTitle
        self.executiveSummary = executiveSummary
        self.bilingualSummary = bilingualSummary
        self.decisions = decisions
        self.actionItems = actionItems
        self.suggestedTags = suggestedTags
        self.suggestedWikiLinks = suggestedWikiLinks
        self.glossary = glossary
        self.bilingualQuotes = bilingualQuotes
        self.factGuard = factGuard
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtIso = generatedAtIso
    }
}

/// Live batch synthesis progress for enriching an entire Knowledge Vault plan.
public struct KnowledgeVaultAiBatchProgress: Sendable, Equatable {
    public var completed: Int
    public var total: Int
    public var currentTitle: String
    public var isRunning: Bool

    public init(
        completed: Int = 0,
        total: Int = 0,
        currentTitle: String = "",
        isRunning: Bool = false
    ) {
        self.completed = completed
        self.total = total
        self.currentTitle = currentTitle
        self.isRunning = isRunning
    }

    public static let idle = KnowledgeVaultAiBatchProgress()
}

/// Versioned SQLite KV cache envelope for persisted note enrichments.
public struct KnowledgeVaultAiCacheEnvelope: Codable, Sendable, Equatable {
    public let savedAtTs: Int64
    public let enrichment: KnowledgeVaultAiEnrichment

    enum CodingKeys: String, CodingKey {
        case savedAtTs = "saved_at_ts"
        case enrichment
    }

    public init(savedAtTs: Int64, enrichment: KnowledgeVaultAiEnrichment) {
        self.savedAtTs = savedAtTs
        self.enrichment = enrichment
    }
}
