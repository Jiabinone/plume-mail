import Foundation
import PlumeModels

/// Tone & register options for `/ai` bilingual snippet expansion.
public enum ComposeSlashAiTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case executive
    case warm
    case formal
    case concise

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .executive: "briefcase"
        case .warm: "face.smiling"
        case .formal: "building.columns"
        case .concise: "bolt"
        }
    }

    public var translationTone: TranslationTone {
        switch self {
        case .executive: .formal
        case .warm: .natural
        case .formal: .formal
        case .concise: .literal
        }
    }

    public var promptDirective: String {
        switch self {
        case .executive:
            "Executive business tone: crisp, confident, polished, and decision-oriented"
        case .warm:
            "Warm collaborative tone: approachable, courteous, appreciative, and natural"
        case .formal:
            "Formal protocol tone: restrained, respectful, and suitable for external legal or enterprise stakeholders"
        case .concise:
            "Concise high-density tone: clear action items, minimal filler, preserving every factual detail"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeSlashAiL10n.string("compose.slash.ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Target language selection for `/ai` bilingual expansion, including auto-detection from context.
public enum ComposeSlashAiTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var translationTargetLanguage: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public func resolvedTarget(
        detected: TranslationTargetLanguage,
        fallbackLocale: String
    ) -> TranslationTargetLanguage {
        if self == .auto {
            return detected
        }
        return translationTargetLanguage ?? TranslationTargetLanguage.from(code: fallbackLocale)
    }

    public func localizedTitle(localeCode: String) -> String {
        if self == .auto {
            return ComposeSlashAiL10n.string("compose.slash.ai.lang.auto", localeCode: localeCode)
        }
        return translationTargetLanguage?.nativeName ?? rawValue
    }
}

/// Insertion format into the compose body above the signature block.
public enum ComposeSlashAiInsertMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case targetOnly = "target_only"
    case bilingualStacked = "bilingual_stacked"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeSlashAiL10n.string("compose.slash.ai.insert.\(rawValue)", localeCode: localeCode)
    }
}

/// Source tab inside the Bilingual Snippet Expander Studio.
public enum ComposeSlashAiSourceMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case freeform
    case template

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeSlashAiL10n.string("compose.slash.ai.source.\(rawValue)", localeCode: localeCode)
    }
}

/// Trailing `/ai` or `/ai <intent>` command detected right above the signature block.
public struct ComposeSlashAiQuery: Sendable, Equatable {
    public let rawMatchRange: Range<String.Index>
    public let intentText: String
    public let isFreeformAiCommand: Bool

    public init(
        rawMatchRange: Range<String.Index>,
        intentText: String,
        isFreeformAiCommand: Bool = true
    ) {
        self.rawMatchRange = rawMatchRange
        self.intentText = intentText
        self.isFreeformAiCommand = isFreeformAiCommand
    }
}

/// Confidence level for an auto-filled `{{variable}}` suggestion.
public enum ComposeSlashVariableConfidence: String, Codable, Sendable, Equatable {
    case high
    case medium
    case inferred

    public func localizedTitle(localeCode: String) -> String {
        ComposeSlashAiL10n.string("compose.slash.ai.conf.\(rawValue)", localeCode: localeCode)
    }
}

/// Grounded suggestion for a `{{variable}}` placeholder extracted from compose/thread context.
public struct ComposeSlashVariableSuggestion: Codable, Sendable, Equatable, Identifiable {
    public var id: String { key.lowercased() }
    public let key: String
    public let suggestedValue: String
    public let sourceExcerpt: String
    public let confidence: ComposeSlashVariableConfidence
    public let isFactVerified: Bool

    public init(
        key: String,
        suggestedValue: String,
        sourceExcerpt: String,
        confidence: ComposeSlashVariableConfidence,
        isFactVerified: Bool = true
    ) {
        self.key = key
        self.suggestedValue = suggestedValue
        self.sourceExcerpt = sourceExcerpt
        self.confidence = confidence
        self.isFactVerified = isFactVerified
    }
}

/// Fact Guard verification summary comparing critical tokens between source & target text.
public struct ComposeSlashAiFactGuard: Codable, Sendable, Equatable {
    public let sourceFacts: [String]
    public let preservedFacts: [String]
    public let missingFacts: [String]
    public let isVerified: Bool

    public init(
        sourceFacts: [String],
        preservedFacts: [String],
        missingFacts: [String],
        isVerified: Bool? = nil
    ) {
        self.sourceFacts = sourceFacts
        self.preservedFacts = preservedFacts
        self.missingFacts = missingFacts
        self.isVerified = isVerified ?? missingFacts.isEmpty
    }
}

/// Complete expansion result rendered in the Bilingual Expander Studio and persisted in SQLite cache.
public struct ComposeSlashAiExpansionResult: Codable, Sendable, Equatable {
    public let sourceInput: String
    public let targetLanguage: TranslationTargetLanguage
    public let tone: ComposeSlashAiTone
    public let expandedTargetText: String
    public let backTranslationText: String
    public let variableSuggestions: [ComposeSlashVariableSuggestion]
    public let glossaryAppliedCount: Int
    public let factGuard: ComposeSlashAiFactGuard
    public let usedLiveAi: Bool
    public let fromCache: Bool
    public let isDemo: Bool

    public init(
        sourceInput: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeSlashAiTone,
        expandedTargetText: String,
        backTranslationText: String,
        variableSuggestions: [ComposeSlashVariableSuggestion] = [],
        glossaryAppliedCount: Int = 0,
        factGuard: ComposeSlashAiFactGuard,
        usedLiveAi: Bool,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.sourceInput = sourceInput
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.expandedTargetText = expandedTargetText
        self.backTranslationText = backTranslationText
        self.variableSuggestions = variableSuggestions
        self.glossaryAppliedCount = glossaryAppliedCount
        self.factGuard = factGuard
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// Preset shorthand intent chip shown in the `/ai` drawer and studio.
public struct ComposeSlashAiQuickIntent: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let prompt: String
    public let sfSymbol: String

    public init(id: String, label: String, prompt: String, sfSymbol: String) {
        self.id = id
        self.label = label
        self.prompt = prompt
        self.sfSymbol = sfSymbol
    }
}
