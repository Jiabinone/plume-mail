import Foundation
import PlumeModels

// MARK: - AI Rule Templates Multilingual Localizer Models

public enum RuleTemplateAiLanguagePack: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public static let defaultSelection: [RuleTemplateAiLanguagePack] = [.en, .zhHans, .ja]

    public var shortTag: String {
        switch self {
        case .en: "EN"
        case .zhHans: "ZH"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        case .es: "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        RuleTemplatesAiL10n.string("rules.ai_localizer.lang.\(rawValue)", localeCode: localeCode)
    }
}

public enum RuleTemplateAiRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case low
    case moderate
    case high

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        RuleTemplatesAiL10n.string("rules.ai_localizer.risk.\(rawValue)", localeCode: localeCode)
    }
}

public struct RuleTemplateAiConditionDiff: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let field: RuleConditionField
    public let op: RuleConditionOp
    public let value: String
    public let languageCode: String
    public let isFromBaseTemplate: Bool
    public let isEnabledByDefault: Bool
    public let bilingualReason: String

    public init(
        id: String,
        field: RuleConditionField,
        op: RuleConditionOp,
        value: String,
        languageCode: String,
        isFromBaseTemplate: Bool,
        isEnabledByDefault: Bool,
        bilingualReason: String
    ) {
        self.id = id
        self.field = field
        self.op = op
        self.value = value
        self.languageCode = languageCode
        self.isFromBaseTemplate = isFromBaseTemplate
        self.isEnabledByDefault = isEnabledByDefault
        self.bilingualReason = bilingualReason
    }

    public var asRuleCondition: RuleCondition {
        RuleCondition(field: field, op: op, value: value)
    }
}

public struct RuleTemplateAiMatchSample: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let messageId: String
    public let subject: String
    public let sender: String
    public let matchedConditionValues: [String]
    public let detectedLanguage: String
    public let potentialFalsePositive: Bool
    public let explanation: String

    public var id: String { messageId }

    public init(
        messageId: String,
        subject: String,
        sender: String,
        matchedConditionValues: [String],
        detectedLanguage: String,
        potentialFalsePositive: Bool,
        explanation: String
    ) {
        self.messageId = messageId
        self.subject = subject
        self.sender = sender
        self.matchedConditionValues = matchedConditionValues
        self.detectedLanguage = detectedLanguage
        self.potentialFalsePositive = potentialFalsePositive
        self.explanation = explanation
    }
}

public struct RuleTemplateAiFactCheck: Codable, Sendable, Equatable, Hashable {
    public let emptyWildcardBlockedCount: Int
    public let validConditionCount: Int
    public let validActionCount: Int
    public let warnings: [String]

    public var passed: Bool {
        validConditionCount > 0 && validActionCount > 0
    }

    public init(
        emptyWildcardBlockedCount: Int,
        validConditionCount: Int,
        validActionCount: Int,
        warnings: [String] = []
    ) {
        self.emptyWildcardBlockedCount = emptyWildcardBlockedCount
        self.validConditionCount = validConditionCount
        self.validActionCount = validActionCount
        self.warnings = warnings
    }
}

public struct RuleTemplateAiLocalizedPlan: Codable, Sendable, Equatable {
    public let templateId: String
    public let localizedRuleName: String
    public let ruleSummary: String
    public let selectedLanguages: [RuleTemplateAiLanguagePack]
    public let customPrompt: String
    public let matchMode: RuleMatchMode
    public let conditionDiffs: [RuleTemplateAiConditionDiff]
    public let actions: [RuleAction]
    public let stopProcessing: Bool
    public let riskLevel: RuleTemplateAiRiskLevel
    public let safetyAdvice: String
    public var matchSamples: [RuleTemplateAiMatchSample]
    public let factCheck: RuleTemplateAiFactCheck
    public let usedLiveAi: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64
    public let isDemoData: Bool

    public init(
        templateId: String,
        localizedRuleName: String,
        ruleSummary: String,
        selectedLanguages: [RuleTemplateAiLanguagePack],
        customPrompt: String,
        matchMode: RuleMatchMode,
        conditionDiffs: [RuleTemplateAiConditionDiff],
        actions: [RuleAction],
        stopProcessing: Bool,
        riskLevel: RuleTemplateAiRiskLevel,
        safetyAdvice: String,
        matchSamples: [RuleTemplateAiMatchSample],
        factCheck: RuleTemplateAiFactCheck,
        usedLiveAi: Bool,
        fromCache: Bool = false,
        generatedAtTs: Int64,
        isDemoData: Bool = false
    ) {
        self.templateId = templateId
        self.localizedRuleName = localizedRuleName
        self.ruleSummary = ruleSummary
        self.selectedLanguages = selectedLanguages
        self.customPrompt = customPrompt
        self.matchMode = matchMode
        self.conditionDiffs = conditionDiffs
        self.actions = actions
        self.stopProcessing = stopProcessing
        self.riskLevel = riskLevel
        self.safetyAdvice = safetyAdvice
        self.matchSamples = matchSamples
        self.factCheck = factCheck
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
        self.isDemoData = isDemoData
    }

    public var baseLanguageCount: Int {
        let codes = Set(
            conditionDiffs
                .filter(\.isFromBaseTemplate)
                .map { $0.languageCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                .filter { !$0.isEmpty && $0 != "META" }
        )
        return max(1, codes.count)
    }

    public var expandedLanguageCount: Int {
        let codes = Set(
            conditionDiffs
                .map { $0.languageCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                .filter { !$0.isEmpty && $0 != "META" }
        )
        return max(selectedLanguages.count, codes.count)
    }

    public var addedConditionCount: Int {
        conditionDiffs.filter { !$0.isFromBaseTemplate }.count
    }

    public var potentialFalsePositiveCount: Int {
        matchSamples.filter(\.potentialFalsePositive).count
    }
}

public struct RuleTemplateAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 6 * 3600

    public let cachedAtTs: Int64
    public let plan: RuleTemplateAiLocalizedPlan

    public init(cachedAtTs: Int64, plan: RuleTemplateAiLocalizedPlan) {
        self.cachedAtTs = cachedAtTs
        self.plan = plan
    }
}
