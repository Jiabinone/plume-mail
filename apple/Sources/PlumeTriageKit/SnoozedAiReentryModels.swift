import Foundation
import PlumeModels

/// Wake-up timing verdict assigned by the AI Snoozed Queue Wake-Up Strategist.
public enum SnoozedWakeVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case wakeEarly = "wake_early"
    case onTrack = "on_track"
    case safeToDefer = "safe_to_defer"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .wakeEarly: "exclamationmark.triangle.fill"
        case .onTrack: "checkmark.circle.fill"
        case .safeToDefer: "clock.arrow.circlepath"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SnoozedAiReentryL10n.string("snoozed_ai.verdict.\(rawValue)", localeCode: localeCode)
    }
}

/// Cross-language re-entry intent for restarting a snoozed conversation.
public enum SnoozedReentryIntent: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case pickBackUp = "pick_back_up"
    case confirmDeliverable = "confirm_deliverable"
    case politeExtension = "polite_extension"
    case closeLoop = "close_loop"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .pickBackUp: "arrow.uturn.forward.circle"
        case .confirmDeliverable: "checkmark.seal"
        case .politeExtension: "calendar.badge.clock"
        case .closeLoop: "tray.and.arrow.down"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SnoozedAiReentryL10n.string("snoozed_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .pickBackUp:
            "Warmly resume the paused thread, reference the core topic, and propose a crisp next action."
        case .confirmDeliverable:
            "Confirm completion or readiness of the promised deliverable, preserving exact numbers, dates, and IDs."
        case .politeExtension:
            "Politely request a short, concrete extension while reassuring accountability and proposing a specific new date."
        case .closeLoop:
            "Gracefully close the loop, confirm final status or thank the sender, and invite follow-up only if needed."
        }
    }
}

/// Cultural tone register for cross-language re-entry replies.
public enum SnoozedReentryTone: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case executive = "executive"
    case warm = "warm"
    case diplomatic = "diplomatic"

    public var id: String { rawValue }

    /// Tone string forwarded to `PlumeAPIClient.aiTranslateText(..., tone:)`.
    public var aiTranslationTone: String {
        switch self {
        case .executive: "formal"
        case .warm: "friendly"
        case .diplomatic: "diplomatic"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SnoozedAiReentryL10n.string("snoozed_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Per-message snooze-drift and wake-timing audit produced for the Snoozed queue.
public struct SnoozedAiAuditItem: Identifiable, Codable, Sendable, Equatable {
    public var id: String { messageId }
    public let messageId: String
    public let subject: String
    public let senderDisplay: String
    public let senderAddress: String
    public let detectedLanguage: String
    public let currentWakeTs: Int64
    public let suggestedWakeTs: Int64
    public let verdict: SnoozedWakeVerdict
    public let embeddedDeadlineLabel: String?
    public let rationaleSource: String
    public let rationaleTranslated: String
    public let confidenceScore: Double

    public init(
        messageId: String,
        subject: String,
        senderDisplay: String,
        senderAddress: String,
        detectedLanguage: String,
        currentWakeTs: Int64,
        suggestedWakeTs: Int64,
        verdict: SnoozedWakeVerdict,
        embeddedDeadlineLabel: String?,
        rationaleSource: String,
        rationaleTranslated: String,
        confidenceScore: Double
    ) {
        self.messageId = messageId
        self.subject = subject
        self.senderDisplay = senderDisplay
        self.senderAddress = senderAddress
        self.detectedLanguage = detectedLanguage
        self.currentWakeTs = currentWakeTs
        self.suggestedWakeTs = suggestedWakeTs
        self.verdict = verdict
        self.embeddedDeadlineLabel = embeddedDeadlineLabel
        self.rationaleSource = rationaleSource
        self.rationaleTranslated = rationaleTranslated
        self.confidenceScore = confidenceScore
    }

    public var hasSuggestedWakeShift: Bool {
        abs(suggestedWakeTs - currentWakeTs) >= 1_800
    }
}

/// Aggregated queue audit returned for all currently snoozed messages.
public struct SnoozedAiQueueAuditResult: Codable, Sendable, Equatable {
    public let items: [SnoozedAiAuditItem]
    public let executiveSummarySource: String
    public let executiveSummaryTranslated: String
    public let driftRiskCount: Int
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public let glossaryAppliedCount: Int
    public let generatedAt: Date

    public init(
        items: [SnoozedAiAuditItem],
        executiveSummarySource: String,
        executiveSummaryTranslated: String,
        driftRiskCount: Int,
        usedLiveAi: Bool,
        isDemo: Bool = false,
        glossaryAppliedCount: Int = 0,
        generatedAt: Date = Date()
    ) {
        self.items = items
        self.executiveSummarySource = executiveSummarySource
        self.executiveSummaryTranslated = executiveSummaryTranslated
        self.driftRiskCount = driftRiskCount
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.glossaryAppliedCount = glossaryAppliedCount
        self.generatedAt = generatedAt
    }

    public func count(for verdict: SnoozedWakeVerdict) -> Int {
        items.filter { $0.verdict == verdict }.count
    }
}

/// Deterministic Fact Guard verification ensuring numbers, currencies, dates, and IDs survive translation.
public struct SnoozedAiFactGuardReport: Codable, Sendable, Equatable {
    public let checkedCount: Int
    public let preservedCount: Int
    public let missingTokens: [String]
    public let isClean: Bool

    public init(
        checkedCount: Int,
        preservedCount: Int,
        missingTokens: [String],
        isClean: Bool
    ) {
        self.checkedCount = checkedCount
        self.preservedCount = preservedCount
        self.missingTokens = missingTokens
        self.isClean = isClean
    }

    public static let cleanEmpty = SnoozedAiFactGuardReport(
        checkedCount: 0,
        preservedCount: 0,
        missingTokens: [],
        isClean: true
    )
}

/// Bilingual re-entry brief and editable cross-language reply with back-translation.
public struct SnoozedAiReentryDraftResult: Codable, Sendable, Equatable {
    public let messageId: String
    public let sourceLanguage: String
    public let targetLanguage: TranslationTargetLanguage
    public let intent: SnoozedReentryIntent
    public let tone: SnoozedReentryTone
    public let whySnoozedSource: String
    public let whySnoozedTranslated: String
    public let contextSummaryBilingual: String
    public let keyFacts: [String]
    public let nextStepSource: String
    public let nextStepTranslated: String
    public let nextStepBilingual: String
    public let replySubject: String
    public let replyBody: String
    public let backTranslationSubject: String
    public let backTranslationBody: String
    public let factGuard: SnoozedAiFactGuardReport
    public let appliedGlossaryCount: Int
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public let generatedAt: Date

    public init(
        messageId: String,
        sourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        intent: SnoozedReentryIntent,
        tone: SnoozedReentryTone,
        whySnoozedSource: String,
        whySnoozedTranslated: String,
        contextSummaryBilingual: String,
        keyFacts: [String],
        nextStepSource: String,
        nextStepTranslated: String,
        nextStepBilingual: String,
        replySubject: String,
        replyBody: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        factGuard: SnoozedAiFactGuardReport,
        appliedGlossaryCount: Int,
        usedLiveAi: Bool,
        isDemo: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.intent = intent
        self.tone = tone
        self.whySnoozedSource = whySnoozedSource
        self.whySnoozedTranslated = whySnoozedTranslated
        self.contextSummaryBilingual = contextSummaryBilingual
        self.keyFacts = keyFacts
        self.nextStepSource = nextStepSource
        self.nextStepTranslated = nextStepTranslated
        self.nextStepBilingual = nextStepBilingual
        self.replySubject = replySubject
        self.replyBody = replyBody
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
        self.appliedGlossaryCount = appliedGlossaryCount
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.generatedAt = generatedAt
    }
}

/// Optimal wake-up suggestion surfaced inside `SmartSnoozePaletteView`.
public struct SnoozedAiSmartWakeHint: Codable, Sendable, Equatable {
    public let suggestedDate: Date
    public let suggestedLabel: String
    public let rationaleBilingual: String
    public let confidence: Double
    public let isDeadlineDriven: Bool
    public let usedLiveAi: Bool
    public let isDemo: Bool

    public init(
        suggestedDate: Date,
        suggestedLabel: String,
        rationaleBilingual: String,
        confidence: Double,
        isDeadlineDriven: Bool,
        usedLiveAi: Bool,
        isDemo: Bool = false
    ) {
        self.suggestedDate = suggestedDate
        self.suggestedLabel = suggestedLabel
        self.rationaleBilingual = rationaleBilingual
        self.confidence = confidence
        self.isDeadlineDriven = isDeadlineDriven
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
    }
}

/// 6-hour TTL envelope used when persisting AI Snoozed Re-Entry outputs in SQLite KV cache.
public struct SnoozedAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public static var defaultTtlSeconds: Int64 { 6 * 3_600 }

    public let cachedAtTs: Int64
    public let ttlSeconds: Int64
    public let payload: Payload

    public init(
        payload: Payload,
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = 6 * 3_600
    ) {
        self.cachedAtTs = cachedAtTs
        self.ttlSeconds = max(60, ttlSeconds)
        self.payload = payload
    }

    public func isExpired(now: Date = Date()) -> Bool {
        let nowTs = Int64(now.timeIntervalSince1970)
        return nowTs - cachedAtTs > ttlSeconds
    }
}

extension SnoozedAiCacheEnvelope: Equatable where Payload: Equatable {}
