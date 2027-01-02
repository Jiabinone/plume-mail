import Foundation

/// Semantic compliance state of a glossary rule audited against the current email and translation.
public enum InlineGlossaryMatchStatus: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Translated text strictly contains the locked target term.
    case matchedTarget
    /// Rule preserves the original proper noun/brand and the translation keeps it verbatim.
    case preservedOriginal
    /// Source email contains the locked term, but the translation omitted or rewrote it.
    case drift

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .matchedTarget:
            return "checkmark.seal.fill"
        case .preservedOriginal:
            return "lock.fill"
        case .drift:
            return "exclamationmark.triangle.fill"
        }
    }

    public var cssClassSuffix: String { rawValue }
}

/// Lightweight highlight descriptor passed to `EmailWebView` DOM scripts and plain-text renderers.
public struct InlineGlossaryDescriptor: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let glossaryId: String
    public let sourceTerm: String
    public let expectedTarget: String
    public let preserveOriginal: Bool
    public let caseSensitive: Bool
    public let status: InlineGlossaryMatchStatus
    public let highlightToken: String
    public let note: String

    public init(
        id: String,
        glossaryId: String,
        sourceTerm: String,
        expectedTarget: String,
        preserveOriginal: Bool,
        caseSensitive: Bool,
        status: InlineGlossaryMatchStatus,
        highlightToken: String,
        note: String
    ) {
        self.id = id
        self.glossaryId = glossaryId
        self.sourceTerm = sourceTerm
        self.expectedTarget = expectedTarget
        self.preserveOriginal = preserveOriginal
        self.caseSensitive = caseSensitive
        self.status = status
        self.highlightToken = highlightToken
        self.note = note
    }
}

/// Full per-term audit item displayed in the reader glossary ribbon and inspector studio.
public struct InlineGlossaryTermAudit: Identifiable, Hashable, Sendable {
    public let id: String
    public let glossaryId: String
    public let sourceTerm: String
    public let targetTerm: String
    public let preserveOriginal: Bool
    public let note: String
    public let status: InlineGlossaryMatchStatus
    public let occurrenceCount: Int
    public let paragraphIndex: Int
    public let sourceParagraph: String
    public let translatedParagraph: String
    public let highlightToken: String
    public let isDemoSynthetic: Bool

    public var expectedDisplay: String {
        let trimmedTarget = targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        if preserveOriginal || trimmedTarget.isEmpty {
            return sourceTerm
        }
        return trimmedTarget
    }

    public init(
        glossaryId: String,
        sourceTerm: String,
        targetTerm: String,
        preserveOriginal: Bool,
        note: String,
        status: InlineGlossaryMatchStatus,
        occurrenceCount: Int,
        paragraphIndex: Int,
        sourceParagraph: String,
        translatedParagraph: String,
        highlightToken: String,
        isDemoSynthetic: Bool = false
    ) {
        self.id = glossaryId
        self.glossaryId = glossaryId
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.status = status
        self.occurrenceCount = occurrenceCount
        self.paragraphIndex = paragraphIndex
        self.sourceParagraph = sourceParagraph
        self.translatedParagraph = translatedParagraph
        self.highlightToken = highlightToken
        self.isDemoSynthetic = isDemoSynthetic
    }
}

/// Aggregate inline glossary audit report for the currently active reader message.
public struct InlineGlossaryAuditReport: Equatable, Sendable {
    public let items: [InlineGlossaryTermAudit]
    public let matchedCount: Int
    public let preservedCount: Int
    public let driftCount: Int
    public let descriptors: [InlineGlossaryDescriptor]

    public var totalCount: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }
    public var hasDemoSyntheticItems: Bool { items.contains(where: \.isDemoSynthetic) }

    public static let empty = InlineGlossaryAuditReport(
        items: [],
        matchedCount: 0,
        preservedCount: 0,
        driftCount: 0,
        descriptors: []
    )

    public init(
        items: [InlineGlossaryTermAudit],
        matchedCount: Int,
        preservedCount: Int,
        driftCount: Int,
        descriptors: [InlineGlossaryDescriptor]
    ) {
        self.items = items
        self.matchedCount = matchedCount
        self.preservedCount = preservedCount
        self.driftCount = driftCount
        self.descriptors = descriptors
    }
}

/// Click event sent from `EmailWebView` (`WKContentWorld.defaultClient`) when a user clicks a highlighted term.
public struct InlineGlossaryClickEvent: Equatable, Sendable {
    public let glossaryId: String
    public let matchedText: String
    public let paragraphExcerpt: String
    public let anchorX: Double
    public let anchorY: Double

    public init(
        glossaryId: String,
        matchedText: String,
        paragraphExcerpt: String,
        anchorX: Double,
        anchorY: Double
    ) {
        self.glossaryId = glossaryId
        self.matchedText = matchedText
        self.paragraphExcerpt = paragraphExcerpt
        self.anchorX = anchorX
        self.anchorY = anchorY
    }
}

/// Target instruction for scrolling and pulsing a specific highlighted term occurrence in `EmailWebView`.
public struct InlineGlossaryFocusTarget: Equatable, Sendable {
    public let glossaryId: String
    public let occurrenceIndex: Int
    public let nonce: Int

    public init(glossaryId: String, occurrenceIndex: Int, nonce: Int) {
        self.glossaryId = glossaryId
        self.occurrenceIndex = occurrenceIndex
        self.nonce = nonce
    }
}
