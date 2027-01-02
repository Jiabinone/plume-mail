import Foundation
import PlumeModels

/// Consensus confidence classification for a semantically extracted thread decision.
public enum ThreadAiConsensusStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case confirmed
    case tentative
    case contested

    public static func from(raw: String?) -> ThreadAiConsensusStatus {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "confirmed", "agreed", "approved", "final", "finalized", "settled":
            return .confirmed
        case "contested", "disputed", "conflict", "blocked", "rejected":
            return .contested
        default:
            return .tentative
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBriefAiL10n.string("tb_ai.consensus.\(rawValue)", localeCode: localeCode)
    }
}

/// Semantically extracted decision with optional bilingual gloss and source message anchor.
public struct ThreadAiDecisionItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let summary: String
    public let bilingualGloss: String?
    public let owner: String?
    public let status: ThreadAiConsensusStatus
    public let sourceMessageId: String?
    public let sourceSenderName: String?

    enum CodingKeys: String, CodingKey {
        case id, summary, owner, status
        case bilingualGloss = "bilingual_gloss"
        case sourceMessageId = "source_message_id"
        case sourceSenderName = "source_sender_name"
    }

    public init(
        id: String = UUID().uuidString,
        summary: String,
        bilingualGloss: String? = nil,
        owner: String? = nil,
        status: ThreadAiConsensusStatus = .confirmed,
        sourceMessageId: String? = nil,
        sourceSenderName: String? = nil
    ) {
        self.id = id
        self.summary = summary
        self.bilingualGloss = bilingualGloss
        self.owner = owner
        self.status = status
        self.sourceMessageId = sourceMessageId
        self.sourceSenderName = sourceSenderName
    }
}

/// Resolution classification for cross-language Q&A open loops.
public enum ThreadAiOpenLoopStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case blockingOpen = "blocking_open"
    case resolvedCrossLingually = "resolved_cross_lingually"
    case needsClarification = "needs_clarification"

    public static func from(raw: String?) -> ThreadAiOpenLoopStatus {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "resolved_cross_lingually", "resolved", "answered", "closed", "addressed":
            return .resolvedCrossLingually
        case "needs_clarification", "clarify", "ambiguous", "partial":
            return .needsClarification
        default:
            return .blockingOpen
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBriefAiL10n.string("tb_ai.openloop.\(rawValue)", localeCode: localeCode)
    }
}

/// Question or open loop tracked across languages in the conversation.
public struct ThreadAiOpenLoopItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let question: String
    public let bilingualGloss: String?
    public let askedBy: String
    public let ownerToAnswer: String?
    public let status: ThreadAiOpenLoopStatus
    public let resolutionSummary: String?
    public let sourceMessageId: String?

    enum CodingKeys: String, CodingKey {
        case id, question, status
        case bilingualGloss = "bilingual_gloss"
        case askedBy = "asked_by"
        case ownerToAnswer = "owner_to_answer"
        case resolutionSummary = "resolution_summary"
        case sourceMessageId = "source_message_id"
    }

    public init(
        id: String = UUID().uuidString,
        question: String,
        bilingualGloss: String? = nil,
        askedBy: String,
        ownerToAnswer: String? = nil,
        status: ThreadAiOpenLoopStatus = .blockingOpen,
        resolutionSummary: String? = nil,
        sourceMessageId: String? = nil
    ) {
        self.id = id
        self.question = question
        self.bilingualGloss = bilingualGloss
        self.askedBy = askedBy
        self.ownerToAnswer = ownerToAnswer
        self.status = status
        self.resolutionSummary = resolutionSummary
        self.sourceMessageId = sourceMessageId
    }
}

/// Concrete deliverable, date, or monetary commitment identified in the thread.
public struct ThreadAiCommitmentItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let description: String
    public let bilingualGloss: String?
    public let dueDateText: String?
    public let amountText: String?
    public let owner: String?
    public let sourceMessageId: String?

    enum CodingKeys: String, CodingKey {
        case id, description, owner
        case bilingualGloss = "bilingual_gloss"
        case dueDateText = "due_date_text"
        case amountText = "amount_text"
        case sourceMessageId = "source_message_id"
    }

    public init(
        id: String = UUID().uuidString,
        description: String,
        bilingualGloss: String? = nil,
        dueDateText: String? = nil,
        amountText: String? = nil,
        owner: String? = nil,
        sourceMessageId: String? = nil
    ) {
        self.id = id
        self.description = description
        self.bilingualGloss = bilingualGloss
        self.dueDateText = dueDateText
        self.amountText = amountText
        self.owner = owner
        self.sourceMessageId = sourceMessageId
    }
}

/// Full structured AI bilingual synthesis report for a thread conversation.
public struct ThreadAiSynthesisReport: Codable, Sendable, Equatable {
    public let headline: String
    public let executiveTldr: String
    public let bilingualTldr: String?
    public let detectedLanguages: [String]
    public let targetLanguage: TranslationTargetLanguage
    public let decisions: [ThreadAiDecisionItem]
    public let openLoops: [ThreadAiOpenLoopItem]
    public let commitments: [ThreadAiCommitmentItem]
    public let glossaryAppliedCount: Int
    public let isHeuristicFallback: Bool
    public let isDemo: Bool
    public let generatedAtTs: Int64
    public var fromCache: Bool

    public var blockingOpenLoopsCount: Int {
        openLoops.filter { $0.status != .resolvedCrossLingually }.count
    }

    public var resolvedCrossLinguallyCount: Int {
        openLoops.filter { $0.status == .resolvedCrossLingually }.count
    }

    public var confirmedDecisionsCount: Int {
        decisions.filter { $0.status == .confirmed }.count
    }

    public init(
        headline: String,
        executiveTldr: String,
        bilingualTldr: String? = nil,
        detectedLanguages: [String],
        targetLanguage: TranslationTargetLanguage,
        decisions: [ThreadAiDecisionItem],
        openLoops: [ThreadAiOpenLoopItem],
        commitments: [ThreadAiCommitmentItem],
        glossaryAppliedCount: Int = 0,
        isHeuristicFallback: Bool = false,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        fromCache: Bool = false
    ) {
        self.headline = headline
        self.executiveTldr = executiveTldr
        self.bilingualTldr = bilingualTldr
        self.detectedLanguages = detectedLanguages
        self.targetLanguage = targetLanguage
        self.decisions = decisions
        self.openLoops = openLoops
        self.commitments = commitments
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
    }
}

/// Reply intent presets for the Alignment & Follow-Up Reply Studio.
public enum ThreadAiAlignmentIntent: String, Codable, Sendable, CaseIterable, Identifiable {
    case alignmentRecap = "alignment_recap"
    case chaseOpenLoops = "chase_open_loops"
    case dualLanguageUpdate = "dual_language_update"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .alignmentRecap: "checkmark.seal.fill"
        case .chaseOpenLoops: "bell.badge.fill"
        case .dualLanguageUpdate: "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBriefAiL10n.string("tb_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ThreadBriefAiL10n.string("tb_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .alignmentRecap:
            "Alignment Recap: Summarize the selected confirmed/tentative decisions, name clear owners, lock deadlines/amounts, and request final sign-off."
        case .chaseOpenLoops:
            "Chase Open Loops: Politely and crisply follow up ONLY on the selected unresolved/blocking open questions, tagging each responsible party and requesting a concrete answer by a clear cutoff."
        case .dualLanguageUpdate:
            "Dual-Language Executive Update: Produce a clean two-section bilingual email body (first in the target language, separated by a horizontal divider `---`, followed by a parallel reference version in the UI/counterpart language) so international stakeholders can read either version immediately."
        }
    }
}

/// Tone presets for the Alignment & Follow-Up Reply Studio.
public enum ThreadAiAlignmentTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveConcise = "executive_concise"
    case collaborativeWarm = "collaborative_warm"
    case formalBoard = "formal_board"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBriefAiL10n.string("tb_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executiveConcise:
            "Executive Concise: Crisp bullet structure, zero fluff, high signal-to-noise ratio."
        case .collaborativeWarm:
            "Collaborative Warm: Appreciative, constructive, partnership-oriented phrasing."
        case .formalBoard:
            "Formal Board / Audit: Authoritative, precise governance language suitable for executive record."
        }
    }
}

/// Deterministic fact preservation check verifying dates, amounts, and key identifiers.
public struct ThreadAiFactGuardResult: Codable, Sendable, Equatable {
    public let checkedFacts: [String]
    public let preservedFacts: [String]
    public let missingFacts: [String]
    public let isClean: Bool

    public static let empty = ThreadAiFactGuardResult(
        checkedFacts: [],
        preservedFacts: [],
        missingFacts: [],
        isClean: true
    )

    public init(
        checkedFacts: [String],
        preservedFacts: [String],
        missingFacts: [String],
        isClean: Bool
    ) {
        self.checkedFacts = checkedFacts
        self.preservedFacts = preservedFacts
        self.missingFacts = missingFacts
        self.isClean = isClean
    }
}

/// Generated cross-language alignment or follow-up reply draft with back-translation & fact guard.
public struct ThreadAiAlignmentDraft: Codable, Sendable, Equatable {
    public let intent: ThreadAiAlignmentIntent
    public let tone: ThreadAiAlignmentTone
    public let targetLanguage: TranslationTargetLanguage
    public let replyAll: Bool
    public var subject: String
    public var body: String
    public let backTranslationSubject: String?
    public let backTranslationBody: String?
    public let factGuard: ThreadAiFactGuardResult
    public let isDemo: Bool
    public let generatedAtTs: Int64

    public init(
        intent: ThreadAiAlignmentIntent,
        tone: ThreadAiAlignmentTone,
        targetLanguage: TranslationTargetLanguage,
        replyAll: Bool,
        subject: String,
        body: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        factGuard: ThreadAiFactGuardResult = .empty,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.replyAll = replyAll
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// SQLite KV cache envelope for persisted thread synthesis reports (6h TTL).
public struct ThreadAiSynthesisCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let report: ThreadAiSynthesisReport

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        report: ThreadAiSynthesisReport
    ) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}
