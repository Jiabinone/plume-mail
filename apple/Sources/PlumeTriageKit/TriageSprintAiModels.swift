import Foundation
import PlumeModels

/// Urgency tier computed by the AI Triage Sprint Copilot.
public enum TriageSprintUrgencyTier: String, Codable, CaseIterable, Sendable, Hashable {
    case critical
    case actionToday = "action_today"
    case fyi
    case lowNoise = "low_noise"

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.triangle.fill"
        case .actionToday: "bolt.fill"
        case .fyi: "info.circle.fill"
        case .lowNoise: "tray"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TriageSprintAiL10n.string("sprint.ai.urgency.\(rawValue)", localeCode: localeCode)
    }
}

/// Single best action recommended by the AI Triage Sprint Copilot.
public enum TriageSprintRecommendedAction: String, Codable, CaseIterable, Sendable, Hashable {
    case reply
    case snooze
    case archive
    case star
    case markNeedsReply = "mark_needs_reply"
    case markRead = "mark_read"

    public var systemImage: String {
        switch self {
        case .reply: "arrowshape.turn.up.left.fill"
        case .snooze: "clock.fill"
        case .archive: "archivebox.fill"
        case .star: "star.fill"
        case .markNeedsReply: "flag.fill"
        case .markRead: "envelope.open.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TriageSprintAiL10n.string("sprint.ai.action.\(rawValue)", localeCode: localeCode)
    }

    public func localizedButtonTitle(
        snoozePreset: TriageSprintSnoozePreset?,
        localeCode: String
    ) -> String {
        if self == .snooze, let preset = snoozePreset {
            return TriageSprintAiL10n.format(
                "sprint.ai.action.snooze_preset",
                localeCode: localeCode,
                preset.localizedTitle(localeCode: localeCode)
            )
        }
        return localizedTitle(localeCode: localeCode)
    }
}

/// Queue ordering mode for the Speed-Triage Deck.
public enum TriageSprintSortMode: String, CaseIterable, Identifiable, Sendable, Hashable {
    case chronological
    case aiPriority = "ai_priority"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .chronological: "clock"
        case .aiPriority: "sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TriageSprintAiL10n.string("sprint.ai.sort.\(rawValue)", localeCode: localeCode)
    }
}

/// Structured AI triage advice for a single card in the Speed-Triage Deck.
public struct TriageSprintAiAdvice: Codable, Sendable, Equatable {
    public var messageId: String
    public var priorityScore: Int
    public var urgencyTier: TriageSprintUrgencyTier
    public var detectedLanguage: String
    public var translatedSubject: String?
    public var bilingualTldr: String
    public var recommendedAction: TriageSprintRecommendedAction
    public var actionRationale: String
    public var suggestedSnoozePreset: TriageSprintSnoozePreset?
    public var suggestedReplyIntent: String?
    public var suggestedLabels: [String]
    public var isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case priorityScore = "priority_score"
        case urgencyTier = "urgency_tier"
        case detectedLanguage = "detected_language"
        case translatedSubject = "translated_subject"
        case bilingualTldr = "bilingual_tldr"
        case recommendedAction = "recommended_action"
        case actionRationale = "action_rationale"
        case suggestedSnoozePreset = "suggested_snooze_preset"
        case suggestedReplyIntent = "suggested_reply_intent"
        case suggestedLabels = "suggested_labels"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        messageId: String,
        priorityScore: Int,
        urgencyTier: TriageSprintUrgencyTier,
        detectedLanguage: String,
        translatedSubject: String? = nil,
        bilingualTldr: String,
        recommendedAction: TriageSprintRecommendedAction,
        actionRationale: String,
        suggestedSnoozePreset: TriageSprintSnoozePreset? = nil,
        suggestedReplyIntent: String? = nil,
        suggestedLabels: [String] = [],
        isDemoFallback: Bool = false
    ) {
        self.messageId = messageId
        self.priorityScore = min(100, max(0, priorityScore))
        self.urgencyTier = urgencyTier
        self.detectedLanguage = detectedLanguage
        self.translatedSubject = translatedSubject
        self.bilingualTldr = bilingualTldr
        self.recommendedAction = recommendedAction
        self.actionRationale = actionRationale
        self.suggestedSnoozePreset = suggestedSnoozePreset
        self.suggestedReplyIntent = suggestedReplyIntent
        self.suggestedLabels = suggestedLabels
        self.isDemoFallback = isDemoFallback
    }
}

/// Asynchronous loading state for a single message's AI Triage Copilot advice.
public enum TriageSprintAiLoadState: Sendable, Equatable {
    case idle
    case loading
    case ready(TriageSprintAiAdvice)
    case failed(String)

    public var advice: TriageSprintAiAdvice? {
        if case .ready(let advice) = self { return advice }
        return nil
    }

    public var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }
}
