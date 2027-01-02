import Foundation
import PlumeModels

/// Provenance of an AI Focus Policy artifact (live Responses API, deterministic local heuristic, or `--demo` fixture).
public enum FocusPolicyAiSource: String, Codable, Sendable, Equatable {
    case ai
    case localHeuristic = "local_heuristic"
    case demo

    public func localizedBadgeTitle(localeCode: String) -> String {
        switch self {
        case .ai:
            return FocusPolicyAiL10n.string("focus_policy_ai.source.ai", localeCode: localeCode)
        case .localHeuristic:
            return FocusPolicyAiL10n.string("focus_policy_ai.source.local", localeCode: localeCode)
        case .demo:
            return FocusPolicyAiL10n.string("focus_policy_ai.source.demo", localeCode: localeCode)
        }
    }
}

/// Active tab inside `FocusPolicyAiStudioSheetView`.
public enum FocusPolicyAiStudioTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case architect
    case simulator
    case statusComposer = "status_composer"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .architect:
            return "slider.horizontal.3"
        case .simulator:
            return "shield.lefthalf.filled.badge.checkmark"
        case .statusComposer:
            return "text.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .architect:
            return FocusPolicyAiL10n.string("focus_policy_ai.tab.architect", localeCode: localeCode)
        case .simulator:
            return FocusPolicyAiL10n.string("focus_policy_ai.tab.simulator", localeCode: localeCode)
        case .statusComposer:
            return FocusPolicyAiL10n.string("focus_policy_ai.tab.status", localeCode: localeCode)
        }
    }
}

/// One-tap semantic Focus Mode personas for cross-language professionals.
public enum FocusAiPersonaPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case deepCoding = "deep_coding"
    case crossBorderDealSprint = "cross_border_deal_sprint"
    case afterHoursTimezoneShield = "after_hours_timezone_shield"
    case travelLowBandwidth = "travel_low_bandwidth"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .deepCoding:
            return "chevron.left.forwardslash.chevron.right"
        case .crossBorderDealSprint:
            return "globe.asia.australia.fill"
        case .afterHoursTimezoneShield:
            return "moon.stars.fill"
        case .travelLowBandwidth:
            return "airplane"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FocusPolicyAiL10n.string("focus_policy_ai.persona.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        FocusPolicyAiL10n.string("focus_policy_ai.persona.\(rawValue).subtitle", localeCode: localeCode)
    }

    public func sampleGoalPrompt(localeCode: String) -> String {
        FocusPolicyAiL10n.string("focus_policy_ai.persona.\(rawValue).prompt", localeCode: localeCode)
    }
}

/// Semantic rule direction compiled from natural-language Focus intent.
public enum FocusAiSemanticRuleKind: String, Codable, Sendable, Equatable {
    case breakthrough
    case suppress
}

/// Semantic breakthrough or suppression topic derived from natural-language Focus policy.
public struct FocusAiSemanticRule: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var kind: FocusAiSemanticRuleKind
    public var topicTitleEn: String
    public var topicTitleZh: String
    public var matchedKeywords: [String]
    public var rationale: String

    public init(
        id: String,
        kind: FocusAiSemanticRuleKind,
        topicTitleEn: String,
        topicTitleZh: String,
        matchedKeywords: [String],
        rationale: String
    ) {
        self.id = id
        self.kind = kind
        self.topicTitleEn = topicTitleEn
        self.topicTitleZh = topicTitleZh
        self.matchedKeywords = matchedKeywords
        self.rationale = rationale
    }

    public func localizedTopicTitle(localeCode: String) -> String {
        let resolved = FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode)
        if resolved == "zh-Hans" {
            return topicTitleZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? topicTitleEn : topicTitleZh
        }
        return topicTitleEn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? topicTitleZh : topicTitleEn
    }
}

/// Compiled Focus Mode configuration blueprint with semantic topic rules and risk notes.
public struct FocusAiPolicyBlueprint: Codable, Sendable, Equatable {
    public var summaryBilingual: String
    public var recommendedPreset: FocusSessionPreset
    public var quietHoursEnabled: Bool
    public var quietStartMinute: Int
    public var quietEndMinute: Int
    public var quietWeekendsAllDay: Bool
    public var allowVipBreakthrough: Bool
    public var allowOtpBreakthrough: Bool
    public var hideUnreadBadgesInFocus: Bool
    public var semanticRules: [FocusAiSemanticRule]
    public var riskWarnings: [String]
    public var source: FocusPolicyAiSource

    public init(
        summaryBilingual: String,
        recommendedPreset: FocusSessionPreset,
        quietHoursEnabled: Bool,
        quietStartMinute: Int,
        quietEndMinute: Int,
        quietWeekendsAllDay: Bool,
        allowVipBreakthrough: Bool,
        allowOtpBreakthrough: Bool,
        hideUnreadBadgesInFocus: Bool,
        semanticRules: [FocusAiSemanticRule],
        riskWarnings: [String],
        source: FocusPolicyAiSource
    ) {
        self.summaryBilingual = summaryBilingual
        self.recommendedPreset = recommendedPreset
        self.quietHoursEnabled = quietHoursEnabled
        self.quietStartMinute = FocusModeConfig.clampedMinute(quietStartMinute)
        self.quietEndMinute = FocusModeConfig.clampedMinute(quietEndMinute)
        self.quietWeekendsAllDay = quietWeekendsAllDay
        self.allowVipBreakthrough = allowVipBreakthrough
        self.allowOtpBreakthrough = allowOtpBreakthrough
        self.hideUnreadBadgesInFocus = hideUnreadBadgesInFocus
        self.semanticRules = semanticRules
        self.riskWarnings = riskWarnings
        self.source = source
    }

    public func asFocusModeConfig() -> FocusModeConfig {
        FocusModeConfig(
            quietHoursEnabled: quietHoursEnabled,
            quietStartMinute: FocusModeConfig.clampedMinute(quietStartMinute),
            quietEndMinute: FocusModeConfig.clampedMinute(quietEndMinute),
            quietWeekendsAllDay: quietWeekendsAllDay,
            allowVipBreakthrough: allowVipBreakthrough,
            allowOtpBreakthrough: allowOtpBreakthrough,
            hideUnreadBadgesInFocus: hideUnreadBadgesInFocus
        )
    }
}

/// Breakthrough routing verdict for a simulated message during Focus Mode.
public enum FocusBreakthroughDecision: String, Codable, Sendable, CaseIterable, Identifiable {
    case breakThrough = "break_through"
    case edgeCaseAlert = "edge_case_alert"
    case holdSafely = "hold_safely"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        FocusPolicyAiL10n.string("focus_policy_ai.decision.\(rawValue)", localeCode: localeCode)
    }
}

/// Single audited message item in the Cross-Language Breakthrough Simulator.
public struct FocusBreakthroughSimItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var senderName: String
    public var senderAddress: String
    public var originalSubject: String
    public var detectedLanguage: String
    public var translatedSubject: String
    public var decision: FocusBreakthroughDecision
    public var urgencyScore: Int
    public var reasonBilingual: String
    public var wouldStaticRulesMissIt: Bool

    public init(
        id: String,
        senderName: String,
        senderAddress: String,
        originalSubject: String,
        detectedLanguage: String,
        translatedSubject: String,
        decision: FocusBreakthroughDecision,
        urgencyScore: Int,
        reasonBilingual: String,
        wouldStaticRulesMissIt: Bool
    ) {
        self.id = id
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.originalSubject = originalSubject
        self.detectedLanguage = detectedLanguage
        self.translatedSubject = translatedSubject
        self.decision = decision
        self.urgencyScore = min(max(urgencyScore, 0), 100)
        self.reasonBilingual = reasonBilingual
        self.wouldStaticRulesMissIt = wouldStaticRulesMissIt
    }
}

/// Aggregate breakthrough audit report across recent/unread inbox messages.
public struct FocusBreakthroughSimulationReport: Codable, Sendable, Equatable {
    public var totalAudited: Int
    public var breakThroughCount: Int
    public var heldCount: Int
    public var edgeCaseRiskCount: Int
    public var executiveBrief: String
    public var items: [FocusBreakthroughSimItem]
    public var source: FocusPolicyAiSource

    public init(
        totalAudited: Int,
        breakThroughCount: Int,
        heldCount: Int,
        edgeCaseRiskCount: Int,
        executiveBrief: String,
        items: [FocusBreakthroughSimItem],
        source: FocusPolicyAiSource
    ) {
        self.totalAudited = totalAudited
        self.breakThroughCount = breakThroughCount
        self.heldCount = heldCount
        self.edgeCaseRiskCount = edgeCaseRiskCount
        self.executiveBrief = executiveBrief
        self.items = items
        self.source = source
    }
}

/// Bilingual Focus Mode return-window notice with deterministic Time-Fact Guard verification.
public struct FocusBilingualStatusNotice: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var returnWindowLabel: String
    public var emailAutoHoldTarget: String
    public var emailAutoHoldBackTranslation: String
    public var chatStatusTarget: String
    public var chatStatusBackTranslation: String
    public var timeFactGuardPassed: Bool
    public var preservedTimeTokens: [String]
    public var source: FocusPolicyAiSource

    public init(
        targetLanguage: TranslationTargetLanguage,
        returnWindowLabel: String,
        emailAutoHoldTarget: String,
        emailAutoHoldBackTranslation: String,
        chatStatusTarget: String,
        chatStatusBackTranslation: String,
        timeFactGuardPassed: Bool,
        preservedTimeTokens: [String],
        source: FocusPolicyAiSource = .ai
    ) {
        self.targetLanguage = targetLanguage
        self.returnWindowLabel = returnWindowLabel
        self.emailAutoHoldTarget = emailAutoHoldTarget
        self.emailAutoHoldBackTranslation = emailAutoHoldBackTranslation
        self.chatStatusTarget = chatStatusTarget
        self.chatStatusBackTranslation = chatStatusBackTranslation
        self.timeFactGuardPassed = timeFactGuardPassed
        self.preservedTimeTokens = preservedTimeTokens
        self.source = source
    }
}

/// Lightweight undo snapshot captured before applying an AI Focus Policy blueprint.
public struct FocusConfigSnapshot: Codable, Sendable, Equatable {
    public var previousConfig: FocusModeConfig
    public var previousPreset: FocusSessionPreset?
    public var capturedAt: Date
    public var label: String

    public init(
        previousConfig: FocusModeConfig,
        previousPreset: FocusSessionPreset? = nil,
        capturedAt: Date = Date(),
        label: String = ""
    ) {
        self.previousConfig = previousConfig
        self.previousPreset = previousPreset
        self.capturedAt = capturedAt
        self.label = label
    }
}
