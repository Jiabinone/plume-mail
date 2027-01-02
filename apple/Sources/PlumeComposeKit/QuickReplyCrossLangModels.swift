import Foundation
import PlumeModels

/// Tone register for inline quick-reply cross-language AI generation.
public enum QuickReplyAiTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case concise = "concise"
    case warm = "warm"
    case formal = "formal"
    case executive = "executive"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .concise: return "bolt.fill"
        case .warm: return "face.smiling"
        case .formal: return "building.columns"
        case .executive: return "sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        QuickReplyCrossLangL10n.string("quick_reply.ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        QuickReplyCrossLangL10n.string("quick_reply.ai.tone.\(rawValue).sub", localeCode: localeCode)
    }

    public var aiDirective: String {
        switch self {
        case .concise:
            return "Concise & crisp business reply: 2–4 short sentences, clear outcome, zero fluff."
        case .warm:
            return "Warm, friendly & courteous business reply: approachable phrasing while staying brief."
        case .formal:
            return "Formal business reply: polished, respectful etiquette, appropriate salutation and sign-off."
        case .executive:
            return "Executive-direct reply: decisive, high-clarity summary of commitment and next step in minimal words."
        }
    }
}

/// One-tap AI intent presets surfaced when the quick-reply input is empty.
public enum QuickReplyAiIntentPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case confirmAccept = "confirm_accept"
    case politeDecline = "polite_decline"
    case askDetails = "ask_details"
    case proposeNextStep = "propose_next_step"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .confirmAccept: return "checkmark.circle.fill"
        case .politeDecline: return "hand.raised.fill"
        case .askDetails: return "questionmark.circle.fill"
        case .proposeNextStep: return "arrow.right.circle.fill"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        QuickReplyCrossLangL10n.string("quick_reply.ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedHelp(localeCode: String) -> String {
        QuickReplyCrossLangL10n.string("quick_reply.ai.intent.\(rawValue).help", localeCode: localeCode)
    }

    public var aiGoalDirective: String {
        switch self {
        case .confirmAccept:
            return "Acknowledge receipt, clearly confirm agreement with the sender's proposal/request, and express readiness to proceed."
        case .politeDecline:
            return "Politely and tactfully decline or defer the sender's request while keeping goodwill and offering a brief, constructive reason or alternative."
        case .askDetails:
            return "Thank the sender and ask 1–2 specific, constructive clarifying questions needed before committing."
        case .proposeNextStep:
            return "Acknowledge the message and propose a concrete next step or follow-up slot to keep momentum moving."
        }
    }
}

/// Local factual integrity check comparing tokens in the author's native note against the generated reply.
public struct QuickReplyFactCheckResult: Sendable, Equatable {
    public let sourceTokens: [String]
    public let missingTokens: [String]

    public var isConsistent: Bool {
        missingTokens.isEmpty
    }

    public var hasSourceFacts: Bool {
        !sourceTokens.isEmpty
    }

    public init(sourceTokens: [String] = [], missingTokens: [String] = []) {
        self.sourceTokens = sourceTokens
        self.missingTokens = missingTokens
    }
}

/// Completed cross-language AI quick-reply generation and back-translation verification payload.
public struct QuickReplyCrossLangResult: Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let senderLanguage: TranslationTargetLanguage
    public let matchesSenderLanguage: Bool
    public let tone: QuickReplyAiTone
    public let generatedBody: String
    public let backTranslatedBody: String?
    public let backTranslationLanguage: TranslationTargetLanguage
    public let factCheck: QuickReplyFactCheckResult
    public let isDemo: Bool
    public let originalNoteSnapshot: String
    public let intentPreset: QuickReplyAiIntentPreset?
    public let wasTranslateOnly: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        senderLanguage: TranslationTargetLanguage,
        matchesSenderLanguage: Bool,
        tone: QuickReplyAiTone,
        generatedBody: String,
        backTranslatedBody: String?,
        backTranslationLanguage: TranslationTargetLanguage,
        factCheck: QuickReplyFactCheckResult,
        isDemo: Bool,
        originalNoteSnapshot: String,
        intentPreset: QuickReplyAiIntentPreset? = nil,
        wasTranslateOnly: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.senderLanguage = senderLanguage
        self.matchesSenderLanguage = matchesSenderLanguage
        self.tone = tone
        self.generatedBody = generatedBody
        self.backTranslatedBody = backTranslatedBody
        self.backTranslationLanguage = backTranslationLanguage
        self.factCheck = factCheck
        self.isDemo = isDemo
        self.originalNoteSnapshot = originalNoteSnapshot
        self.intentPreset = intentPreset
        self.wasTranslateOnly = wasTranslateOnly
    }
}

/// UI orchestration state for `QuickReplyBarView` cross-language AI assistant.
public struct QuickReplyCrossLangState: Sendable, Equatable {
    public var detectedSenderLanguage: TranslationTargetLanguage
    public var selectedTargetLanguage: TranslationTargetLanguage
    public var selectedTone: QuickReplyAiTone
    public var isGenerating: Bool
    public var isStreaming: Bool
    public var activeStreamId: String?
    public var isBackTranslating: Bool
    public var isBackTranslationCollapsed: Bool
    public var errorMessage: String?
    public var backTranslationError: String?
    public var lastResult: QuickReplyCrossLangResult?
    public var originalNoteSnapshot: String?
    public var lastIntentPreset: QuickReplyAiIntentPreset?
    public var lastWasTranslateOnly: Bool
    public var activeRequestToken: UUID?

    public var matchesSenderLanguage: Bool {
        selectedTargetLanguage == detectedSenderLanguage
    }

    public init(
        detectedSenderLanguage: TranslationTargetLanguage = .en,
        selectedTargetLanguage: TranslationTargetLanguage = .en,
        selectedTone: QuickReplyAiTone = .concise,
        isGenerating: Bool = false,
        isStreaming: Bool = false,
        activeStreamId: String? = nil,
        isBackTranslating: Bool = false,
        isBackTranslationCollapsed: Bool = false,
        errorMessage: String? = nil,
        backTranslationError: String? = nil,
        lastResult: QuickReplyCrossLangResult? = nil,
        originalNoteSnapshot: String? = nil,
        lastIntentPreset: QuickReplyAiIntentPreset? = nil,
        lastWasTranslateOnly: Bool = false,
        activeRequestToken: UUID? = nil
    ) {
        self.detectedSenderLanguage = detectedSenderLanguage
        self.selectedTargetLanguage = selectedTargetLanguage
        self.selectedTone = selectedTone
        self.isGenerating = isGenerating
        self.isStreaming = isStreaming
        self.activeStreamId = activeStreamId
        self.isBackTranslating = isBackTranslating
        self.isBackTranslationCollapsed = isBackTranslationCollapsed
        self.errorMessage = errorMessage
        self.backTranslationError = backTranslationError
        self.lastResult = lastResult
        self.originalNoteSnapshot = originalNoteSnapshot
        self.lastIntentPreset = lastIntentPreset
        self.lastWasTranslateOnly = lastWasTranslateOnly
        self.activeRequestToken = activeRequestToken
    }

    public mutating func reset(forDetectedSenderLanguage senderLanguage: TranslationTargetLanguage) {
        detectedSenderLanguage = senderLanguage
        selectedTargetLanguage = senderLanguage
        isGenerating = false
        isStreaming = false
        activeStreamId = nil
        isBackTranslating = false
        isBackTranslationCollapsed = false
        errorMessage = nil
        backTranslationError = nil
        lastResult = nil
        originalNoteSnapshot = nil
        lastIntentPreset = nil
        lastWasTranslateOnly = false
        activeRequestToken = nil
    }
}
