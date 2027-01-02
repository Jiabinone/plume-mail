import Foundation
import PlumeModels

public enum McpAiRiskLevel: String, Codable, Sendable, CaseIterable, Comparable {
    case lowReadOnly = "low_read_only"
    case moderateTriage = "moderate_triage"
    case elevatedSend = "elevated_send"
    case criticalTransport = "critical_transport"

    private var severityRank: Int {
        switch self {
        case .lowReadOnly: 0
        case .moderateTriage: 1
        case .elevatedSend: 2
        case .criticalTransport: 3
        }
    }

    public static func < (lhs: McpAiRiskLevel, rhs: McpAiRiskLevel) -> Bool {
        lhs.severityRank < rhs.severityRank
    }

    public var systemImage: String {
        switch self {
        case .lowReadOnly: "checkmark.shield.fill"
        case .moderateTriage: "shield.lefthalf.filled"
        case .elevatedSend: "exclamationmark.triangle.fill"
        case .criticalTransport: "xmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        McpAgentAiL10n.string("mcp.ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

public struct McpAiAuditCheck: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: String
    public let title: String
    public let detail: String
    public let recommendation: String
    public let riskLevel: McpAiRiskLevel
    public let passed: Bool

    public init(
        id: String,
        category: String,
        title: String,
        detail: String,
        recommendation: String,
        riskLevel: McpAiRiskLevel,
        passed: Bool
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.detail = detail
        self.recommendation = recommendation
        self.riskLevel = riskLevel
        self.passed = passed
    }
}

public struct McpAiFactCheck: Codable, Sendable, Equatable {
    public let isVerified: Bool
    public let clientTargetRaw: String
    public let expectedAllowTriage: Bool
    public let expectedAllowSend: Bool
    public let expectedMaxBodyChars: Int
    public let connectionModeLabel: String
    public let mismatchedFields: [String]
    public let summary: String

    public init(
        isVerified: Bool,
        clientTargetRaw: String,
        expectedAllowTriage: Bool,
        expectedAllowSend: Bool,
        expectedMaxBodyChars: Int,
        connectionModeLabel: String,
        mismatchedFields: [String],
        summary: String
    ) {
        self.isVerified = isVerified
        self.clientTargetRaw = clientTargetRaw
        self.expectedAllowTriage = expectedAllowTriage
        self.expectedAllowSend = expectedAllowSend
        self.expectedMaxBodyChars = expectedMaxBodyChars
        self.connectionModeLabel = connectionModeLabel
        self.mismatchedFields = mismatchedFields
        self.summary = summary
    }
}

public enum McpAiIntentPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case bilingualDailyBriefReadOnly = "bilingual_daily_brief_readonly"
    case multilingualInboxTriage = "multilingual_inbox_triage"
    case executiveDraftAndSend = "executive_draft_and_send"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        McpAgentAiL10n.string("mcp.ai.preset.\(rawValue).title", localeCode: localeCode)
    }

    public func promptText(localeCode: String) -> String {
        McpAgentAiL10n.string("mcp.ai.preset.\(rawValue).prompt", localeCode: localeCode)
    }
}

public enum McpAiExportLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        McpAgentAiL10n.string("mcp.ai.lang.\(rawValue)", localeCode: localeCode)
    }

    public static func from(localeCode: String) -> McpAiExportLanguage {
        let norm = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm.hasPrefix("zh") { return .zhHans }
        if norm.hasPrefix("ja") { return .ja }
        if norm.hasPrefix("ko") { return .ko }
        if norm.hasPrefix("de") { return .de }
        if norm.hasPrefix("fr") { return .fr }
        if norm.hasPrefix("es") { return .es }
        return .en
    }
}

public struct McpAiGuardrailPlaybook: Codable, Sendable, Equatable {
    public let targetLanguage: McpAiExportLanguage
    public let clientTarget: McpClientTarget
    public let targetFileHint: String
    public let systemPrompt: String
    public let backTranslation: String
    public let safetyRules: [String]
    public let glossaryCount: Int
    public let factCheck: McpAiFactCheck
    public let usedLiveAi: Bool
    public let fromCache: Bool
    public let isDemo: Bool

    public init(
        targetLanguage: McpAiExportLanguage,
        clientTarget: McpClientTarget,
        targetFileHint: String,
        systemPrompt: String,
        backTranslation: String,
        safetyRules: [String],
        glossaryCount: Int,
        factCheck: McpAiFactCheck,
        usedLiveAi: Bool,
        fromCache: Bool,
        isDemo: Bool
    ) {
        self.targetLanguage = targetLanguage
        self.clientTarget = clientTarget
        self.targetFileHint = targetFileHint
        self.systemPrompt = systemPrompt
        self.backTranslation = backTranslation
        self.safetyRules = safetyRules
        self.glossaryCount = glossaryCount
        self.factCheck = factCheck
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

public struct McpAiProfileDiffItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let fieldLabel: String
    public let currentValue: String
    public let recommendedValue: String
    public let changed: Bool
    public let rationale: String

    public init(
        id: String,
        fieldLabel: String,
        currentValue: String,
        recommendedValue: String,
        changed: Bool,
        rationale: String
    ) {
        self.id = id
        self.fieldLabel = fieldLabel
        self.currentValue = currentValue
        self.recommendedValue = recommendedValue
        self.changed = changed
        self.rationale = rationale
    }
}

public struct McpAgentAiReport: Codable, Sendable, Equatable {
    public let clientTarget: McpClientTarget
    public let currentProfile: McpPermissionProfile
    public let recommendedProfile: McpPermissionProfile
    public let connectionSummary: String
    public let isLocalSocket: Bool
    public let isInsecureRemoteHttp: Bool
    public let overallRisk: McpAiRiskLevel
    public let securityScore: Int
    public let headline: String
    public let rationale: String
    public let diffItems: [McpAiProfileDiffItem]
    public let auditChecks: [McpAiAuditCheck]
    public let factCheck: McpAiFactCheck
    public let hasTighteningRecommendation: Bool
    public let hasAnyProfileDifference: Bool
    public let intentText: String
    public let usedLiveAi: Bool
    public let fromCache: Bool
    public let isDemo: Bool

    public init(
        clientTarget: McpClientTarget,
        currentProfile: McpPermissionProfile,
        recommendedProfile: McpPermissionProfile,
        connectionSummary: String,
        isLocalSocket: Bool,
        isInsecureRemoteHttp: Bool,
        overallRisk: McpAiRiskLevel,
        securityScore: Int,
        headline: String,
        rationale: String,
        diffItems: [McpAiProfileDiffItem],
        auditChecks: [McpAiAuditCheck],
        factCheck: McpAiFactCheck,
        hasTighteningRecommendation: Bool,
        hasAnyProfileDifference: Bool,
        intentText: String,
        usedLiveAi: Bool,
        fromCache: Bool,
        isDemo: Bool
    ) {
        self.clientTarget = clientTarget
        self.currentProfile = currentProfile
        self.recommendedProfile = recommendedProfile
        self.connectionSummary = connectionSummary
        self.isLocalSocket = isLocalSocket
        self.isInsecureRemoteHttp = isInsecureRemoteHttp
        self.overallRisk = overallRisk
        self.securityScore = securityScore
        self.headline = headline
        self.rationale = rationale
        self.diffItems = diffItems
        self.auditChecks = auditChecks
        self.factCheck = factCheck
        self.hasTighteningRecommendation = hasTighteningRecommendation
        self.hasAnyProfileDifference = hasAnyProfileDifference
        self.intentText = intentText
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

public struct McpAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public let version: Int
    public let cachedAtTs: Int64
    public let payload: Payload

    public init(version: Int, cachedAtTs: Int64, payload: Payload) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
