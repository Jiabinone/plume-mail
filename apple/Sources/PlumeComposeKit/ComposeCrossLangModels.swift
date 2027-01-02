import Foundation
import PlumeModels

/// Cultural & business etiquette register for cross-language email composition.
public enum ComposeCulturalRegister: String, Codable, Sendable, CaseIterable, Identifiable {
    case formal = "formal"
    case warm = "warm"
    case diplomatic = "diplomatic"
    case concise = "concise"
    case localEtiquette = "local_etiquette"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .formal: return "building.columns"
        case .warm: return "face.smiling"
        case .diplomatic: return "hands.sparkles"
        case .concise: return "bolt"
        case .localEtiquette: return "globe.asia.australia"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeCrossLangL10n.string("compose.crosslang.register.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeCrossLangL10n.string("compose.crosslang.register.\(rawValue).sub", localeCode: localeCode)
    }

    /// Optional target-language-specific etiquette callout when `.localEtiquette` is active.
    public func localizedEtiquetteTag(for target: TranslationTargetLanguage, localeCode: String) -> String? {
        guard self == .localEtiquette else { return nil }
        switch target {
        case .ja:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.ja", localeCode: localeCode)
        case .de:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.de", localeCode: localeCode)
        case .fr:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.fr", localeCode: localeCode)
        case .ko:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.ko", localeCode: localeCode)
        case .es:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.es", localeCode: localeCode)
        case .zhHans:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.zh", localeCode: localeCode)
        case .en:
            return ComposeCrossLangL10n.string("compose.crosslang.etiquette.en", localeCode: localeCode)
        }
    }
}

/// Result of AI back-translating the target-language draft back into the author's native language.
public struct ComposeBackTranslationVerification: Sendable, Equatable {
    public let backTargetLanguage: TranslationTargetLanguage
    public let backTranslatedSubject: String?
    public let backTranslatedBody: String
    public let factCheckWarnings: [String]
    public let isDemo: Bool

    public init(
        backTargetLanguage: TranslationTargetLanguage,
        backTranslatedSubject: String?,
        backTranslatedBody: String,
        factCheckWarnings: [String],
        isDemo: Bool = false
    ) {
        self.backTargetLanguage = backTargetLanguage
        self.backTranslatedSubject = backTranslatedSubject
        self.backTranslatedBody = backTranslatedBody
        self.factCheckWarnings = factCheckWarnings
        self.isDemo = isDemo
    }
}

/// Detected mismatch between the incoming email's language and the user's current drafting language.
public struct ComposeReplyLanguageMismatch: Sendable, Equatable {
    public let recipientLanguage: TranslationTargetLanguage
    public let draftLanguage: TranslationTargetLanguage

    public var dismissKey: String {
        "\(recipientLanguage.rawValue)->\(draftLanguage.rawValue)"
    }

    public init(
        recipientLanguage: TranslationTargetLanguage,
        draftLanguage: TranslationTargetLanguage
    ) {
        self.recipientLanguage = recipientLanguage
        self.draftLanguage = draftLanguage
    }
}

/// View-layer presentation payload for the Cross-Language Verify Studio drawer.
public struct ComposeCrossLangPreviewData: Sendable, Equatable {
    public let engine: TranslationEngine
    public let isLocalAI: Bool
    public let endpointHost: String
    public let targetLanguage: TranslationTargetLanguage
    public let culturalRegister: ComposeCulturalRegister
    public let originalSubject: String
    public let originalBody: String
    public let translatedSubject: String?
    public let translatedBody: String
    public let factCheckWarnings: [String]
    public let isDemoTranslation: Bool

    public init(
        engine: TranslationEngine,
        isLocalAI: Bool,
        endpointHost: String,
        targetLanguage: TranslationTargetLanguage,
        culturalRegister: ComposeCulturalRegister,
        originalSubject: String,
        originalBody: String,
        translatedSubject: String?,
        translatedBody: String,
        factCheckWarnings: [String],
        isDemoTranslation: Bool = false
    ) {
        self.engine = engine
        self.isLocalAI = isLocalAI
        self.endpointHost = endpointHost
        self.targetLanguage = targetLanguage
        self.culturalRegister = culturalRegister
        self.originalSubject = originalSubject
        self.originalBody = originalBody
        self.translatedSubject = translatedSubject
        self.translatedBody = translatedBody
        self.factCheckWarnings = factCheckWarnings
        self.isDemoTranslation = isDemoTranslation
    }
}
