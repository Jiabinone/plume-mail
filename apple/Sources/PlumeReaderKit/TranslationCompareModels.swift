import Foundation
import PlumeModels

/// Risk/attention tier for a cultural nuance or translation ambiguity hotspot.
public enum TranslationNuanceSeverity: String, Codable, Sendable, CaseIterable, Identifiable {
    case info
    case caution
    case critical

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .info: "info.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationCompareL10n.string("compare.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> TranslationNuanceSeverity {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "critical", "high", "danger", "risk":
            return .critical
        case "caution", "warning", "medium", "warn":
            return .caution
        default:
            return .info
        }
    }
}

/// A single decoded pragmatic cue, idiom, hedging phrase, or legal/numeric ambiguity.
public struct TranslationNuanceNote: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let sourcePhrase: String
    public let literalMeaning: String
    public let pragmaticIntent: String
    public let advice: String
    public let severity: TranslationNuanceSeverity

    public init(
        id: String = UUID().uuidString,
        sourcePhrase: String,
        literalMeaning: String,
        pragmaticIntent: String,
        advice: String,
        severity: TranslationNuanceSeverity
    ) {
        self.id = id
        self.sourcePhrase = sourcePhrase
        self.literalMeaning = literalMeaning
        self.pragmaticIntent = pragmaticIntent
        self.advice = advice
        self.severity = severity
    }
}

/// A domain term or proper noun surfaced for one-click locking into `TranslationGlossaryStore`.
public struct TranslationCandidateTerm: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let sourceTerm: String
    public let suggestedTarget: String
    public let preserveOriginal: Bool
    public let reason: String

    public init(
        id: String? = nil,
        sourceTerm: String,
        suggestedTarget: String,
        preserveOriginal: Bool,
        reason: String
    ) {
        self.id = id ?? sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.sourceTerm = sourceTerm
        self.suggestedTarget = suggestedTarget
        self.preserveOriginal = preserveOriginal
        self.reason = reason
    }
}

/// Aligned paragraph row comparing Original, Register A, and Register B side-by-side.
public struct TranslationCompareParagraph: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let original: String
    public let primaryTranslated: String
    public let alternateTranslated: String
    public let differsSignificantly: Bool

    public init(
        id: Int,
        original: String,
        primaryTranslated: String,
        alternateTranslated: String,
        differsSignificantly: Bool
    ) {
        self.id = id
        self.original = original
        self.primaryTranslated = primaryTranslated
        self.alternateTranslated = alternateTranslated
        self.differsSignificantly = differsSignificantly
    }
}

/// Provenance of the comparison report.
public enum TranslationCompareSource: String, Codable, Sendable, Equatable {
    case ai
    case localFallback = "local_fallback"

    public func localizedTitle(localeCode: String) -> String {
        TranslationCompareL10n.string("compare.source.\(rawValue)", localeCode: localeCode)
    }
}

/// Full multi-register comparison, cultural subtext decode, and term-lock report for one email.
public struct TranslationCompareReport: Codable, Sendable, Equatable {
    public let messageId: String
    public let targetLanguage: TranslationTargetLanguage
    public let primaryTone: TranslationTone
    public let alternateTone: TranslationTone
    public let primarySubject: String
    public let alternateSubject: String
    public let paragraphs: [TranslationCompareParagraph]
    public let toneReadout: String
    public let culturalSubtextSummary: String
    public let nuanceNotes: [TranslationNuanceNote]
    public let candidateTerms: [TranslationCandidateTerm]
    public let source: TranslationCompareSource

    public init(
        messageId: String,
        targetLanguage: TranslationTargetLanguage,
        primaryTone: TranslationTone,
        alternateTone: TranslationTone,
        primarySubject: String,
        alternateSubject: String,
        paragraphs: [TranslationCompareParagraph],
        toneReadout: String,
        culturalSubtextSummary: String,
        nuanceNotes: [TranslationNuanceNote],
        candidateTerms: [TranslationCandidateTerm],
        source: TranslationCompareSource
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.primaryTone = primaryTone
        self.alternateTone = alternateTone
        self.primarySubject = primarySubject
        self.alternateSubject = alternateSubject
        self.paragraphs = paragraphs
        self.toneReadout = toneReadout
        self.culturalSubtextSummary = culturalSubtextSummary
        self.nuanceNotes = nuanceNotes
        self.candidateTerms = candidateTerms
        self.source = source
    }

    public var significantDiffCount: Int {
        paragraphs.filter(\.differsSignificantly).count
    }

    public var criticalOrCautionCount: Int {
        nuanceNotes.filter { $0.severity == .critical || $0.severity == .caution }.count
    }

    public var hasSubjectDifference: Bool {
        let a = primarySubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = alternateSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        return !a.isEmpty && !b.isEmpty && a != b
    }
}

/// Output format for parallel bilingual export.
public enum BilingualExportStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case parallelMarkdownTable = "parallel_markdown_table"
    case interleavedBlocks = "interleaved_blocks"
    case plainTextDual = "plain_text_dual"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .parallelMarkdownTable: "tablecells"
        case .interleavedBlocks: "text.alignleft"
        case .plainTextDual: "doc.plaintext"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationCompareL10n.string("compare.export.style.\(rawValue)", localeCode: localeCode)
    }
}

/// Main studio tabs inside `TranslationCompareStudioSheetView`.
public enum TranslationCompareTab: String, Sendable, CaseIterable, Identifiable {
    case registerDiff = "register_diff"
    case culturalNuance = "cultural_nuance"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .registerDiff: "rectangle.split.2x1"
        case .culturalNuance: "sparkles.rectangle.stack"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationCompareL10n.string("compare.tab.\(rawValue)", localeCode: localeCode)
    }
}
