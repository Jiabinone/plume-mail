import Foundation
import PlumeModels

// MARK: - Forensic Risk & Fact Taxonomy

/// Overall authenticity and urgency verdict produced by the Nested `.eml` AI Forensic Decoder.
public enum NestedEmlAiRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case safe
    case caution
    case highRisk
    case critical

    public var id: String { rawValue }

    /// Numeric severity rank (`safe = 0` ... `critical = 3`).
    public var sortRank: Int {
        switch self {
        case .safe: 0
        case .caution: 1
        case .highRisk: 2
        case .critical: 3
        }
    }

    public var l10nKey: String { "nested_eml_ai.risk.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .safe: "checkmark.shield.fill"
        case .caution: "exclamationmark.circle.fill"
        case .highRisk: "exclamationmark.triangle.fill"
        case .critical: "flame.fill"
        }
    }
}

/// Semantic category for an extracted claim or forensic fact from a nested `.eml`.
public enum NestedEmlAiFactCategory: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case amount
    case deadline
    case commitment
    case identity
    case security
    case attachment

    public var id: String { rawValue }

    public var l10nKey: String { "nested_eml_ai.fact_cat.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .amount: "dollarsign.circle"
        case .deadline: "calendar.badge.clock"
        case .commitment: "checkmark.seal"
        case .identity: "person.text.rectangle"
        case .security: "shield.lefthalf.filled"
        case .attachment: "paperclip"
        }
    }
}

/// Structured fact/claim extracted from a nested `.eml` with verbatim evidence and explanation.
public struct NestedEmlAiExtractedFact: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var category: NestedEmlAiFactCategory
    public var label: String
    public var verbatimValue: String
    public var bilingualExplanation: String

    public init(
        id: String = UUID().uuidString,
        category: NestedEmlAiFactCategory,
        label: String,
        verbatimValue: String,
        bilingualExplanation: String
    ) {
        self.id = id
        self.category = category
        self.label = label
        self.verbatimValue = verbatimValue
        self.bilingualExplanation = bilingualExplanation
    }
}

/// Structured bilingual forensic brief explaining authenticity, summary, facts, and next steps.
public struct NestedEmlAiForensicBrief: Codable, Sendable, Equatable {
    public var detectedSourceLanguage: String
    public var targetLanguage: TranslationTargetLanguage
    public var riskLevel: NestedEmlAiRiskLevel
    public var headline: String
    public var executiveSummary: String
    public var securityPlainExplanation: String
    public var facts: [NestedEmlAiExtractedFact]
    public var recommendedActions: [String]
    public var isHeuristicFallback: Bool

    public init(
        detectedSourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        riskLevel: NestedEmlAiRiskLevel,
        headline: String,
        executiveSummary: String,
        securityPlainExplanation: String,
        facts: [NestedEmlAiExtractedFact],
        recommendedActions: [String],
        isHeuristicFallback: Bool = false
    ) {
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.riskLevel = riskLevel
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.securityPlainExplanation = securityPlainExplanation
        self.facts = facts
        self.recommendedActions = recommendedActions
        self.isHeuristicFallback = isHeuristicFallback
    }
}

// MARK: - Bilingual Paragraph Translation Models

/// Single aligned original + translated paragraph pair from a nested `.eml` body.
public struct NestedEmlBilingualParagraph: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: Int
    public var original: String
    public var translated: String

    public init(id: Int, original: String, translated: String) {
        self.id = id
        self.original = original
        self.translated = translated
    }
}

/// Cached paragraph-level bilingual translation result for a nested `.eml`.
public struct NestedEmlBilingualTranslation: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var translatedSubject: String
    public var paragraphs: [NestedEmlBilingualParagraph]
    public var wasTruncated: Bool
    public var glossaryTermCount: Int

    public init(
        targetLanguage: TranslationTargetLanguage,
        translatedSubject: String,
        paragraphs: [NestedEmlBilingualParagraph],
        wasTruncated: Bool = false,
        glossaryTermCount: Int = 0
    ) {
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.paragraphs = paragraphs
        self.wasTruncated = wasTruncated
        self.glossaryTermCount = glossaryTermCount
    }
}

// MARK: - Drawer UI Modes

/// Top-level tab inside `NestedEmlAiDecoderDrawerView`.
public enum NestedEmlAiDrawerTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case brief
    case bilingual

    public var id: String { rawValue }

    public var l10nKey: String { "nested_eml_ai.tab.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .brief: "shield.lefthalf.filled"
        case .bilingual: "character.book.closed"
        }
    }
}

/// Reading layout toggle inside the Bilingual Reader tab.
public enum NestedEmlBilingualDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case interleaved
    case translationOnly

    public var id: String { rawValue }

    public var l10nKey: String { "nested_eml_ai.bilingual.mode.\(rawValue)" }
}

// MARK: - Cross-Language Escalation Studio Models

/// User goal when drafting a reply or escalation backed by nested `.eml` evidence.
public enum NestedEmlEscalationIntent: String, Codable, Sendable, CaseIterable, Identifiable {
    case replyOriginal
    case internalEscalation
    case securityReport
    case requestClarification

    public var id: String { rawValue }

    public var l10nKey: String { "nested_eml_ai.intent.\(rawValue)" }
    public var descL10nKey: String { "nested_eml_ai.intent.\(rawValue).desc" }

    public var sfSymbolName: String {
        switch self {
        case .replyOriginal: "arrowshape.turn.up.left.fill"
        case .internalEscalation: "person.2.wave.2.fill"
        case .securityReport: "exclamationmark.shield.fill"
        case .requestClarification: "questionmark.bubble.fill"
        }
    }
}

/// Stylistic register for generated cross-language escalation/reply drafts.
public enum NestedEmlEscalationTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case executive
    case diplomatic
    case firm
    case legalFormal

    public var id: String { rawValue }

    public var l10nKey: String { "nested_eml_ai.tone.\(rawValue)" }
}

/// Single key evidence token checked for survival in the generated draft.
public struct NestedEmlFactGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var category: NestedEmlAiFactCategory
    public var token: String
    public var isPreserved: Bool

    public init(
        id: String = UUID().uuidString,
        category: NestedEmlAiFactCategory,
        token: String,
        isPreserved: Bool
    ) {
        self.id = id
        self.category = category
        self.token = token
        self.isPreserved = isPreserved
    }
}

/// Aggregate Evidence Fact Guard verification result for a generated draft.
public struct NestedEmlFactGuardResult: Codable, Sendable, Equatable {
    public var items: [NestedEmlFactGuardItem]

    public init(items: [NestedEmlFactGuardItem] = []) {
        self.items = items
    }

    public var totalCount: Int { items.count }
    public var preservedCount: Int { items.filter(\.isPreserved).count }
    public var allPreserved: Bool { !items.isEmpty && preservedCount == totalCount }
    public var missingItems: [NestedEmlFactGuardItem] { items.filter { !$0.isPreserved } }
}

/// Generated cross-language reply/escalation draft with native back-translation and fact guard.
public struct NestedEmlEscalationDraft: Codable, Sendable, Equatable {
    public var intent: NestedEmlEscalationIntent
    public var tone: NestedEmlEscalationTone
    public var recipientSuggestion: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var targetLanguage: TranslationTargetLanguage
    public var nativeLanguage: TranslationTargetLanguage
    public var factGuard: NestedEmlFactGuardResult

    public init(
        intent: NestedEmlEscalationIntent,
        tone: NestedEmlEscalationTone,
        recipientSuggestion: String,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        factGuard: NestedEmlFactGuardResult
    ) {
        self.intent = intent
        self.tone = tone
        self.recipientSuggestion = recipientSuggestion
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.targetLanguage = targetLanguage
        self.nativeLanguage = nativeLanguage
        self.factGuard = factGuard
    }
}
