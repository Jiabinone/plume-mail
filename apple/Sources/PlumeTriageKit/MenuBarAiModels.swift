import Foundation
import PlumeModels

/// Target language selection for Menu Bar AI Micro-Digest and inline bilingual subject translation.
public enum MenuBarAiTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"

    public var id: String { rawValue }

    public var shortTag: String {
        switch self {
        case .auto: "AUTO"
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        }
    }

    public func displayLabel(localeCode: String) -> String {
        switch self {
        case .auto:
            return MenuBarAiL10n.string("menubar.ai.lang.auto", localeCode: localeCode)
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        case .ja:
            return "日本語"
        case .ko:
            return "한국어"
        case .de:
            return "Deutsch"
        case .fr:
            return "Français"
        }
    }

    public func resolvedTargetLanguage(for localeCode: String) -> TranslationTargetLanguage {
        switch self {
        case .auto:
            return MenuBarAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? .zhHans : .en
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .ja:
            return .ja
        case .ko:
            return .ko
        case .de:
            return .de
        case .fr:
            return .fr
        }
    }

    public func resolvedTag(for localeCode: String) -> String {
        switch self {
        case .auto:
            return MenuBarAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "ZH" : "EN"
        default:
            return shortTag
        }
    }

    public func aiLanguageCode(for localeCode: String) -> String {
        resolvedTargetLanguage(for: localeCode).aiLanguageCode
    }

    public static func from(languageTag: String) -> MenuBarAiTargetLanguage {
        let normalized = languageTag.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch normalized {
        case "ZH", "ZH-HANS", "ZH-CN", "ZH-SG":
            return .zhHans
        case "EN":
            return .en
        case "JA":
            return .ja
        case "KO":
            return .ko
        case "DE":
            return .de
        case "FR":
            return .fr
        default:
            return .auto
        }
    }
}

/// Reply tone presets for Menu Bar Cross-Language Quick Reply.
public enum MenuBarAiReplyTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case concise = "concise"
    case warm = "warm"
    case formal = "formal"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        MenuBarAiL10n.string("menubar.ai.reply.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Cached or freshly translated subject line for a single Menu Bar triage row.
public struct MenuBarAiRowTranslation: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(messageId)|\(targetLanguageTag)" }
    public let messageId: String
    public let sourceLanguageTag: String
    public let targetLanguageTag: String
    public let translatedSubject: String
    public let isFromCache: Bool

    public var badgeText: String {
        "\(sourceLanguageTag)→\(targetLanguageTag)"
    }

    public init(
        messageId: String,
        sourceLanguageTag: String,
        targetLanguageTag: String,
        translatedSubject: String,
        isFromCache: Bool = false
    ) {
        self.messageId = messageId
        self.sourceLanguageTag = sourceLanguageTag
        self.targetLanguageTag = targetLanguageTag
        self.translatedSubject = translatedSubject
        self.isFromCache = isFromCache
    }

    public func markedFromCache(_ fromCache: Bool) -> MenuBarAiRowTranslation {
        MenuBarAiRowTranslation(
            messageId: messageId,
            sourceLanguageTag: sourceLanguageTag,
            targetLanguageTag: targetLanguageTag,
            translatedSubject: translatedSubject,
            isFromCache: fromCache
        )
    }
}

/// Overall urgency classification for the Menu Bar AI unread micro-digest.
public enum MenuBarAiPriorityUrgency: String, Codable, Sendable, CaseIterable {
    case high = "high"
    case medium = "medium"
    case low = "low"

    public func localizedTitle(localeCode: String) -> String {
        MenuBarAiL10n.string("menubar.ai.urgency.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> MenuBarAiPriorityUrgency? {
        guard let raw else { return nil }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "high", "urgent", "critical": return .high
        case "medium", "normal", "moderate": return .medium
        case "low", "calm", "info": return .low
        default: return nil
        }
    }
}

/// Compact AI catch-up digest displayed at the top of the Menu Bar triage list.
public struct MenuBarAiMicroDigest: Codable, Sendable, Equatable {
    public let headline: String
    public let summary: String
    public let urgentCount: Int
    public let topPickMessageId: String?
    public let topPickSender: String?
    public let topPickSubject: String?
    public let topPickReason: String?
    public let urgency: MenuBarAiPriorityUrgency
    public let targetLanguage: MenuBarAiTargetLanguage
    public let isAiGenerated: Bool
    public let isDemo: Bool
    public let generatedAt: Date

    public init(
        headline: String,
        summary: String,
        urgentCount: Int,
        topPickMessageId: String?,
        topPickSender: String? = nil,
        topPickSubject: String? = nil,
        topPickReason: String?,
        urgency: MenuBarAiPriorityUrgency,
        targetLanguage: MenuBarAiTargetLanguage,
        isAiGenerated: Bool,
        isDemo: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.headline = headline
        self.summary = summary
        self.urgentCount = urgentCount
        self.topPickMessageId = topPickMessageId
        self.topPickSender = topPickSender
        self.topPickSubject = topPickSubject
        self.topPickReason = topPickReason
        self.urgency = urgency
        self.targetLanguage = targetLanguage
        self.isAiGenerated = isAiGenerated
        self.isDemo = isDemo
        self.generatedAt = generatedAt
    }
}

/// Generated cross-language reply draft with optional back-translation verification.
public struct MenuBarAiQuickReplyDraft: Codable, Sendable, Equatable {
    public let messageId: String
    public let senderLanguageTag: String
    public let senderLanguageLabel: String
    public let tone: MenuBarAiReplyTone
    public let replySubject: String
    public let replyBody: String
    public let backTranslation: String?
    public let backTranslationLanguageTag: String?
    public let isAiGenerated: Bool
    public let isDemo: Bool

    public init(
        messageId: String,
        senderLanguageTag: String,
        senderLanguageLabel: String,
        tone: MenuBarAiReplyTone,
        replySubject: String,
        replyBody: String,
        backTranslation: String?,
        backTranslationLanguageTag: String? = nil,
        isAiGenerated: Bool,
        isDemo: Bool = false
    ) {
        self.messageId = messageId
        self.senderLanguageTag = senderLanguageTag
        self.senderLanguageLabel = senderLanguageLabel
        self.tone = tone
        self.replySubject = replySubject
        self.replyBody = replyBody
        self.backTranslation = backTranslation
        self.backTranslationLanguageTag = backTranslationLanguageTag
        self.isAiGenerated = isAiGenerated
        self.isDemo = isDemo
    }
}
