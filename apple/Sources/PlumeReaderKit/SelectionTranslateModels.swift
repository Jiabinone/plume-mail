import Foundation
import PlumeModels

/// Represents a user-selected text excerpt inside the email reading canvas,
/// captured from WebKit's isolated `.defaultClient` script world or via keyboard fallback.
public struct ReaderTextSelection: Equatable, Sendable {
    public let text: String
    public let surroundingContext: String
    public let normalizedAnchorX: Double
    public let normalizedAnchorY: Double
    public let sourceMessageId: String?

    public init(
        text: String,
        surroundingContext: String = "",
        normalizedAnchorX: Double = 0.5,
        normalizedAnchorY: Double = 0.2,
        sourceMessageId: String? = nil
    ) {
        self.text = text
        self.surroundingContext = surroundingContext
        self.normalizedAnchorX = min(max(normalizedAnchorX, 0.0), 1.0)
        self.normalizedAnchorY = min(max(normalizedAnchorY, 0.0), 1.0)
        self.sourceMessageId = sourceMessageId
    }

    public func withSourceMessageId(_ messageId: String) -> ReaderTextSelection {
        ReaderTextSelection(
            text: text,
            surroundingContext: surroundingContext,
            normalizedAnchorX: normalizedAnchorX,
            normalizedAnchorY: normalizedAnchorY,
            sourceMessageId: messageId
        )
    }
}

/// Active mode for the Reader Selection Studio popover.
public enum SelectionAssistMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case translate
    case explain

    public var id: String { rawValue }
}

/// Visual presentation tier for the floating selection overlay.
public enum SelectionAssistPresentation: Equatable, Sendable {
    case hidden
    case compactBar
    case expandedCard
}

/// A single domain term, acronym, or contract/technical phrase unpacked by AI Explain.
public struct SelectionTermNote: Codable, Equatable, Sendable, Identifiable {
    public let term: String
    public let explanation: String

    public var id: String {
        "\(term.lowercased())|\(explanation.prefix(32))"
    }

    public init(term: String, explanation: String) {
        self.term = term
        self.explanation = explanation
    }
}

/// Result of an instant selection translation request.
public struct SelectionTranslateResult: Codable, Equatable, Sendable {
    public let sourceText: String
    public let translatedText: String
    public let targetLanguage: TranslationTargetLanguage
    public let fromCache: Bool
    public let isDemoFallback: Bool

    public init(
        sourceText: String,
        translatedText: String,
        targetLanguage: TranslationTargetLanguage,
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.targetLanguage = targetLanguage
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }
}

/// Result of a contextual AI explanation for a selected excerpt inside an email.
public struct SelectionExplainResult: Codable, Equatable, Sendable {
    public let translation: String
    public let contextualMeaning: String
    public let keyTerms: [SelectionTermNote]
    public let toneOrRiskNote: String?
    public let suggestedReplyAngle: String?
    public let targetLanguage: TranslationTargetLanguage
    public let fromCache: Bool
    public let isDemoFallback: Bool

    public init(
        translation: String,
        contextualMeaning: String,
        keyTerms: [SelectionTermNote] = [],
        toneOrRiskNote: String? = nil,
        suggestedReplyAngle: String? = nil,
        targetLanguage: TranslationTargetLanguage,
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.translation = translation
        self.contextualMeaning = contextualMeaning
        self.keyTerms = keyTerms
        self.toneOrRiskNote = toneOrRiskNote
        self.suggestedReplyAngle = suggestedReplyAngle
        self.targetLanguage = targetLanguage
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }
}

/// Load state for the expanded selection studio card.
public enum SelectionAssistLoadState: Equatable, Sendable {
    case idle
    case loading
    case translated(SelectionTranslateResult)
    case explained(SelectionExplainResult)
    case aiNotConfigured
    case failed(String)

    public var activeTranslationText: String? {
        switch self {
        case .translated(let result):
            return result.translatedText
        case .explained(let result):
            let trimmed = result.translation.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        default:
            return nil
        }
    }

    public var activeSuggestedReplyAngle: String? {
        if case .explained(let result) = self {
            return result.suggestedReplyAngle
        }
        return nil
    }

    public var isFromCache: Bool {
        switch self {
        case .translated(let result): result.fromCache
        case .explained(let result): result.fromCache
        default: false
        }
    }

    public var isDemoFallback: Bool {
        switch self {
        case .translated(let result): result.isDemoFallback
        case .explained(let result): result.isDemoFallback
        default: false
        }
    }
}

/// Codable payload persisted in SQLite via `translation.cache_get` / `translation.cache_set`.
public struct SelectionTranslateCachePayload: Codable, Equatable, Sendable {
    public let version: Int
    public let mode: SelectionAssistMode
    public let targetLanguageCode: String
    public let translation: String
    public let contextualMeaning: String?
    public let keyTerms: [SelectionTermNote]
    public let toneOrRiskNote: String?
    public let suggestedReplyAngle: String?
    public let cachedAtTs: Int64

    public init(
        version: Int = 1,
        mode: SelectionAssistMode,
        targetLanguageCode: String,
        translation: String,
        contextualMeaning: String? = nil,
        keyTerms: [SelectionTermNote] = [],
        toneOrRiskNote: String? = nil,
        suggestedReplyAngle: String? = nil,
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.version = version
        self.mode = mode
        self.targetLanguageCode = targetLanguageCode
        self.translation = translation
        self.contextualMeaning = contextualMeaning
        self.keyTerms = keyTerms
        self.toneOrRiskNote = toneOrRiskNote
        self.suggestedReplyAngle = suggestedReplyAngle
        self.cachedAtTs = cachedAtTs
    }

    public static func fromTranslate(_ result: SelectionTranslateResult) -> SelectionTranslateCachePayload {
        SelectionTranslateCachePayload(
            mode: .translate,
            targetLanguageCode: result.targetLanguage.rawValue,
            translation: result.translatedText
        )
    }

    public static func fromExplain(_ result: SelectionExplainResult) -> SelectionTranslateCachePayload {
        SelectionTranslateCachePayload(
            mode: .explain,
            targetLanguageCode: result.targetLanguage.rawValue,
            translation: result.translation,
            contextualMeaning: result.contextualMeaning,
            keyTerms: result.keyTerms,
            toneOrRiskNote: result.toneOrRiskNote,
            suggestedReplyAngle: result.suggestedReplyAngle
        )
    }

    public func toTranslateResult(sourceText: String) -> SelectionTranslateResult {
        SelectionTranslateResult(
            sourceText: sourceText,
            translatedText: translation,
            targetLanguage: TranslationTargetLanguage.from(code: targetLanguageCode),
            fromCache: true,
            isDemoFallback: false
        )
    }

    public func toExplainResult() -> SelectionExplainResult {
        SelectionExplainResult(
            translation: translation,
            contextualMeaning: contextualMeaning ?? "",
            keyTerms: keyTerms,
            toneOrRiskNote: toneOrRiskNote,
            suggestedReplyAngle: suggestedReplyAngle,
            targetLanguage: TranslationTargetLanguage.from(code: targetLanguageCode),
            fromCache: true,
            isDemoFallback: false
        )
    }
}
