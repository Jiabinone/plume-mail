import Foundation
import PlumeModels

/// Output style for Attachment AI live streaming Q&A.
public enum AttachmentQaAnswerMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case bilingualCited
    case targetOnly

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .bilingualCited: "att_stream_qa.mode.bilingual_cited"
        case .targetOnly: "att_stream_qa.mode.target_only"
        }
    }

    public var systemImage: String {
        switch self {
        case .bilingualCited: "text.book.closed"
        case .targetOnly: "text.alignleft"
        }
    }
}

/// Candidate proper noun / domain term mined from an attachment for 1-click SQLite glossary locking.
public struct AttachmentMinedGlossaryCandidate: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public var sourceTerm: String
    public var targetTerm: String
    public var preserveOriginal: Bool
    public var domain: String
    public var note: String
    public var isLockedToGlossary: Bool

    public var normalizedKey: String {
        sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public init(
        id: String = UUID().uuidString,
        sourceTerm: String,
        targetTerm: String = "",
        preserveOriginal: Bool = false,
        domain: String = "general",
        note: String = "",
        isLockedToGlossary: Bool = false
    ) {
        self.id = id
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.domain = domain
        self.note = note
        self.isLockedToGlossary = isLockedToGlossary
    }
}

/// Automatic numeric/currency/date cross-check status against the extracted attachment source text.
public enum AttachmentFactCheckStatus: Codable, Sendable, Equatable, Hashable {
    case verified(matchedCount: Int)
    case unverifiedTokens([String])
    case noNumericClaims

    public var matchedCount: Int {
        switch self {
        case .verified(let count): count
        case .unverifiedTokens, .noNumericClaims: 0
        }
    }

    public var unverifiedList: [String] {
        switch self {
        case .unverifiedTokens(let tokens): tokens
        case .verified, .noNumericClaims: []
        }
    }

    public var isClean: Bool {
        switch self {
        case .verified, .noNumericClaims: true
        case .unverifiedTokens: false
        }
    }
}

/// Presentation badge wrapper for `AttachmentFactCheckStatus`.
public struct AttachmentFactCheckBadge: Sendable, Equatable, Hashable {
    public let status: AttachmentFactCheckStatus

    public init(status: AttachmentFactCheckStatus) {
        self.status = status
    }
}

/// Live or settled telemetry snapshot for a streaming attachment Q&A turn.
public struct AttachmentStreamingQaTelemetry: Codable, Sendable, Equatable, Hashable {
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var glossaryInjectedCount: Int
    public var isStreaming: Bool
    public var isReasoningActive: Bool
    public var isDemo: Bool
    public var wasCanceled: Bool

    public init(
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        glossaryInjectedCount: Int = 0,
        isStreaming: Bool = false,
        isReasoningActive: Bool = false,
        isDemo: Bool = false,
        wasCanceled: Bool = false
    ) {
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isStreaming = isStreaming
        self.isReasoningActive = isReasoningActive
        self.isDemo = isDemo
        self.wasCanceled = wasCanceled
    }
}

/// Smart follow-up chip tailored to attachment category and extracted content.
public struct AttachmentQaQuickPrompt: Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let prompt: String
    public let systemImage: String

    public init(
        id: String,
        title: String,
        prompt: String,
        systemImage: String
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.systemImage = systemImage
    }
}

/// Complete settled Q&A turn with reasoning trace, bilingual quotes, fact check, and mined terms.
public struct AttachmentStreamingQaTurn: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let question: String
    public let answer: String
    public let reasoningTrace: String
    public let verbatimQuote: String?
    public let translatedQuote: String?
    public let sectionHint: String?
    public let answerMode: AttachmentQaAnswerMode
    public let factCheck: AttachmentFactCheckStatus
    public var minedTerms: [AttachmentMinedGlossaryCandidate]
    public let ttftMs: Int?
    public let elapsedMs: Int
    public let charsPerSecond: Double
    public let glossaryInjectedCount: Int
    public let wasCanceled: Bool
    public let isDemo: Bool
    public let createdAtTs: Int64

    public init(
        id: String = UUID().uuidString,
        question: String,
        answer: String,
        reasoningTrace: String = "",
        verbatimQuote: String? = nil,
        translatedQuote: String? = nil,
        sectionHint: String? = nil,
        answerMode: AttachmentQaAnswerMode = .bilingualCited,
        factCheck: AttachmentFactCheckStatus = .noNumericClaims,
        minedTerms: [AttachmentMinedGlossaryCandidate] = [],
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        glossaryInjectedCount: Int = 0,
        wasCanceled: Bool = false,
        isDemo: Bool = false,
        createdAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.reasoningTrace = reasoningTrace
        self.verbatimQuote = verbatimQuote
        self.translatedQuote = translatedQuote
        self.sectionHint = sectionHint
        self.answerMode = answerMode
        self.factCheck = factCheck
        self.minedTerms = minedTerms
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.wasCanceled = wasCanceled
        self.isDemo = isDemo
        self.createdAtTs = createdAtTs
    }
}
