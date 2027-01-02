import Foundation
import PlumeModels

/// AI-assessed urgency/impact level for an open action item.
public enum ActionAiPriorityLevel: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case critical
    case high
    case normal

    public var id: String { rawValue }

    public var sortOrder: Int {
        switch self {
        case .critical: 0
        case .high: 1
        case .normal: 2
        }
    }

    public var systemImage: String {
        switch self {
        case .critical: "flame.fill"
        case .high: "exclamationmark.triangle.fill"
        case .normal: "circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ActionItemsAiCopilotL10n.string("action_ai.priority.\(rawValue)", localeCode: localeCode)
    }
}

/// Stakeholder outreach intent supported by the Bilingual Delegation & Follow-Up Studio.
public enum ActionAiFollowUpIntent: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case delegate
    case statusUpdate = "status_update"
    case requestExtension = "request_extension"
    case clarifyBlocker = "clarify_blocker"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .delegate: "person.2.badge.gearshape"
        case .statusUpdate: "chart.line.uptrend.xyaxis"
        case .requestExtension: "calendar.badge.clock"
        case .clarifyBlocker: "questionmark.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ActionItemsAiCopilotL10n.string("action_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public var promptDescription: String {
        switch self {
        case .delegate:
            return "Delegate this action item clearly to a teammate or owner with scope, deadline, and expected deliverable"
        case .statusUpdate:
            return "Send a proactive, crisp status update summarizing current progress and next milestone"
        case .requestExtension:
            return "Politely request a deadline extension with clear reasoning and a concrete revised target date"
        case .clarifyBlocker:
            return "Ask targeted clarifying questions to unblock a dependency or missing decision"
        }
    }
}

/// Cultural register / tone presets for cross-language follow-up drafting.
public enum ActionAiTone: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case professional
    case warm
    case concise
    case formal

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .professional: "briefcase"
        case .warm: "hand.wave"
        case .concise: "bolt.horizontal"
        case .formal: "checkmark.shield"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ActionItemsAiCopilotL10n.string("action_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDescription: String {
        switch self {
        case .professional:
            return "Polished, accountable, business-professional register"
        case .warm:
            return "Warm, appreciative, collaborative teammate/partner tone"
        case .concise:
            return "Ultra-concise, executive high-signal phrasing with minimal fluff"
        case .formal:
            return "Formal, respectful, compliance-ready honorific register"
        }
    }
}

/// AI-enriched insight for a single `ActionHubEntry`.
public struct ActionAiTaskInsight: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { entryId }
    public let entryId: String
    public let priority: ActionAiPriorityLevel
    public let effortLabel: String
    public let translatedTitle: String?
    public let rationale: String
    public let blockerNote: String?
    public let recommendedIntent: ActionAiFollowUpIntent

    public init(
        entryId: String,
        priority: ActionAiPriorityLevel,
        effortLabel: String,
        translatedTitle: String? = nil,
        rationale: String,
        blockerNote: String? = nil,
        recommendedIntent: ActionAiFollowUpIntent = .statusUpdate
    ) {
        self.entryId = entryId
        self.priority = priority
        self.effortLabel = effortLabel
        self.translatedTitle = translatedTitle
        self.rationale = rationale
        self.blockerNote = blockerNote
        self.recommendedIntent = recommendedIntent
    }
}

/// Cross-inbox AI execution plan cached in SQLite (`action_hub_ai:...`).
public struct ActionAiExecutionPlan: Codable, Equatable, Sendable {
    public let targetLanguage: TranslationTargetLanguage
    public let executiveSummary: String
    public let focusOrderEntryIds: [String]
    public let blockerAlerts: [String]
    public let insightsByEntryId: [String: ActionAiTaskInsight]
    public var fromCache: Bool
    public let isDemo: Bool
    public let isHeuristicFallback: Bool
    public let generatedAtTs: Int64

    public init(
        targetLanguage: TranslationTargetLanguage,
        executiveSummary: String,
        focusOrderEntryIds: [String],
        blockerAlerts: [String],
        insightsByEntryId: [String: ActionAiTaskInsight],
        fromCache: Bool = false,
        isDemo: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.executiveSummary = executiveSummary
        self.focusOrderEntryIds = focusOrderEntryIds
        self.blockerAlerts = blockerAlerts
        self.insightsByEntryId = insightsByEntryId
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Generated cross-language follow-up email draft with back-translation and factual check.
public struct ActionAiFollowUpDraft: Codable, Equatable, Sendable {
    public let entryId: String
    public let intent: ActionAiFollowUpIntent
    public let tone: ActionAiTone
    public let targetLanguage: TranslationTargetLanguage
    public var recipientHint: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var missingFacts: [String]
    public let glossaryAppliedCount: Int
    public let isDemo: Bool

    public init(
        entryId: String,
        intent: ActionAiFollowUpIntent,
        tone: ActionAiTone,
        targetLanguage: TranslationTargetLanguage,
        recipientHint: String,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        missingFacts: [String] = [],
        glossaryAppliedCount: Int = 0,
        isDemo: Bool = false
    ) {
        self.entryId = entryId
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.recipientHint = recipientHint
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.missingFacts = missingFacts
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isDemo = isDemo
    }
}
