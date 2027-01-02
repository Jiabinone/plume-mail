import Foundation
import PlumeModels

/// Triage urgency bucket assigned by the AI Focus Catch-Up analyzer.
public enum FocusAiTriageBucket: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case interruptNow = "interrupt_now"
    case replyLater = "reply_later"
    case safeArchive = "safe_archive"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .interruptNow: return "bolt.fill"
        case .replyLater: return "arrowshape.turn.up.left.fill"
        case .safeArchive: return "archivebox.fill"
        }
    }

    public var defaultAction: FocusAiRecommendedAction {
        switch self {
        case .interruptNow: return .openNow
        case .replyLater: return .snooze1h
        case .safeArchive: return .archive
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FocusCatchUpAiL10n.string("catchup_ai.bucket.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        FocusCatchUpAiL10n.string("catchup_ai.bucket.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Actionable release operation recommended for a held notification.
public enum FocusAiRecommendedAction: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case openNow = "open_now"
    case markRead = "mark_read"
    case archive = "archive"
    case snooze1h = "snooze_1h"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .openNow: return "arrow.up.right"
        case .markRead: return "envelope.open"
        case .archive: return "archivebox"
        case .snooze1h: return "clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FocusCatchUpAiL10n.string("catchup_ai.action.\(rawValue)", localeCode: localeCode)
    }
}

/// Communication intent for a Return-to-Desk cross-language acknowledgment reply.
public enum FocusAiReplyIntent: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case acknowledgeWithEta = "acknowledge_with_eta"
    case quickHandoff = "quick_handoff"
    case politeDefer = "polite_defer"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .acknowledgeWithEta: return "clock.badge.checkmark"
        case .quickHandoff: return "arrow.triangle.branch"
        case .politeDefer: return "calendar.badge.clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FocusCatchUpAiL10n.string("catchup_ai.reply.intent.\(rawValue)", localeCode: localeCode)
    }
}

/// Register / tone for Return-to-Desk quick replies.
public enum FocusAiReplyTone: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case concise = "concise"
    case warm = "warm"
    case formal = "formal"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        FocusCatchUpAiL10n.string("catchup_ai.reply.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Per-item AI assessment bound to a `HeldNotificationRecord.id`.
public struct FocusAiItemAssessment: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let bucket: FocusAiTriageBucket
    public let urgencyScore: Int
    public let detectedLanguage: String
    public let bilingualSubjectGloss: String?
    public let rationale: String
    public let recommendedAction: FocusAiRecommendedAction
    public let suggestedEtaHint: String?

    enum CodingKeys: String, CodingKey {
        case id
        case bucket
        case urgencyScore = "urgency_score"
        case detectedLanguage = "detected_language"
        case bilingualSubjectGloss = "bilingual_subject_gloss"
        case rationale
        case recommendedAction = "recommended_action"
        case suggestedEtaHint = "suggested_eta_hint"
    }

    public init(
        id: String,
        bucket: FocusAiTriageBucket,
        urgencyScore: Int,
        detectedLanguage: String,
        bilingualSubjectGloss: String? = nil,
        rationale: String,
        recommendedAction: FocusAiRecommendedAction,
        suggestedEtaHint: String? = nil
    ) {
        self.id = id
        self.bucket = bucket
        self.urgencyScore = min(100, max(0, urgencyScore))
        self.detectedLanguage = detectedLanguage
        self.bilingualSubjectGloss = bilingualSubjectGloss
        self.rationale = rationale
        self.recommendedAction = recommendedAction
        self.suggestedEtaHint = suggestedEtaHint
    }
}

/// Holistic bilingual catch-up briefing across all notifications held during Focus Mode.
public struct FocusAiCatchUpBrief: Codable, Equatable, Sendable {
    public let headline: String
    public let executiveSummary: String
    public let targetLanguage: TranslationTargetLanguage
    public let assessments: [FocusAiItemAssessment]
    public let glossaryAppliedCount: Int
    public let isHeuristicFallback: Bool
    public let isDemo: Bool
    public let generatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case headline
        case executiveSummary = "executive_summary"
        case targetLanguage = "target_language"
        case assessments
        case glossaryAppliedCount = "glossary_applied_count"
        case isHeuristicFallback = "is_heuristic_fallback"
        case isDemo = "is_demo"
        case generatedAtTs = "generated_at_ts"
    }

    public init(
        headline: String,
        executiveSummary: String,
        targetLanguage: TranslationTargetLanguage,
        assessments: [FocusAiItemAssessment],
        glossaryAppliedCount: Int = 0,
        isHeuristicFallback: Bool = false,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.targetLanguage = targetLanguage
        self.assessments = assessments
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }

    public func assessment(for itemId: String) -> FocusAiItemAssessment? {
        assessments.first { $0.id == itemId }
    }

    public func count(for bucket: FocusAiTriageBucket) -> Int {
        assessments.filter { $0.bucket == bucket }.count
    }
}

/// Deterministic fact-preservation check ensuring dates, amounts, IDs, and ETAs remain intact.
public struct FocusAiFactGuardResult: Codable, Equatable, Sendable {
    public let checkedTokens: [String]
    public let preservedTokens: [String]
    public let missingTokens: [String]
    public let isClean: Bool

    enum CodingKeys: String, CodingKey {
        case checkedTokens = "checked_tokens"
        case preservedTokens = "preserved_tokens"
        case missingTokens = "missing_tokens"
        case isClean = "is_clean"
    }

    public init(
        checkedTokens: [String],
        preservedTokens: [String],
        missingTokens: [String],
        isClean: Bool
    ) {
        self.checkedTokens = checkedTokens
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.isClean = isClean
    }
}

/// Generated cross-language Return-to-Desk quick reply with mother-tongue back-translation and Fact Guard.
public struct FocusAiReturnReplyDraft: Codable, Equatable, Sendable {
    public let messageId: String
    public let recipientEmail: String
    public let recipientName: String
    public let intent: FocusAiReplyIntent
    public let tone: FocusAiReplyTone
    public let targetLanguage: TranslationTargetLanguage
    public let subject: String
    public let body: String
    public let backTranslationSubject: String?
    public let backTranslationBody: String?
    public let factGuard: FocusAiFactGuardResult
    public let isDemo: Bool
    public let generatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case recipientEmail = "recipient_email"
        case recipientName = "recipient_name"
        case intent
        case tone
        case targetLanguage = "target_language"
        case subject
        case body
        case backTranslationSubject = "back_translation_subject"
        case backTranslationBody = "back_translation_body"
        case factGuard = "fact_guard"
        case isDemo = "is_demo"
        case generatedAtTs = "generated_at_ts"
    }

    public init(
        messageId: String,
        recipientEmail: String,
        recipientName: String,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        factGuard: FocusAiFactGuardResult,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.messageId = messageId
        self.recipientEmail = recipientEmail
        self.recipientName = recipientName
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// Persistent SQLite KV cache envelope with 1-hour TTL for Focus Catch-Up briefings.
public struct FocusAiCacheEnvelope: Codable, Equatable, Sendable {
    public static let ttlSeconds: Int64 = 3600

    public let brief: FocusAiCatchUpBrief
    public let cachedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case brief
        case cachedAtTs = "cached_at_ts"
    }

    public init(brief: FocusAiCatchUpBrief, cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970)) {
        self.brief = brief
        self.cachedAtTs = cachedAtTs
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        nowTs - cachedAtTs > Self.ttlSeconds
    }
}
