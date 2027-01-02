import Foundation
import PlumeModels

// MARK: - Command Palette AI Translator Models

/// Rewriting tone presets supported in the `⌘K` Instant Bilingual AI Translator Studio.
public enum CommandPaletteAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case executive
    case natural
    case diplomatic
    case concise

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: "briefcase"
        case .natural: "sparkles"
        case .diplomatic: "bubble.left.and.bubble.right"
        case .concise: "bolt"
        }
    }

    public var rpcDirective: String {
        switch self {
        case .executive: "executive, polished, crisp business tone"
        case .natural: "natural, idiomatic, fluent"
        case .diplomatic: "diplomatic, warm, tactful, polite"
        case .concise: "concise, direct, minimal words"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CommandPaletteAiTranslatorL10n.string("palette_tr.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Parsed translator input separating an optional explicit target tag (e.g. `->ja`) from source text.
public struct CommandPaletteAiParsedInput: Equatable, Sendable {
    public let explicitTarget: TranslationTargetLanguage?
    public let text: String

    public init(explicitTarget: TranslationTargetLanguage?, text: String) {
        self.explicitTarget = explicitTarget
        self.text = text
    }
}

/// Result of an inline `⌘K` AI or demo translation, including glossary locks and Fact Guard verification.
public struct CommandPaletteAiTranslationResult: Codable, Sendable, Equatable {
    public var sourceText: String
    public var detectedSourceLanguage: TranslationTargetLanguage
    public var targetLanguage: TranslationTargetLanguage
    public var tone: CommandPaletteAiTone
    public var translatedText: String
    public var backTranslation: String?
    public var matchedGlossaryTerms: [String]
    public var missingFactTokens: [String]
    public var usedLiveAi: Bool
    public var fromCache: Bool
    public var generatedAt: Date

    public init(
        sourceText: String,
        detectedSourceLanguage: TranslationTargetLanguage,
        targetLanguage: TranslationTargetLanguage,
        tone: CommandPaletteAiTone,
        translatedText: String,
        backTranslation: String? = nil,
        matchedGlossaryTerms: [String] = [],
        missingFactTokens: [String] = [],
        usedLiveAi: Bool = false,
        fromCache: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.sourceText = sourceText
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.translatedText = translatedText
        self.backTranslation = backTranslation
        self.matchedGlossaryTerms = matchedGlossaryTerms
        self.missingFactTokens = missingFactTokens
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.generatedAt = generatedAt
    }
}

/// 24-hour SQLite KV cache wrapper for `⌘K` live translations.
public struct CommandPaletteAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: TimeInterval = 86_400

    public var cachedAt: Date
    public var result: CommandPaletteAiTranslationResult

    public init(cachedAt: Date = Date(), result: CommandPaletteAiTranslationResult) {
        self.cachedAt = cachedAt
        self.result = result
    }

    public func isExpired(relativeTo now: Date = Date()) -> Bool {
        now.timeIntervalSince(cachedAt) > Self.ttlSeconds
    }
}

/// Quick-start sample phrase displayed when `tr:` mode opens with empty input.
public struct CommandPaletteAiStarterSample: Identifiable, Equatable, Sendable {
    public let id: String
    public let text: String
    public let suggestedTarget: TranslationTargetLanguage

    public init(id: String, text: String, suggestedTarget: TranslationTargetLanguage) {
        self.id = id
        self.text = text
        self.suggestedTarget = suggestedTarget
    }

    public static let defaults: [CommandPaletteAiStarterSample] = [
        CommandPaletteAiStarterSample(
            id: "contract-signoff",
            text: "Tomorrow 10:00 AM contract sign-off ($18,500)",
            suggestedTarget: .zhHans
        ),
        CommandPaletteAiStarterSample(
            id: "compliance-audit",
            text: "请确认本周五前完成合规审计",
            suggestedTarget: .en
        ),
    ]
}
