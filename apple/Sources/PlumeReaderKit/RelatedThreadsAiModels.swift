import Foundation
import PlumeModels

/// Codable snapshot of `RelatedThreadReason` for SQLite KV caching and timeline display.
public enum RelatedThreadReasonTag: Codable, Hashable, Sendable, Equatable {
    case sharedReference(String)
    case sharedTopic([String])
    case sameDomain(String)
    case sameSender

    public init(from reason: RelatedThreadReason) {
        switch reason {
        case .sharedReference(let token):
            self = .sharedReference(token)
        case .sharedTopic(let terms):
            self = .sharedTopic(terms)
        case .sameDomain(let domain):
            self = .sameDomain(domain)
        case .sameSender:
            self = .sameSender
        }
    }

    public var asReason: RelatedThreadReason {
        switch self {
        case .sharedReference(let token):
            .sharedReference(token)
        case .sharedTopic(let terms):
            .sharedTopic(terms)
        case .sameDomain(let domain):
            .sameDomain(domain)
        case .sameSender:
            .sameSender
        }
    }
}

/// Hydrated related message context used as input to cross-thread synthesis.
public struct RelatedThreadHydratedInput: Identifiable, Hashable, Sendable {
    public var id: String { message.id }
    public let index: Int
    public let message: MessageSummary
    public let bodyText: String
    public let reasons: [RelatedThreadReason]
    public let strength: Double
    public let detectedLanguage: TranslationTargetLanguage
    public let usedSnippetFallback: Bool

    public init(
        index: Int,
        message: MessageSummary,
        bodyText: String,
        reasons: [RelatedThreadReason],
        strength: Double,
        detectedLanguage: TranslationTargetLanguage,
        usedSnippetFallback: Bool
    ) {
        self.index = index
        self.message = message
        self.bodyText = bodyText
        self.reasons = reasons
        self.strength = strength
        self.detectedLanguage = detectedLanguage
        self.usedSnippetFallback = usedSnippetFallback
    }
}

/// Severity classification for cross-thread deltas, price/deadline shifts, and contradictions.
public enum RelatedThreadDeltaSeverity: String, Codable, Sendable, CaseIterable, Identifiable {
    case high
    case medium
    case info

    public var id: String { rawValue }

    public static func from(raw: String?) -> RelatedThreadDeltaSeverity {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "high", "critical", "major", "contradiction", "conflict", "urgent":
            return .high
        case "medium", "moderate", "warn", "warning", "shift", "change":
            return .medium
        default:
            return .info
        }
    }

    public var systemImage: String {
        switch self {
        case .high: "exclamationmark.triangle.fill"
        case .medium: "arrow.triangle.2.circlepath.circle.fill"
        case .info: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RelatedThreadsAiL10n.string("rt_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Structured cross-thread comparison showing how a term, figure, date, or decision changed.
public struct RelatedThreadDeltaItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let topic: String
    public let earlierCitationIndex: Int
    public let earlierValue: String
    public let currentValue: String
    public let severity: RelatedThreadDeltaSeverity
    public let explanation: String
    public let secondaryExplanation: String?

    enum CodingKeys: String, CodingKey {
        case id, topic, severity, explanation
        case earlierCitationIndex = "earlier_citation_index"
        case earlierValue = "earlier_value"
        case currentValue = "current_value"
        case secondaryExplanation = "secondary_explanation"
    }

    public init(
        id: String = UUID().uuidString,
        topic: String,
        earlierCitationIndex: Int,
        earlierValue: String,
        currentValue: String,
        severity: RelatedThreadDeltaSeverity,
        explanation: String,
        secondaryExplanation: String? = nil
    ) {
        self.id = id
        self.topic = topic
        self.earlierCitationIndex = earlierCitationIndex
        self.earlierValue = earlierValue
        self.currentValue = currentValue
        self.severity = severity
        self.explanation = explanation
        self.secondaryExplanation = secondaryExplanation
    }
}

/// Interactive unresolved question or commitment carried over from an earlier related thread.
public struct RelatedThreadCarryOverItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let sourceCitationIndex: Int
    public let sourceSender: String
    public let questionOrCommitment: String
    public let bilingualNote: String?
    public var isSelected: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case sourceCitationIndex = "source_citation_index"
        case sourceSender = "source_sender"
        case questionOrCommitment = "question_or_commitment"
        case bilingualNote = "bilingual_note"
        case isSelected = "is_selected"
    }

    public init(
        id: String = UUID().uuidString,
        sourceCitationIndex: Int,
        sourceSender: String,
        questionOrCommitment: String,
        bilingualNote: String? = nil,
        isSelected: Bool = true
    ) {
        self.id = id
        self.sourceCitationIndex = sourceCitationIndex
        self.sourceSender = sourceSender
        self.questionOrCommitment = questionOrCommitment
        self.bilingualNote = bilingualNote
        self.isSelected = isSelected
    }
}

/// Single chronological node combining the current email and hydrated related conversations.
public struct RelatedThreadTimelineEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let messageId: String
    public let citationIndex: Int?
    public let isCurrentMessage: Bool
    public let subject: String
    public let senderLabel: String
    public let dateTs: Int64
    public let detectedLanguage: TranslationTargetLanguage
    public var summary: String
    public var bilingualSummary: String?
    public let reasonTags: [RelatedThreadReasonTag]
    public let usedSnippetFallback: Bool

    enum CodingKeys: String, CodingKey {
        case id, subject, summary
        case messageId = "message_id"
        case citationIndex = "citation_index"
        case isCurrentMessage = "is_current_message"
        case senderLabel = "sender_label"
        case dateTs = "date_ts"
        case detectedLanguage = "detected_language"
        case bilingualSummary = "bilingual_summary"
        case reasonTags = "reason_tags"
        case usedSnippetFallback = "used_snippet_fallback"
    }

    public init(
        id: String,
        messageId: String,
        citationIndex: Int?,
        isCurrentMessage: Bool,
        subject: String,
        senderLabel: String,
        dateTs: Int64,
        detectedLanguage: TranslationTargetLanguage,
        summary: String,
        bilingualSummary: String? = nil,
        reasonTags: [RelatedThreadReasonTag] = [],
        usedSnippetFallback: Bool = false
    ) {
        self.id = id
        self.messageId = messageId
        self.citationIndex = citationIndex
        self.isCurrentMessage = isCurrentMessage
        self.subject = subject
        self.senderLabel = senderLabel
        self.dateTs = dateTs
        self.detectedLanguage = detectedLanguage
        self.summary = summary
        self.bilingualSummary = bilingualSummary
        self.reasonTags = reasonTags
        self.usedSnippetFallback = usedSnippetFallback
    }
}

/// Tone presets for composing a context-aware bilingual reply.
public enum RelatedThreadReplyTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case executive
    case diplomatic
    case direct
    case warm

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: "briefcase.fill"
        case .diplomatic: "scale.3d"
        case .direct: "bolt.fill"
        case .warm: "hand.wave.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RelatedThreadsAiL10n.string("rt_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executive:
            "Executive: Crisp, structured, decision-focused, highlighting exact figures, dates, and clear owners."
        case .diplomatic:
            "Diplomatic: Tactful, relationship-preserving, firm on factual deltas and unresolved commitments without sounding confrontational."
        case .direct:
            "Direct: Concise, bullet-friendly, zero fluff, straight to the point on open questions and delta confirmations."
        case .warm:
            "Warm: Courteous, collaborative, appreciative, while cleanly closing the loop on carry-over items."
        }
    }
}

/// Deterministic numeric, currency, percentage, date, and reference-ID verification result.
public struct RelatedThreadFactGuardResult: Codable, Sendable, Equatable {
    public let verifiedTokens: [String]
    public let missingOrChangedTokens: [String]
    public let validCitations: [Int]
    public let invalidCitations: [Int]
    public let isHealthy: Bool
    public let currencyUnitWarnings: [String]

    enum CodingKeys: String, CodingKey {
        case verifiedTokens = "verified_tokens"
        case missingOrChangedTokens = "missing_or_changed_tokens"
        case validCitations = "valid_citations"
        case invalidCitations = "invalid_citations"
        case isHealthy = "is_healthy"
        case currencyUnitWarnings = "currency_unit_warnings"
    }

    public init(
        verifiedTokens: [String],
        missingOrChangedTokens: [String],
        validCitations: [Int],
        invalidCitations: [Int],
        isHealthy: Bool,
        currencyUnitWarnings: [String] = []
    ) {
        self.verifiedTokens = verifiedTokens
        self.missingOrChangedTokens = missingOrChangedTokens
        self.validCitations = validCitations
        self.invalidCitations = invalidCitations
        self.isHealthy = isHealthy
        self.currencyUnitWarnings = currencyUnitWarnings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.verifiedTokens = try container.decode([String].self, forKey: .verifiedTokens)
        self.missingOrChangedTokens = try container.decode([String].self, forKey: .missingOrChangedTokens)
        self.validCitations = try container.decode([Int].self, forKey: .validCitations)
        self.invalidCitations = try container.decode([Int].self, forKey: .invalidCitations)
        self.isHealthy = try container.decode(Bool.self, forKey: .isHealthy)
        self.currencyUnitWarnings = try container.decodeIfPresent([String].self, forKey: .currencyUnitWarnings) ?? []
    }

    public static let empty = RelatedThreadFactGuardResult(
        verifiedTokens: [],
        missingOrChangedTokens: [],
        validCitations: [],
        invalidCitations: [],
        isHealthy: true,
        currencyUnitWarnings: []
    )
}

/// Reference metadata mapping a `[#N]` citation index to its underlying related message.
public struct RelatedThreadCitationRef: Identifiable, Codable, Sendable, Equatable {
    public var id: Int { index }
    public let index: Int
    public let messageId: String
    public let senderLabel: String
    public let subject: String
    public let dateTs: Int64

    enum CodingKeys: String, CodingKey {
        case index, subject
        case messageId = "message_id"
        case senderLabel = "sender_label"
        case dateTs = "date_ts"
    }

    public init(index: Int, messageId: String, senderLabel: String, subject: String, dateTs: Int64) {
        self.index = index
        self.messageId = messageId
        self.senderLabel = senderLabel
        self.subject = subject
        self.dateTs = dateTs
    }
}

/// Complete cross-thread bilingual synthesis, delta radar, carry-over items, and timeline report.
public struct RelatedThreadSynthesisReport: Codable, Sendable, Equatable {
    public let anchorMessageId: String
    public let targetLanguage: TranslationTargetLanguage
    public let secondaryLanguage: TranslationTargetLanguage?
    public let headline: String
    public let bilingualHeadline: String?
    public let executiveNarrative: String
    public let bilingualNarrative: String?
    public let deltas: [RelatedThreadDeltaItem]
    public var carryOverItems: [RelatedThreadCarryOverItem]
    public var timeline: [RelatedThreadTimelineEntry]
    public let citations: [RelatedThreadCitationRef]
    public let factGuard: RelatedThreadFactGuardResult
    public let sourceLanguages: [TranslationTargetLanguage]
    public let generatedAtTs: Int64
    public var fromCache: Bool
    public let isHeuristicFallback: Bool
    public let isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case headline, deltas, timeline, citations
        case anchorMessageId = "anchor_message_id"
        case targetLanguage = "target_language"
        case secondaryLanguage = "secondary_language"
        case bilingualHeadline = "bilingual_headline"
        case executiveNarrative = "executive_narrative"
        case bilingualNarrative = "bilingual_narrative"
        case carryOverItems = "carry_over_items"
        case factGuard = "fact_guard"
        case sourceLanguages = "source_languages"
        case generatedAtTs = "generated_at_ts"
        case fromCache = "from_cache"
        case isHeuristicFallback = "is_heuristic_fallback"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        anchorMessageId: String,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage?,
        headline: String,
        bilingualHeadline: String? = nil,
        executiveNarrative: String,
        bilingualNarrative: String? = nil,
        deltas: [RelatedThreadDeltaItem],
        carryOverItems: [RelatedThreadCarryOverItem],
        timeline: [RelatedThreadTimelineEntry],
        citations: [RelatedThreadCitationRef],
        factGuard: RelatedThreadFactGuardResult,
        sourceLanguages: [TranslationTargetLanguage],
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.anchorMessageId = anchorMessageId
        self.targetLanguage = targetLanguage
        self.secondaryLanguage = secondaryLanguage
        self.headline = headline
        self.bilingualHeadline = bilingualHeadline
        self.executiveNarrative = executiveNarrative
        self.bilingualNarrative = bilingualNarrative
        self.deltas = deltas
        self.carryOverItems = carryOverItems
        self.timeline = timeline
        self.citations = citations
        self.factGuard = factGuard
        self.sourceLanguages = sourceLanguages
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFallback = isDemoFallback
    }

    public func citation(for index: Int) -> RelatedThreadCitationRef? {
        citations.first { $0.index == index }
    }

    public var hasMultilingualMix: Bool {
        Set(sourceLanguages).count > 1 || sourceLanguages.contains { $0 != targetLanguage }
    }
}

/// Generated cross-thread context-aware bilingual reply draft with back-translation verification.
public struct RelatedThreadReplyDraft: Codable, Sendable, Equatable {
    public var subject: String
    public var body: String
    public var backTranslation: String
    public let targetLanguage: TranslationTargetLanguage
    public let backTranslationLanguage: TranslationTargetLanguage
    public let tone: RelatedThreadReplyTone
    public let includedCarryOverIds: [String]
    public let factGuard: RelatedThreadFactGuardResult
    public let isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case subject, body, tone
        case backTranslation = "back_translation"
        case targetLanguage = "target_language"
        case backTranslationLanguage = "back_translation_language"
        case includedCarryOverIds = "included_carry_over_ids"
        case factGuard = "fact_guard"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        subject: String,
        body: String,
        backTranslation: String,
        targetLanguage: TranslationTargetLanguage,
        backTranslationLanguage: TranslationTargetLanguage,
        tone: RelatedThreadReplyTone,
        includedCarryOverIds: [String],
        factGuard: RelatedThreadFactGuardResult,
        isDemoFallback: Bool
    ) {
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.targetLanguage = targetLanguage
        self.backTranslationLanguage = backTranslationLanguage
        self.tone = tone
        self.includedCarryOverIds = includedCarryOverIds
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
    }
}

/// 24-hour TTL SQLite KV cache envelope for cross-thread synthesis reports.
public struct RelatedThreadAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let report: RelatedThreadSynthesisReport

    enum CodingKeys: String, CodingKey {
        case cachedAtTs = "cached_at_ts"
        case report
    }

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        report: RelatedThreadSynthesisReport
    ) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}
