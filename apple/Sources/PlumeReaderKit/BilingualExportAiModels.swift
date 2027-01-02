import Foundation
import PlumeModels

/// Publication-grade page layout options for bilingual parallel print and dossier export.
public enum BilingualExportLayout: String, Codable, Sendable, CaseIterable, Identifiable {
    case sideBySide = "side_by_side"
    case interleaved = "interleaved"
    case translationFirstWithAppendix = "translation_first"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .sideBySide: "rectangle.split.2x1"
        case .interleaved: "text.alignleft"
        case .translationFirstWithAppendix: "doc.append"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        BilingualExportAiL10n.string("bilingual_export.layout.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        BilingualExportAiL10n.string("bilingual_export.layout.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Configurable export and privacy toggles for the Bilingual Parallel Print & Dossier Studio.
public struct BilingualExportOptions: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var layout: BilingualExportLayout
    public var includeExecutiveAbstract: Bool
    public var includeGlossaryFootnotes: Bool
    public var includeMetadataHeader: Bool
    public var stripPrivateRoutingHeaders: Bool

    public init(
        targetLanguage: TranslationTargetLanguage = .zhHans,
        layout: BilingualExportLayout = .sideBySide,
        includeExecutiveAbstract: Bool = true,
        includeGlossaryFootnotes: Bool = true,
        includeMetadataHeader: Bool = true,
        stripPrivateRoutingHeaders: Bool = true
    ) {
        self.targetLanguage = targetLanguage
        self.layout = layout
        self.includeExecutiveAbstract = includeExecutiveAbstract
        self.includeGlossaryFootnotes = includeGlossaryFootnotes
        self.includeMetadataHeader = includeMetadataHeader
        self.stripPrivateRoutingHeaders = stripPrivateRoutingHeaders
    }
}

/// A single structurally aligned source/translation paragraph pair with optional inline user override.
public struct BilingualExportParagraph: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let index: Int
    public let isHeading: Bool
    public let originalText: String
    public var translatedText: String
    public var editedTranslation: String?

    public init(
        id: String? = nil,
        index: Int,
        isHeading: Bool = false,
        originalText: String,
        translatedText: String,
        editedTranslation: String? = nil
    ) {
        self.id = id ?? "p-\(index)"
        self.index = index
        self.isHeading = isHeading
        self.originalText = originalText
        self.translatedText = translatedText
        self.editedTranslation = editedTranslation
    }

    public var effectiveTranslatedText: String {
        if let edited = editedTranslation?.trimmingCharacters(in: .whitespacesAndNewlines),
           !edited.isEmpty {
            return edited
        }
        return translatedText
    }

    public var isEdited: Bool {
        guard let edited = editedTranslation?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !edited.isEmpty && edited != translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Extracted or locked domain terminology entry rendered in the bilingual glossary footnote table.
public struct BilingualExportGlossaryTerm: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let sourceTerm: String
    public let translatedTerm: String
    public let note: String

    public init(
        id: String? = nil,
        sourceTerm: String,
        translatedTerm: String,
        note: String = ""
    ) {
        let normalizedKey = sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = id ?? (normalizedKey.isEmpty ? UUID().uuidString : "term-\(normalizedKey)")
        self.sourceTerm = sourceTerm
        self.translatedTerm = translatedTerm
        self.note = note
    }
}

/// Deterministic Fact-Guard discrepancy category for numeric/date/currency verification.
public enum BilingualExportFactKind: String, Codable, Sendable, CaseIterable {
    case number
    case currency
    case date
    case percentage

    public func localizedTitle(localeCode: String) -> String {
        BilingualExportAiL10n.string("bilingual_export.fact.kind.\(rawValue)", localeCode: localeCode)
    }
}

/// A Fact-Guard warning flagging a number, currency, date, or percentage missing or altered in translation.
public struct BilingualExportFactIssue: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let paragraphIndex: Int
    public let token: String
    public let kind: String

    public init(
        id: String? = nil,
        paragraphIndex: Int,
        token: String,
        kind: String
    ) {
        self.id = id ?? "fact-\(paragraphIndex)-\(kind)-\(token)"
        self.paragraphIndex = paragraphIndex
        self.token = token
        self.kind = kind
    }

    public var factKind: BilingualExportFactKind? {
        BilingualExportFactKind(rawValue: kind)
    }

    public func localizedKindTitle(localeCode: String) -> String {
        factKind?.localizedTitle(localeCode: localeCode) ?? kind
    }
}

/// Provenance of the generated bilingual export document.
public enum BilingualExportSource: String, Codable, Sendable, Equatable {
    case ai
    case demo
    case fallback

    public func localizedTitle(localeCode: String) -> String {
        BilingualExportAiL10n.string("bilingual_export.source.\(rawValue)", localeCode: localeCode)
    }
}

/// Complete bilingual parallel document payload ready for preview, Fact-Guard auditing, print, and export.
public struct BilingualExportDocument: Codable, Sendable, Equatable {
    public let messageId: String
    public var originalSubject: String
    public var translatedSubject: String
    public var detectedSourceLanguage: String
    public var targetLanguage: TranslationTargetLanguage
    public var originalAbstract: String
    public var translatedAbstract: String
    public var paragraphs: [BilingualExportParagraph]
    public var glossaryTerms: [BilingualExportGlossaryTerm]
    public var translatorNote: String
    public var factIssues: [BilingualExportFactIssue]
    public var isDemoFallback: Bool
    public var source: BilingualExportSource
    public var generatedAt: Date
    public var elapsedMs: Int?

    public init(
        messageId: String,
        originalSubject: String,
        translatedSubject: String,
        detectedSourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        originalAbstract: String,
        translatedAbstract: String,
        paragraphs: [BilingualExportParagraph],
        glossaryTerms: [BilingualExportGlossaryTerm],
        translatorNote: String,
        factIssues: [BilingualExportFactIssue],
        isDemoFallback: Bool = false,
        source: BilingualExportSource = .ai,
        generatedAt: Date = Date(),
        elapsedMs: Int? = nil
    ) {
        self.messageId = messageId
        self.originalSubject = originalSubject
        self.translatedSubject = translatedSubject
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.originalAbstract = originalAbstract
        self.translatedAbstract = translatedAbstract
        self.paragraphs = paragraphs
        self.glossaryTerms = glossaryTerms
        self.translatorNote = translatorNote
        self.factIssues = factIssues
        self.isDemoFallback = isDemoFallback
        self.source = source
        self.generatedAt = generatedAt
        self.elapsedMs = elapsedMs
    }
}
