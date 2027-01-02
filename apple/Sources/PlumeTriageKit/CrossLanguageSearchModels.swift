import Foundation

/// A single cross-language search equivalent suggested for OR-group recall.
public struct CrossLanguageSearchSuggestion: Codable, Sendable, Identifiable, Equatable {
    public var id: String {
        "\(languageTag.uppercased()):\(term.lowercased())"
    }

    public var term: String
    public var languageTag: String
    public var isSelected: Bool

    public init(term: String, languageTag: String, isSelected: Bool = false) {
        self.term = term
        self.languageTag = languageTag
        self.isSelected = isSelected
    }
}

/// Origin of a cross-language search expansion result.
public enum CrossLanguageExpansionSource: String, Codable, Sendable, Equatable {
    case localDictionary
    case aiLive
    case demoFallback
}

/// Structured cross-language search expansion payload persisted in SQLite cache and rendered
/// in the message list search bar.
public struct CrossLanguageSearchExpansion: Codable, Sendable, Equatable {
    public var sourceTerm: String
    public var suggestions: [CrossLanguageSearchSuggestion]
    public var latencyMs: Int
    public var isDemoFallback: Bool
    public var fromCache: Bool
    public var source: CrossLanguageExpansionSource

    public init(
        sourceTerm: String,
        suggestions: [CrossLanguageSearchSuggestion],
        latencyMs: Int = 0,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        source: CrossLanguageExpansionSource = .localDictionary
    ) {
        self.sourceTerm = sourceTerm
        self.suggestions = suggestions
        self.latencyMs = latencyMs
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.source = source
    }
}
