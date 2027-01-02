import Foundation
import PlumeModels

/// Detected primary language bucket for inbox list messages.
public enum InboxDetectedLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"
    case other = "other"

    public var id: String { rawValue }

    public var isoCode: String { rawValue }

    public var badgeCode: String {
        switch self {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        case .es: "ES"
        case .other: "OTHER"
        }
    }

    public var nativeName: String {
        switch self {
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        case .other: "Other"
        }
    }

    public func localizedName(localeCode: String) -> String {
        InboxLanguageRadarL10n.string("lang_radar.lang.\(rawValue)", localeCode: localeCode)
    }

    public var translationTarget: TranslationTargetLanguage? {
        switch self {
        case .zhHans: .zhHans
        case .en: .en
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        case .other: nil
        }
    }

    public static func from(targetLanguage: TranslationTargetLanguage) -> InboxDetectedLanguage {
        switch targetLanguage {
        case .zhHans: .zhHans
        case .en: .en
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public static func from(code: String) -> InboxDetectedLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-") { return .zhHans }
        if norm == "en" || norm.hasPrefix("en-") { return .en }
        if norm == "ja" || norm.hasPrefix("ja-") || norm == "jp" { return .ja }
        if norm == "ko" || norm.hasPrefix("ko-") || norm == "kr" { return .ko }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        if norm == "other" { return .other }
        return .other
    }
}

/// Aggregated statistics for a single detected language in the visible message list.
public struct InboxLanguageBucket: Codable, Sendable, Equatable, Identifiable {
    public var id: String { language.rawValue }
    public let language: InboxDetectedLanguage
    public let count: Int
    public let share: Double
    public let unreadCount: Int
    public let vipCount: Int
    public let cachedCount: Int
    public let messageIds: [String]

    public init(
        language: InboxDetectedLanguage,
        count: Int,
        share: Double,
        unreadCount: Int,
        vipCount: Int,
        cachedCount: Int,
        messageIds: [String]
    ) {
        self.language = language
        self.count = count
        self.share = share
        self.unreadCount = unreadCount
        self.vipCount = vipCount
        self.cachedCount = cachedCount
        self.messageIds = messageIds
    }
}

/// High-frequency foreign-language sender candidate surfaced for auto-translation policy decisions.
public struct InboxForeignSenderCandidate: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddress }
    public let senderAddress: String
    public let senderName: String
    public let primaryLanguage: InboxDetectedLanguage
    public let messageCount: Int
    public let unreadCount: Int
    public let vipCount: Int
    public let sampleSubject: String
    public let sampleMessageId: String
    public let currentAutoTranslate: Bool?

    public init(
        senderAddress: String,
        senderName: String,
        primaryLanguage: InboxDetectedLanguage,
        messageCount: Int,
        unreadCount: Int,
        vipCount: Int,
        sampleSubject: String,
        sampleMessageId: String,
        currentAutoTranslate: Bool?
    ) {
        self.senderAddress = senderAddress
        self.senderName = senderName
        self.primaryLanguage = primaryLanguage
        self.messageCount = messageCount
        self.unreadCount = unreadCount
        self.vipCount = vipCount
        self.sampleSubject = sampleSubject
        self.sampleMessageId = sampleMessageId
        self.currentAutoTranslate = currentAutoTranslate
    }
}

/// Complete real-time multi-language census of the visible inbox message list.
public struct InboxLanguageCensus: Codable, Sendable, Equatable {
    public let totalCount: Int
    public let targetLanguage: TranslationTargetLanguage
    public let nativeLanguage: InboxDetectedLanguage
    public let foreignCount: Int
    public let distinctLanguageCount: Int
    public let buckets: [InboxLanguageBucket]
    public let foreignSenders: [InboxForeignSenderCandidate]
    public let foreignMessageIds: [String]
    public let detectedLanguagesByMessageId: [String: InboxDetectedLanguage]

    public init(
        totalCount: Int,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: InboxDetectedLanguage,
        foreignCount: Int,
        distinctLanguageCount: Int,
        buckets: [InboxLanguageBucket],
        foreignSenders: [InboxForeignSenderCandidate],
        foreignMessageIds: [String],
        detectedLanguagesByMessageId: [String: InboxDetectedLanguage]
    ) {
        self.totalCount = totalCount
        self.targetLanguage = targetLanguage
        self.nativeLanguage = nativeLanguage
        self.foreignCount = foreignCount
        self.distinctLanguageCount = distinctLanguageCount
        self.buckets = buckets
        self.foreignSenders = foreignSenders
        self.foreignMessageIds = foreignMessageIds
        self.detectedLanguagesByMessageId = detectedLanguagesByMessageId
    }

    public var totalCachedCount: Int {
        buckets.reduce(0) { $0 + $1.cachedCount }
    }
}

/// Priority tier for an AI-generated cross-language pulse highlight.
public enum InboxLanguagePulseUrgency: String, Codable, Sendable, CaseIterable, Identifiable {
    case urgent = "urgent"
    case actionNeeded = "action"
    case fyi = "fyi"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        InboxLanguageRadarL10n.string("lang_radar.urgency.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String) -> InboxLanguagePulseUrgency {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if norm.contains("urgent") || norm.contains("high") || norm.contains("紧急") || norm.contains("critical") {
            return .urgent
        }
        if norm.contains("action") || norm.contains("reply") || norm.contains("待") || norm.contains("follow") {
            return .actionNeeded
        }
        return .fyi
    }
}

/// Single highlighted foreign-language email extracted by the AI Cross-Language Pulse.
public struct InboxLanguagePulseHighlight: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(messageId)-\(languageCode)" }
    public let messageId: String
    public let languageCode: String
    public let senderLabel: String
    public let titleBilingual: String
    public let summaryBilingual: String
    public let urgency: InboxLanguagePulseUrgency
    public let recommendedAction: String

    public init(
        messageId: String,
        languageCode: String,
        senderLabel: String,
        titleBilingual: String,
        summaryBilingual: String,
        urgency: InboxLanguagePulseUrgency,
        recommendedAction: String
    ) {
        self.messageId = messageId
        self.languageCode = languageCode
        self.senderLabel = senderLabel
        self.titleBilingual = titleBilingual
        self.summaryBilingual = summaryBilingual
        self.urgency = urgency
        self.recommendedAction = recommendedAction
    }
}

/// AI recommendation for whether a frequent foreign sender should be auto-translated.
public struct InboxLanguageSenderPolicyTip: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddress }
    public let senderAddress: String
    public let recommendedAutoTranslate: Bool
    public let rationale: String

    public init(
        senderAddress: String,
        recommendedAutoTranslate: Bool,
        rationale: String
    ) {
        self.senderAddress = senderAddress
        self.recommendedAutoTranslate = recommendedAutoTranslate
        self.rationale = rationale
    }
}

/// Structured output of the AI Cross-Language Pulse briefing.
public struct InboxLanguagePulseResult: Codable, Sendable, Equatable {
    public let executiveHeadline: String
    public let executiveSummary: String
    public let highlights: [InboxLanguagePulseHighlight]
    public let senderPolicyTips: [InboxLanguageSenderPolicyTip]
    public let usedDemoFallback: Bool

    public init(
        executiveHeadline: String,
        executiveSummary: String,
        highlights: [InboxLanguagePulseHighlight],
        senderPolicyTips: [InboxLanguageSenderPolicyTip],
        usedDemoFallback: Bool
    ) {
        self.executiveHeadline = executiveHeadline
        self.executiveSummary = executiveSummary
        self.highlights = highlights
        self.senderPolicyTips = senderPolicyTips
        self.usedDemoFallback = usedDemoFallback
    }
}
