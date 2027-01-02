import Foundation
import PlumeModels

/// Selective single-paragraph refinement preset inside the Bilingual Segment Refiner Studio.
public enum SegmentRefinementPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case moreLiteral = "more_literal"
    case executivePolish = "executive_polish"
    case plainLanguage = "plain_language"
    case culturalNote = "cultural_note"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .moreLiteral: "text.alignleft"
        case .executivePolish: "briefcase"
        case .plainLanguage: "text.bubble"
        case .culturalNote: "sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationSegmentRefinerL10n.string("refiner.preset.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        TranslationSegmentRefinerL10n.string("refiner.preset.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Filter mode for the segment workbench master list.
public enum SegmentFilterMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case all = "all"
    case driftWarnings = "drift_warnings"
    case edited = "edited"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: "list.bullet.rectangle"
        case .driftWarnings: "exclamationmark.triangle"
        case .edited: "pencil.line"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationSegmentRefinerL10n.string("refiner.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Per-paragraph numeric, currency, percentage, date, and code parity audit result.
public struct SegmentFactDrift: Codable, Sendable, Equatable {
    public var missingInTranslation: [String]
    public var extraInTranslation: [String]

    public init(
        missingInTranslation: [String] = [],
        extraInTranslation: [String] = []
    ) {
        self.missingInTranslation = missingInTranslation
        self.extraInTranslation = extraInTranslation
    }

    public var hasDrift: Bool {
        !missingInTranslation.isEmpty || !extraInTranslation.isEmpty
    }

    public var totalCount: Int {
        missingInTranslation.count + extraInTranslation.count
    }

    public static let clean = SegmentFactDrift()
}

/// Candidate terminology lock surfaced while refining a single paragraph.
public struct SuggestedGlossaryTerm: Identifiable, Codable, Sendable, Equatable {
    public var id: String {
        source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    public var source: String
    public var target: String
    public var preserveOriginal: Bool
    public var note: String

    public init(
        source: String,
        target: String = "",
        preserveOriginal: Bool = true,
        note: String = ""
    ) {
        self.source = source
        self.target = target
        self.preserveOriginal = preserveOriginal
        self.note = note
    }
}

/// Editable aligned paragraph inside `TranslationSegmentRefinerSheetView`.
public struct EditableTranslationSegment: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public var original: String
    public var initialTranslated: String
    public var currentTranslated: String
    public var culturalNote: String?
    public var isRefining: Bool
    public var isEdited: Bool
    public var factDrift: SegmentFactDrift
    public var glossaryHits: [String]
    public var suggestedTerms: [SuggestedGlossaryTerm]
    public var lastAppliedPreset: SegmentRefinementPreset?

    public init(
        id: Int,
        original: String,
        initialTranslated: String,
        currentTranslated: String,
        culturalNote: String? = nil,
        isRefining: Bool = false,
        isEdited: Bool = false,
        factDrift: SegmentFactDrift = .clean,
        glossaryHits: [String] = [],
        suggestedTerms: [SuggestedGlossaryTerm] = [],
        lastAppliedPreset: SegmentRefinementPreset? = nil
    ) {
        self.id = id
        self.original = original
        self.initialTranslated = initialTranslated
        self.currentTranslated = currentTranslated
        self.culturalNote = culturalNote
        self.isRefining = isRefining
        self.isEdited = isEdited
        self.factDrift = factDrift
        self.glossaryHits = glossaryHits
        self.suggestedTerms = suggestedTerms
        self.lastAppliedPreset = lastAppliedPreset
    }

    public var hasModifiedText: Bool {
        currentTranslated.trimmingCharacters(in: .whitespacesAndNewlines)
            != initialTranslated.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Result returned by `ai.complete_text` (or `--demo` fallback) for a single refined paragraph.
public struct SegmentRefinementResult: Codable, Sendable, Equatable {
    public var refinedText: String
    public var culturalNote: String?
    public var suggestedTerms: [SuggestedGlossaryTerm]
    public var usedDemoFallback: Bool

    public init(
        refinedText: String,
        culturalNote: String? = nil,
        suggestedTerms: [SuggestedGlossaryTerm] = [],
        usedDemoFallback: Bool = false
    ) {
        self.refinedText = refinedText
        self.culturalNote = culturalNote
        self.suggestedTerms = suggestedTerms
        self.usedDemoFallback = usedDemoFallback
    }
}
