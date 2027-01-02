import Foundation
import PlumeModels

// MARK: - AI Lab Modes, Languages & Tones

public enum ReplyTemplateAiMode: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case generate = "generate"
    case translateVariant = "translate_variant"
    case rewriteTone = "rewrite_tone"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .generate: return "wand.and.stars"
        case .translateVariant: return "globe"
        case .rewriteTone: return "slider.horizontal.3"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReplyTemplateAiL10n.string("ai_lab.mode.\(rawValue)", localeCode: localeCode)
    }
}

public enum ReplyTemplateAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case zhCN = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var shortCode: String {
        switch self {
        case .zhCN: return "zh"
        case .en: return "en"
        case .ja: return "ja"
        case .ko: return "ko"
        case .de: return "de"
        case .fr: return "fr"
        case .es: return "es"
        }
    }

    public var nativeName: String {
        switch self {
        case .zhCN: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }

    public var flagBadge: String {
        shortCode.uppercased()
    }

    public var languageTag: String {
        "lang:\(shortCode)"
    }

    public func culturalRegisterNote(localeCode: String) -> String {
        ReplyTemplateAiL10n.string("ai_lab.culture.\(shortCode)", localeCode: localeCode)
    }

    public static func defaultGenerateLanguage(localeCode: String) -> ReplyTemplateAiLanguage {
        AppLanguage.from(code: localeCode) == .zhHans ? .zhCN : .en
    }

    public static func defaultTarget(for sourceText: String, localeCode: String) -> ReplyTemplateAiLanguage {
        var hasKana = false
        var hasHangul = false
        var hasHan = false

        for scalar in sourceText.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) {
                hasKana = true
                break
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) {
                hasHangul = true
                break
            } else if (0x4E00...0x9FFF).contains(v) {
                hasHan = true
            }
        }

        if hasKana || hasHangul || hasHan {
            return .en
        }
        return AppLanguage.from(code: localeCode) == .zhHans ? .zhCN : .ja
    }
}

public enum ReplyTemplateAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case concise = "concise"
    case diplomatic = "diplomatic"
    case executive = "executive"
    case warm = "warm"
    case support = "support"

    public var id: String { rawValue }

    public static let rewriteCases: [ReplyTemplateAiTone] = [.concise, .diplomatic, .executive, .warm]

    public var systemImage: String {
        switch self {
        case .concise: return "bolt"
        case .diplomatic: return "scale.3d"
        case .executive: return "briefcase"
        case .warm: return "heart"
        case .support: return "lifepreserver"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReplyTemplateAiL10n.string("ai_lab.tone.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Variable Integrity Audit & AI Output Payloads

public struct ReplyTemplateVariableAudit: Codable, Sendable, Equatable {
    public let expectedVariables: [String]
    public let preservedVariables: [String]
    public let missingVariables: [String]
    public let isFullyPreserved: Bool

    public init(
        expectedVariables: [String],
        preservedVariables: [String],
        missingVariables: [String]
    ) {
        self.expectedVariables = expectedVariables
        self.preservedVariables = preservedVariables
        self.missingVariables = missingVariables
        self.isFullyPreserved = missingVariables.isEmpty
    }
}

public struct ReplyTemplateAiGeneratedResult: Codable, Sendable, Equatable {
    public var title: String
    public var shortcut: String
    public var category: ReplyTemplateCategory
    public var body: String
    public var variables: [String]
    public var language: ReplyTemplateAiLanguage
    public var tone: ReplyTemplateAiTone
    public var isDemoFallback: Bool

    public init(
        title: String,
        shortcut: String,
        category: ReplyTemplateCategory,
        body: String,
        variables: [String],
        language: ReplyTemplateAiLanguage,
        tone: ReplyTemplateAiTone,
        isDemoFallback: Bool
    ) {
        self.title = title
        self.shortcut = shortcut
        self.category = category
        self.body = body
        self.variables = variables
        self.language = language
        self.tone = tone
        self.isDemoFallback = isDemoFallback
    }
}

public struct ReplyTemplateAiVariantResult: Codable, Sendable, Equatable {
    public var sourceTitle: String
    public var sourceBody: String
    public var translatedTitle: String
    public var translatedBody: String
    public var suggestedShortcut: String
    public var targetLanguage: ReplyTemplateAiLanguage
    public var languageTag: String
    public var variableAudit: ReplyTemplateVariableAudit
    public var culturalNote: String
    public var isDemoFallback: Bool

    public init(
        sourceTitle: String,
        sourceBody: String,
        translatedTitle: String,
        translatedBody: String,
        suggestedShortcut: String,
        targetLanguage: ReplyTemplateAiLanguage,
        languageTag: String,
        variableAudit: ReplyTemplateVariableAudit,
        culturalNote: String,
        isDemoFallback: Bool
    ) {
        self.sourceTitle = sourceTitle
        self.sourceBody = sourceBody
        self.translatedTitle = translatedTitle
        self.translatedBody = translatedBody
        self.suggestedShortcut = suggestedShortcut
        self.targetLanguage = targetLanguage
        self.languageTag = languageTag
        self.variableAudit = variableAudit
        self.culturalNote = culturalNote
        self.isDemoFallback = isDemoFallback
    }
}

public struct ReplyTemplateAiRewriteResult: Codable, Sendable, Equatable {
    public var originalBody: String
    public var rewrittenBody: String
    public var tone: ReplyTemplateAiTone
    public var variableAudit: ReplyTemplateVariableAudit
    public var deltaCharacters: Int
    public var isDemoFallback: Bool

    public init(
        originalBody: String,
        rewrittenBody: String,
        tone: ReplyTemplateAiTone,
        variableAudit: ReplyTemplateVariableAudit,
        deltaCharacters: Int,
        isDemoFallback: Bool
    ) {
        self.originalBody = originalBody
        self.rewrittenBody = rewrittenBody
        self.tone = tone
        self.variableAudit = variableAudit
        self.deltaCharacters = deltaCharacters
        self.isDemoFallback = isDemoFallback
    }
}

public struct ReplyTemplateAiScenarioPreset: Sendable, Identifiable, Equatable {
    public let id: String
    public let titleKey: String
    public let promptKey: String
    public let defaultCategory: ReplyTemplateCategory
    public let defaultTone: ReplyTemplateAiTone

    public init(
        id: String,
        titleKey: String,
        promptKey: String,
        defaultCategory: ReplyTemplateCategory,
        defaultTone: ReplyTemplateAiTone
    ) {
        self.id = id
        self.titleKey = titleKey
        self.promptKey = promptKey
        self.defaultCategory = defaultCategory
        self.defaultTone = defaultTone
    }
}
