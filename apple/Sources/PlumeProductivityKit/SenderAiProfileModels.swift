import Foundation
import PlumeModels

// MARK: - Per-Sender Translation Tone Preference

public enum SenderTranslationTonePreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case inherit
    case natural
    case businessFormal = "business_formal"
    case conciseExecutive = "concise_executive"
    case technicalLiteral = "technical_literal"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .inherit: "slider.horizontal.3"
        case .natural: "sparkles"
        case .businessFormal: "briefcase.fill"
        case .conciseExecutive: "bolt.fill"
        case .technicalLiteral: "chevron.left.forwardslash.chevron.right"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SenderAiProfileL10n.string("tone.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SenderAiProfileL10n.string("tone.\(rawValue).desc", localeCode: localeCode)
    }

    /// Maps per-sender tone preference to the streaming translation engine's `TranslationTone`.
    public var mappedTranslationTone: TranslationTone? {
        switch self {
        case .inherit: nil
        case .natural: .natural
        case .businessFormal, .conciseExecutive: .formal
        case .technicalLiteral: .technical
        }
    }

    public static func parse(_ raw: String?) -> SenderTranslationTonePreference {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "_")
            .lowercased()
        switch norm {
        case "natural", "idiomatic":
            return .natural
        case "business_formal", "businessformal", "formal", "honorific", "business":
            return .businessFormal
        case "concise_executive", "conciseexecutive", "concise", "executive", "brief":
            return .conciseExecutive
        case "technical_literal", "technicalliteral", "technical", "literal":
            return .technicalLiteral
        default:
            return .inherit
        }
    }
}

// MARK: - Brief Output Language Option

public enum SenderAiBriefOutputLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto
    case zhHans = "zh-Hans"
    case en
    case ja

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .auto: SenderAiProfileL10n.string("output_lang.auto", localeCode: localeCode)
        case .zhHans: SenderAiProfileL10n.string("output_lang.zh_hans", localeCode: localeCode)
        case .en: SenderAiProfileL10n.string("output_lang.en", localeCode: localeCode)
        case .ja: SenderAiProfileL10n.string("output_lang.ja", localeCode: localeCode)
        }
    }

    public func resolvedCode(appLocaleCode: String) -> String {
        switch self {
        case .auto:
            return SenderAiProfileL10n.resolvedLocaleCode(from: appLocaleCode)
        case .zhHans:
            return "zh-Hans"
        case .en:
            return "en"
        case .ja:
            return "ja"
        }
    }

    public var promptDescription: String {
        switch self {
        case .auto: "the user's interface language"
        case .zhHans: "Simplified Chinese (简体中文)"
        case .en: "English"
        case .ja: "Japanese (日本語)"
        }
    }

    public static func from(code: String) -> SenderAiBriefOutputLanguage {
        let norm = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if norm.hasPrefix("zh") { return .zhHans }
        if norm.hasPrefix("ja") { return .ja }
        if norm.hasPrefix("en") { return .en }
        return .auto
    }
}

// MARK: - Per-Sender Language & Tone Profile

public struct SenderLanguageProfile: Codable, Sendable, Equatable {
    public var senderAddr: String
    public var preferredTranslationTarget: String?
    public var preferredReplyLanguage: String?
    public var translationTone: SenderTranslationTonePreference
    public var autoTranslateForeign: Bool
    public var culturalEtiquetteNote: String
    public var updatedAtTs: Int64

    public init(
        senderAddr: String,
        preferredTranslationTarget: String? = nil,
        preferredReplyLanguage: String? = nil,
        translationTone: SenderTranslationTonePreference = .inherit,
        autoTranslateForeign: Bool = false,
        culturalEtiquetteNote: String = "",
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.senderAddr = SenderRelationshipEngine.normalizeEmail(senderAddr)
        self.preferredTranslationTarget = Self.normalizeLanguageCode(preferredTranslationTarget)
        self.preferredReplyLanguage = Self.normalizeLanguageCode(preferredReplyLanguage)
        self.translationTone = translationTone
        self.autoTranslateForeign = autoTranslateForeign
        self.culturalEtiquetteNote = culturalEtiquetteNote
        self.updatedAtTs = updatedAtTs
    }

    public var isCustomized: Bool {
        preferredTranslationTarget != nil
            || preferredReplyLanguage != nil
            || translationTone != .inherit
            || autoTranslateForeign
            || !culturalEtiquetteNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var resolvedTargetLanguage: TranslationTargetLanguage? {
        guard let preferredTranslationTarget else { return nil }
        return TranslationTargetLanguage.from(code: preferredTranslationTarget)
    }

    public var resolvedReplyLanguage: TranslationTargetLanguage? {
        guard let preferredReplyLanguage else { return nil }
        return TranslationTargetLanguage.from(code: preferredReplyLanguage)
    }

    public static func defaultProfile(for senderAddr: String) -> SenderLanguageProfile {
        SenderLanguageProfile(
            senderAddr: senderAddr,
            preferredTranslationTarget: nil,
            preferredReplyLanguage: nil,
            translationTone: .inherit,
            autoTranslateForeign: false,
            culturalEtiquetteNote: "",
            updatedAtTs: 0
        )
    }

    public static func normalizeLanguageCode(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.replacingOccurrences(of: "_", with: "-").lowercased()
        if lower == "auto" || lower == "inherit" || lower == "global" || lower == "default" {
            return nil
        }
        if lower == "zh" || lower.hasPrefix("zh-hans") || lower.hasPrefix("zh-cn") || lower.hasPrefix("zh-sg") {
            return "zh-Hans"
        }
        for candidate in TranslationTargetLanguage.allCases {
            if lower == candidate.rawValue.lowercased() || lower.hasPrefix(candidate.rawValue.lowercased() + "-") {
                return candidate.rawValue
            }
        }
        return trimmed
    }

    public static func displayName(forLanguageCode code: String?, localeCode: String) -> String {
        guard let normalized = normalizeLanguageCode(code) else {
            return SenderAiProfileL10n.string("lang.follow_global", localeCode: localeCode)
        }
        return TranslationTargetLanguage.from(code: normalized).nativeName
    }
}

// MARK: - AI Relationship Commitments & Brief

public enum SenderCommitmentOwner: String, Codable, Sendable, Equatable {
    case them
    case me

    public static func parse(_ raw: String?) -> SenderCommitmentOwner {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if norm == "me" || norm == "us" || norm == "self" || norm == "my" || norm == "sender_recipient" {
            return .me
        }
        return .them
    }
}

public struct SenderCommitmentItem: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var owner: SenderCommitmentOwner
    public var text: String
    public var dueHint: String?

    public init(
        id: String = UUID().uuidString,
        owner: SenderCommitmentOwner,
        text: String,
        dueHint: String? = nil
    ) {
        self.id = id
        self.owner = owner
        self.text = text
        self.dueHint = dueHint
    }
}

public struct SenderAiRelationshipBrief: Codable, Sendable, Equatable {
    public var senderAddr: String
    public var relationshipRole: String
    public var executiveSummary: String
    public var activeTopics: [String]
    public var openCommitments: [SenderCommitmentItem]
    public var communicationStyle: String
    public var culturalEtiquetteTip: String
    public var recommendedNextStep: String
    public var detectedLanguage: String
    public var suggestedReplyLanguage: String
    public var suggestedTone: SenderTranslationTonePreference
    public var analyzedMessageCount: Int
    public var outputLanguage: String
    public var generatedAtTs: Int64
    public var latencyMs: Int
    public var isDemoFallback: Bool
    public var fromCache: Bool

    public init(
        senderAddr: String,
        relationshipRole: String,
        executiveSummary: String,
        activeTopics: [String],
        openCommitments: [SenderCommitmentItem],
        communicationStyle: String,
        culturalEtiquetteTip: String,
        recommendedNextStep: String,
        detectedLanguage: String,
        suggestedReplyLanguage: String,
        suggestedTone: SenderTranslationTonePreference,
        analyzedMessageCount: Int,
        outputLanguage: String,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        latencyMs: Int = 0,
        isDemoFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.senderAddr = SenderRelationshipEngine.normalizeEmail(senderAddr)
        self.relationshipRole = relationshipRole
        self.executiveSummary = executiveSummary
        self.activeTopics = activeTopics
        self.openCommitments = openCommitments
        self.communicationStyle = communicationStyle
        self.culturalEtiquetteTip = culturalEtiquetteTip
        self.recommendedNextStep = recommendedNextStep
        self.detectedLanguage = detectedLanguage
        self.suggestedReplyLanguage = suggestedReplyLanguage
        self.suggestedTone = suggestedTone
        self.analyzedMessageCount = analyzedMessageCount
        self.outputLanguage = outputLanguage
        self.generatedAtTs = generatedAtTs
        self.latencyMs = latencyMs
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }
}
