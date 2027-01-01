import Foundation
import PlumeModels

/// Configuration options controlling boundary-safe quote trimming and disclaimer cleanup.
public struct QuoteCleanupOptions: Equatable, Hashable, Codable, Sendable {
    public var trimDeepQuotes: Bool
    public var maxQuoteDepth: Int {
        didSet {
            maxQuoteDepth = Self.clampDepth(maxQuoteDepth)
        }
    }
    public var stripLegalDisclaimers: Bool
    public var stripMobileFooters: Bool
    public var collapseExcessBlankLines: Bool
    public var insertOmissionMarker: Bool

    public init(
        trimDeepQuotes: Bool = true,
        maxQuoteDepth: Int = 1,
        stripLegalDisclaimers: Bool = true,
        stripMobileFooters: Bool = true,
        collapseExcessBlankLines: Bool = true,
        insertOmissionMarker: Bool = true
    ) {
        self.trimDeepQuotes = trimDeepQuotes
        self.maxQuoteDepth = Self.clampDepth(maxQuoteDepth)
        self.stripLegalDisclaimers = stripLegalDisclaimers
        self.stripMobileFooters = stripMobileFooters
        self.collapseExcessBlankLines = collapseExcessBlankLines
        self.insertOmissionMarker = insertOmissionMarker
    }

    public static func clampDepth(_ depth: Int) -> Int {
        min(3, max(1, depth))
    }
}

/// Categories of clutter detected inside the quoted email tail.
public enum QuoteCleanupFindingKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case deepQuote
    case legalDisclaimer
    case mobileFooter
    case excessBlankLines

    public var id: String { rawValue }
}

/// A single removable clutter block detected after the reply quote boundary.
public struct QuoteCleanupFinding: Identifiable, Equatable, Hashable, Codable, Sendable {
    public let id: String
    public let kind: QuoteCleanupFindingKind
    /// 1-indexed inclusive start line in the original draft text.
    public let startLine: Int
    /// 1-indexed inclusive end line in the original draft text.
    public let endLine: Int
    public let removedLineCount: Int
    public let preview: String

    public init(
        id: String,
        kind: QuoteCleanupFindingKind,
        startLine: Int,
        endLine: Int,
        removedLineCount: Int,
        preview: String
    ) {
        self.id = id
        self.kind = kind
        self.startLine = startLine
        self.endLine = endLine
        self.removedLineCount = removedLineCount
        self.preview = preview
    }
}

/// Result of analyzing and cleaning a compose draft body.
public struct QuoteCleanupResult: Equatable, Sendable {
    public let originalText: String
    public let cleanedText: String
    public let hasQuoteBoundary: Bool
    /// 0-indexed line index where the quoted tail begins, if found.
    public let quoteBoundaryLineIndex: Int?
    public let removedLineCount: Int
    public let removedCharCount: Int
    public let findings: [QuoteCleanupFinding]
    public let hasChanges: Bool

    public init(
        originalText: String,
        cleanedText: String,
        hasQuoteBoundary: Bool,
        quoteBoundaryLineIndex: Int? = nil,
        removedLineCount: Int,
        removedCharCount: Int,
        findings: [QuoteCleanupFinding]
    ) {
        self.originalText = originalText
        self.cleanedText = cleanedText
        self.hasQuoteBoundary = hasQuoteBoundary
        self.quoteBoundaryLineIndex = quoteBoundaryLineIndex
        self.removedLineCount = removedLineCount
        self.removedCharCount = removedCharCount
        self.findings = findings
        self.hasChanges = cleanedText != originalText
    }
}
