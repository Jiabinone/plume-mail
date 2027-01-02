import Foundation
import PlumeModels

/// Target alert language supported by the AI Bilingual Webhook Architect.
public enum WebhookAiAlertLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case en
    case zhHans = "zh-Hans"
    case ja
    case ko
    case de
    case fr
    case es

    public var id: String { rawValue }

    public var translationTarget: TranslationTargetLanguage {
        switch self {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public var nativeName: String {
        translationTarget.nativeName
    }

    public var shortCode: String {
        switch self {
        case .en: "EN"
        case .zhHans: "中文"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        case .es: "ES"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        WebhookAiArchitectL10n.string("webhook.ai.lang.\(rawValue)", localeCode: localeCode)
    }

    public static func from(targetLanguage: TranslationTargetLanguage) -> WebhookAiAlertLanguage {
        switch targetLanguage {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public static func from(localeCode: String) -> WebhookAiAlertLanguage {
        from(targetLanguage: TranslationTargetLanguage.from(code: localeCode))
    }
}

/// Output structure for localized webhook alert payloads.
public enum WebhookAiAlertFormat: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case targetOnly = "target_only"
    case bilingualStacked = "bilingual_stacked"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        WebhookAiArchitectL10n.string("webhook.ai.format.\(rawValue)", localeCode: localeCode)
    }

    public func localizedHint(localeCode: String) -> String {
        WebhookAiArchitectL10n.string("webhook.ai.format.\(rawValue)_hint", localeCode: localeCode)
    }
}

/// Risk severity levels produced by the Privacy & Secret-Leak Auditor.
public enum WebhookAiRiskSeverity: String, Codable, Sendable, CaseIterable, Comparable, Hashable {
    case low
    case medium
    case high
    case critical

    private var rank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        case .critical: 3
        }
    }

    public static func < (lhs: WebhookAiRiskSeverity, rhs: WebhookAiRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public var systemImage: String {
        switch self {
        case .low: "checkmark.shield.fill"
        case .medium: "exclamationmark.shield.fill"
        case .high: "exclamationmark.triangle.fill"
        case .critical: "xmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        WebhookAiArchitectL10n.string("webhook.ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Individual security or PII exposure finding on a webhook rule or sample payload.
public struct WebhookAiPrivacyFinding: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String
    public var severity: WebhookAiRiskSeverity
    public var code: String
    public var title: String
    public var detail: String
    public var recommendedAction: String
    public var canAutoFix: Bool

    public init(
        id: String = UUID().uuidString,
        severity: WebhookAiRiskSeverity,
        code: String,
        title: String,
        detail: String,
        recommendedAction: String,
        canAutoFix: Bool
    ) {
        self.id = id
        self.severity = severity
        self.code = code
        self.title = title
        self.detail = detail
        self.recommendedAction = recommendedAction
        self.canAutoFix = canAutoFix
    }
}

/// Complete privacy & secret-leak audit report for a `WebhookRule` and optional sample text.
public struct WebhookAiRuleAuditReport: Codable, Sendable, Equatable {
    public var ruleId: String
    public var score: Int
    public var overallSeverity: WebhookAiRiskSeverity
    public var headline: String
    public var findings: [WebhookAiPrivacyFinding]
    public var safeRedactedSampleSnippet: String
    public var redactedPiiCount: Int
    public var recommendedCooldownSeconds: Int
    public var isDemo: Bool

    public var hasAutoFixableFindings: Bool {
        findings.contains(where: \.canAutoFix)
    }

    public init(
        ruleId: String,
        score: Int,
        overallSeverity: WebhookAiRiskSeverity,
        headline: String,
        findings: [WebhookAiPrivacyFinding],
        safeRedactedSampleSnippet: String,
        redactedPiiCount: Int = 0,
        recommendedCooldownSeconds: Int,
        isDemo: Bool = false
    ) {
        self.ruleId = ruleId
        self.score = max(0, min(100, score))
        self.overallSeverity = overallSeverity
        self.headline = headline
        self.findings = findings
        self.safeRedactedSampleSnippet = safeRedactedSampleSnippet
        self.redactedPiiCount = redactedPiiCount
        self.recommendedCooldownSeconds = recommendedCooldownSeconds
        self.isDemo = isDemo
    }
}

/// Structured webhook rule draft compiled from natural-language intent.
public struct WebhookAiCompiledRuleDraft: Codable, Sendable, Equatable {
    public var ruleName: String
    public var channel: WebhookChannelKind
    public var events: Set<WebhookEventKind>
    public var senderDomainFilter: String
    public var subjectKeywordFilter: String
    public var includeSnippet: Bool
    public var maskOtpCode: Bool
    public var cooldownSeconds: Int
    public var suggestedEndpointUrl: String
    public var bilingualSummary: String
    public var rationale: String
    public var appliedPresetHint: String
    public var usedLiveAi: Bool
    public var isDemo: Bool

    public init(
        ruleName: String,
        channel: WebhookChannelKind,
        events: Set<WebhookEventKind>,
        senderDomainFilter: String,
        subjectKeywordFilter: String,
        includeSnippet: Bool,
        maskOtpCode: Bool,
        cooldownSeconds: Int,
        suggestedEndpointUrl: String = "",
        bilingualSummary: String,
        rationale: String,
        appliedPresetHint: String = "",
        usedLiveAi: Bool = false,
        isDemo: Bool = false
    ) {
        self.ruleName = ruleName
        self.channel = channel
        self.events = events
        self.senderDomainFilter = senderDomainFilter
        self.subjectKeywordFilter = subjectKeywordFilter
        self.includeSnippet = includeSnippet
        self.maskOtpCode = maskOtpCode
        self.cooldownSeconds = WebhookRule.clampedCooldown(cooldownSeconds)
        self.suggestedEndpointUrl = suggestedEndpointUrl
        self.bilingualSummary = bilingualSummary
        self.rationale = rationale
        self.appliedPresetHint = appliedPresetHint
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
    }
}

/// Email input snapshot used inside the Bilingual Alert Localizer & PII Sandbox.
public struct WebhookAiSampleEmail: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String
    public var senderName: String
    public var senderAddress: String
    public var subject: String
    public var snippet: String
    public var isVip: Bool
    public var otpCode: String?
    public var isDemo: Bool

    public init(
        id: String,
        senderName: String,
        senderAddress: String,
        subject: String,
        snippet: String,
        isVip: Bool = false,
        otpCode: String? = nil,
        isDemo: Bool = false
    ) {
        self.id = id
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.subject = subject
        self.snippet = snippet
        self.isVip = isVip
        self.otpCode = otpCode
        self.isDemo = isDemo
    }
}

/// Rendered localized chat alert preview and sanitized channel JSON payload.
public struct WebhookAiLocalizedAlertPreview: Codable, Sendable, Equatable {
    public var channel: WebhookChannelKind
    public var targetLanguage: WebhookAiAlertLanguage
    public var format: WebhookAiAlertFormat
    public var sourceLanguage: String
    public var localizedHeadline: String
    public var localizedBody: String
    public var originalSubject: String
    public var senderLabel: String
    public var redactedPiiCount: Int
    public var renderedPayloadJson: String
    public var glossaryAppliedCount: Int
    public var usedLiveAi: Bool
    public var fromCache: Bool
    public var isDemo: Bool

    public init(
        channel: WebhookChannelKind,
        targetLanguage: WebhookAiAlertLanguage,
        format: WebhookAiAlertFormat,
        sourceLanguage: String,
        localizedHeadline: String,
        localizedBody: String,
        originalSubject: String,
        senderLabel: String = "",
        redactedPiiCount: Int,
        renderedPayloadJson: String,
        glossaryAppliedCount: Int,
        usedLiveAi: Bool,
        fromCache: Bool,
        isDemo: Bool
    ) {
        self.channel = channel
        self.targetLanguage = targetLanguage
        self.format = format
        self.sourceLanguage = sourceLanguage
        self.localizedHeadline = localizedHeadline
        self.localizedBody = localizedBody
        self.originalSubject = originalSubject
        self.senderLabel = senderLabel
        self.redactedPiiCount = redactedPiiCount
        self.renderedPayloadJson = renderedPayloadJson
        self.glossaryAppliedCount = glossaryAppliedCount
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// Curated bilingual quick-prompt presets for the Natural-Language Rule Compiler.
public enum WebhookAiQuickPromptPreset: String, CaseIterable, Identifiable, Sendable {
    case vipJapaneseSupplierSlack
    case otpMaskedBark
    case invoiceContractDiscord

    public var id: String { rawValue }

    public func chipTitle(localeCode: String) -> String {
        WebhookAiArchitectL10n.string("webhook.ai.preset.\(rawValue).chip", localeCode: localeCode)
    }

    public func promptText(localeCode: String) -> String {
        WebhookAiArchitectL10n.string("webhook.ai.preset.\(rawValue).prompt", localeCode: localeCode)
    }
}
