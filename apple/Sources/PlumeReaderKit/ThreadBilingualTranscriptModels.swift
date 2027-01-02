import Foundation
import PlumeModels

public extension Notification.Name {
    static let openThreadBilingualTranscriptStudio = Notification.Name("plume.openThreadBilingualTranscriptStudio")
}

/// Register / style tone for unifying multi-language thread transcripts.
public enum ThreadTranscriptTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case natural
    case formal
    case concise

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBilingualTranscriptL10n.string("transcript.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptInstruction: String {
        switch self {
        case .natural:
            "Natural, idiomatic, and clear executive prose preserving nuance and conversational flow."
        case .formal:
            "Formal, diplomatic, contract-ready business register suitable for legal or client escalation review."
        case .concise:
            "Ultra-concise, scannable, action-first prose keeping every figure, date, and decision intact."
        }
    }
}

/// Semantic inflection tag describing what a turn contributes to the thread trajectory.
public enum ThreadTurnShiftTag: String, Codable, Sendable, CaseIterable, Identifiable {
    case opening
    case proposal
    case counter
    case question
    case approval
    case escalation
    case update

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBilingualTranscriptL10n.string("transcript.shift.\(rawValue)", localeCode: localeCode)
    }

    public var systemImage: String {
        switch self {
        case .opening: "flag.fill"
        case .proposal: "lightbulb.fill"
        case .counter: "arrow.left.arrow.right"
        case .question: "questionmark.circle.fill"
        case .approval: "checkmark.seal.fill"
        case .escalation: "exclamationmark.triangle.fill"
        case .update: "arrow.triangle.2.circlepath"
        }
    }

    public static func parse(_ raw: String) -> ThreadTurnShiftTag {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch normalized {
        case "opening", "init", "kickoff", "start": return .opening
        case "proposal", "offer", "pitch", "suggest", "suggestion": return .proposal
        case "counter", "counter_proposal", "objection", "rebuttal", "revision": return .counter
        case "question", "clarification", "inquiry", "ask": return .question
        case "approval", "approved", "confirm", "confirmation", "agreement", "signoff": return .approval
        case "escalation", "urgent", "blocker", "risk", "warning": return .escalation
        case "update", "status", "followup", "follow_up", "info": return .update
        default: return .update
        }
    }
}

/// Bounded chronological turn input prepared from thread messages and hydrated bodies.
public struct ThreadTurnSourceInput: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let turnIndex: Int
    public let senderName: String
    public let senderAddress: String
    public let dateTs: Int64
    public let subject: String
    public let detectedLanguage: TranslationTargetLanguage
    public let originalText: String
    public let isFocusedMessage: Bool

    public init(
        id: String,
        turnIndex: Int,
        senderName: String,
        senderAddress: String,
        dateTs: Int64,
        subject: String,
        detectedLanguage: TranslationTargetLanguage,
        originalText: String,
        isFocusedMessage: Bool
    ) {
        self.id = id
        self.turnIndex = turnIndex
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.dateTs = dateTs
        self.subject = subject
        self.detectedLanguage = detectedLanguage
        self.originalText = originalText
        self.isFocusedMessage = isFocusedMessage
    }

    public var senderInitials: String {
        let source = senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? senderAddress
            : senderName
        let parts = source
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            .filter { !$0.isEmpty }
        if parts.count >= 2,
           let first = parts.first?.first,
           let second = parts.dropFirst().first?.first {
            return String([first, second]).uppercased()
        }
        return String(source.prefix(2)).uppercased()
    }
}

/// Language progression summary across chronological turns in a thread.
public struct ThreadLanguageFlowStats: Codable, Sendable, Equatable {
    public let turnLanguages: [TranslationTargetLanguage]
    public let uniqueLanguages: [TranslationTargetLanguage]
    public let turnCount: Int
    public let switchCount: Int

    public init(
        turnLanguages: [TranslationTargetLanguage],
        uniqueLanguages: [TranslationTargetLanguage],
        turnCount: Int,
        switchCount: Int
    ) {
        self.turnLanguages = turnLanguages
        self.uniqueLanguages = uniqueLanguages
        self.turnCount = turnCount
        self.switchCount = switchCount
    }

    public var isMultilingual: Bool {
        uniqueLanguages.count > 1
    }

    public static func shortTag(for language: TranslationTargetLanguage) -> String {
        switch language {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }

    public func flowChainLabel() -> String {
        let tags = turnLanguages.map { Self.shortTag(for: $0) }
        return tags.joined(separator: " → ")
    }

    public func ribbonSummary(localeCode: String) -> String {
        let chain = flowChainLabel()
        let turnsPart = ThreadBilingualTranscriptL10n.format(
            "transcript.flow.turns_count",
            localeCode: localeCode,
            Int64(turnCount)
        )
        let switchesPart = ThreadBilingualTranscriptL10n.format(
            "transcript.flow.switches_count",
            localeCode: localeCode,
            Int64(switchCount)
        )
        return "\(chain) · \(turnsPart) · \(switchesPart)"
    }
}

/// Single chronological bilingual turn produced by the thread unifier.
public struct ThreadBilingualTurnResult: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let turnIndex: Int
    public let senderName: String
    public let senderAddress: String
    public let dateTs: Int64
    public let sourceLanguage: TranslationTargetLanguage
    public let shiftTag: ThreadTurnShiftTag
    public let originalExcerpt: String
    public let translatedText: String
    public let keyTakeaway: String
    public let isFocusedMessage: Bool

    public init(
        id: String,
        turnIndex: Int,
        senderName: String,
        senderAddress: String,
        dateTs: Int64,
        sourceLanguage: TranslationTargetLanguage,
        shiftTag: ThreadTurnShiftTag,
        originalExcerpt: String,
        translatedText: String,
        keyTakeaway: String,
        isFocusedMessage: Bool
    ) {
        self.id = id
        self.turnIndex = turnIndex
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.dateTs = dateTs
        self.sourceLanguage = sourceLanguage
        self.shiftTag = shiftTag
        self.originalExcerpt = originalExcerpt
        self.translatedText = translatedText
        self.keyTakeaway = keyTakeaway
        self.isFocusedMessage = isFocusedMessage
    }

    public var senderInitials: String {
        let source = senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? senderAddress
            : senderName
        let parts = source
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            .filter { !$0.isEmpty }
        if parts.count >= 2,
           let first = parts.first?.first,
           let second = parts.dropFirst().first?.first {
            return String([first, second]).uppercased()
        }
        return String(source.prefix(2)).uppercased()
    }
}

/// Executive cross-language convergence brief for the entire thread.
public struct ThreadConvergenceBrief: Codable, Sendable, Equatable {
    public let headline: String
    public let executiveSummary: String
    public let agreedPoints: [String]
    public let unresolvedQuestions: [String]

    public init(
        headline: String,
        executiveSummary: String,
        agreedPoints: [String],
        unresolvedQuestions: [String]
    ) {
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.agreedPoints = agreedPoints
        self.unresolvedQuestions = unresolvedQuestions
    }
}

/// Provenance of a unified thread transcript result.
public enum ThreadTranscriptOrigin: String, Codable, Sendable, Equatable {
    case liveAi
    case localFallback
    case demo
}

/// Complete unified bilingual transcript & convergence brief for a thread.
public struct ThreadBilingualTranscriptResult: Codable, Sendable, Equatable {
    public let threadId: String
    public let focusedMessageId: String
    public let subject: String
    public let targetLanguage: TranslationTargetLanguage
    public let tone: ThreadTranscriptTone
    public let origin: ThreadTranscriptOrigin
    public let glossaryAppliedCount: Int
    public let glossaryTermsUsed: [String]
    public let flowStats: ThreadLanguageFlowStats
    public let convergenceBrief: ThreadConvergenceBrief
    public let turns: [ThreadBilingualTurnResult]
    public let generatedAtTs: Int64

    public init(
        threadId: String,
        focusedMessageId: String,
        subject: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ThreadTranscriptTone,
        origin: ThreadTranscriptOrigin,
        glossaryAppliedCount: Int,
        glossaryTermsUsed: [String],
        flowStats: ThreadLanguageFlowStats,
        convergenceBrief: ThreadConvergenceBrief,
        turns: [ThreadBilingualTurnResult],
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.threadId = threadId
        self.focusedMessageId = focusedMessageId
        self.subject = subject
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.origin = origin
        self.glossaryAppliedCount = glossaryAppliedCount
        self.glossaryTermsUsed = glossaryTermsUsed
        self.flowStats = flowStats
        self.convergenceBrief = convergenceBrief
        self.turns = turns
        self.generatedAtTs = generatedAtTs
    }
}

/// Loading / display state for the Thread Bilingual Transcript Studio sheet.
public enum ThreadBilingualTranscriptState: Sendable, Equatable {
    case idle
    case loading
    case loaded(ThreadBilingualTranscriptResult)
    case error(String)

    public var result: ThreadBilingualTranscriptResult? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    public var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    public var errorMessage: String? {
        if case .error(let msg) = self { return msg }
        return nil
    }
}
