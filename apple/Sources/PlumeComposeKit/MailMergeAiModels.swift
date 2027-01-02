import Foundation
import PlumeModels

/// Supported target languages for AI Multilingual Mail Merge Localization Studio.
public enum MailMergeAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    /// Language identifier expected by backend `ai.draft_reply` / `ai.translate_text` RPCs.
    public var rpcLanguageCode: String {
        switch self {
        case .zhHans: return "zh-CN"
        default: return rawValue
        }
    }

    public var nativeLabel: String {
        switch self {
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }

    public var shortCode: String {
        switch self {
        case .en: return "EN"
        case .zhHans: return "ZH"
        case .ja: return "JA"
        case .ko: return "KO"
        case .de: return "DE"
        case .fr: return "FR"
        case .es: return "ES"
        }
    }

    public func culturalNote(localeCode: String) -> String {
        MailMergeAiL10n.string("merge_ai.culture.\(rawValue)", localeCode: localeCode)
    }

    public static func uiTargetLanguage(localeCode: String) -> MailMergeAiLanguage {
        AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
    }

    public static func fromDetectedIdentifier(_ identifier: String?) -> MailMergeAiLanguage {
        guard let identifier, !identifier.isEmpty else { return .en }
        return parse(identifier) ?? .en
    }

    public static func parse(_ raw: String) -> MailMergeAiLanguage? {
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard !norm.isEmpty else { return nil }

        if norm == "en" || norm.hasPrefix("en-") || norm == "english" || norm == "英语" || norm == "英文" {
            return .en
        }
        if norm == "zh" || norm.hasPrefix("zh-") || norm == "cn" || norm == "chinese"
            || norm == "中文" || norm == "简体中文" || norm == "汉语" {
            return .zhHans
        }
        if norm == "ja" || norm == "jp" || norm.hasPrefix("ja-") || norm == "japanese" || norm == "日语" || norm == "日本語" {
            return .ja
        }
        if norm == "ko" || norm == "kr" || norm.hasPrefix("ko-") || norm == "korean" || norm == "韩语" || norm == "한국어" {
            return .ko
        }
        if norm == "de" || norm.hasPrefix("de-") || norm == "german" || norm == "deutsch" || norm == "德语" {
            return .de
        }
        if norm == "fr" || norm.hasPrefix("fr-") || norm == "french" || norm == "français" || norm == "francais" || norm == "法语" {
            return .fr
        }
        if norm == "es" || norm.hasPrefix("es-") || norm == "spanish" || norm == "español" || norm == "espanol" || norm == "西班牙语" {
            return .es
        }
        return nil
    }
}

/// Cultural tone preset for multilingual mail merge localization.
public enum MailMergeAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case executive
    case warm
    case concise
    case formal

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: return "briefcase"
        case .warm: return "heart"
        case .concise: return "bolt"
        case .formal: return "building.columns"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MailMergeAiL10n.string("merge_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .executive:
            return "Executive & decision-oriented: crisp value framing, respectful brevity, clear next step."
        case .warm:
            return "Warm & relationship-first: empathetic, welcoming, natural conversational polish."
        case .concise:
            return "Concise & scannable: minimal filler, short sentences, immediate clarity."
        case .formal:
            return "Formal business register: polite honorifics/pronouns (Keigo/Sie/Vous/Usted where appropriate) and structured closing."
        }
    }
}

/// Deterministic audit verifying verbatim preservation of every `{{variable}}` token.
public struct MailMergePlaceholderAudit: Codable, Sendable, Equatable, Hashable {
    public let expectedKeys: [String]
    public let missingKeys: [String]
    public let unexpectedKeys: [String]
    public let isValid: Bool

    public init(
        expectedKeys: [String],
        missingKeys: [String],
        unexpectedKeys: [String]
    ) {
        self.expectedKeys = expectedKeys
        self.missingKeys = missingKeys
        self.unexpectedKeys = unexpectedKeys
        self.isValid = missingKeys.isEmpty && unexpectedKeys.isEmpty
    }
}

/// Localized subject/body variant plus optional back-translation and audit status for one target language.
public struct MailMergeLocalizedVariant: Codable, Sendable, Equatable, Identifiable {
    public var id: String { language.rawValue }
    public let language: MailMergeAiLanguage
    public var tone: MailMergeAiTone
    public var localizedSubject: String
    public var localizedBody: String
    public var backTranslatedSubject: String?
    public var backTranslatedBody: String?
    public var placeholderAudit: MailMergePlaceholderAudit
    public var glossaryAppliedCount: Int
    public var fromCache: Bool
    public var isDemo: Bool
    public let generatedAtTs: Int64

    public init(
        language: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        localizedSubject: String,
        localizedBody: String,
        backTranslatedSubject: String? = nil,
        backTranslatedBody: String? = nil,
        placeholderAudit: MailMergePlaceholderAudit,
        glossaryAppliedCount: Int = 0,
        fromCache: Bool = false,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.language = language
        self.tone = tone
        self.localizedSubject = localizedSubject
        self.localizedBody = localizedBody
        self.backTranslatedSubject = backTranslatedSubject
        self.backTranslatedBody = backTranslatedBody
        self.placeholderAudit = placeholderAudit
        self.glossaryAppliedCount = glossaryAppliedCount
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// Language breakdown plan for the current Mail Merge recipient table.
public struct MailMergeAiBatchPlan: Codable, Sendable, Equatable {
    public let sourceLanguage: MailMergeAiLanguage
    public let recipientLanguages: [String: MailMergeAiLanguage]
    public let languageCounts: [MailMergeAiLanguage: Int]
    public let targetLanguages: [MailMergeAiLanguage]

    public init(
        sourceLanguage: MailMergeAiLanguage,
        recipientLanguages: [String: MailMergeAiLanguage],
        languageCounts: [MailMergeAiLanguage: Int],
        targetLanguages: [MailMergeAiLanguage]
    ) {
        self.sourceLanguage = sourceLanguage
        self.recipientLanguages = recipientLanguages
        self.languageCounts = languageCounts
        self.targetLanguages = targetLanguages
    }
}

/// Visual status for a language in the Studio rail.
public enum MailMergeVariantStatus: Sendable, Equatable {
    case source
    case pending
    case generating
    case ready
    case cached
    case warning
    case failed(String)
}
