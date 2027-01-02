import Foundation
import PlumeModels

// MARK: - Split Column Ratio

/// Horizontal column width presets for the Synchronized Side-by-Side Bilingual Split Studio.
public enum ParallelSplitRatio: String, Codable, Sendable, CaseIterable, Identifiable {
    case targetWide60 = "40_60"
    case balanced50 = "50_50"
    case sourceWide60 = "60_40"

    public var id: String { rawValue }

    public var leftFraction: Double {
        switch self {
        case .targetWide60: 0.40
        case .balanced50: 0.50
        case .sourceWide60: 0.60
        }
    }

    public var rightFraction: Double {
        1.0 - leftFraction
    }

    public var badgeLabel: String {
        switch self {
        case .targetWide60: "40/60"
        case .balanced50: "50/50"
        case .sourceWide60: "60/40"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ParallelSplitReaderL10n.string("split.ratio.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Register Rewrite Presets

/// Register and stylistic rewrite presets for streaming single-paragraph re-translation.
public enum ParallelSplitRegisterPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case literal
    case executive
    case plain
    case diplomatic

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .literal: "equal.square"
        case .executive: "briefcase"
        case .plain: "text.bubble"
        case .diplomatic: "hand.wave"
        }
    }

    public var promptDirective: String {
        switch self {
        case .literal:
            "Faithful literal translation preserving clause structure, conditionals, qualifiers, numbers, and dates with zero embellishment."
        case .executive:
            "Crisp executive business register: concise, decisive, boardroom-ready phrasing while keeping every factual detail intact."
        case .plain:
            "Plain, clear, everyday phrasing easy to scan quickly without jargon overload while preserving all numbers and commitments."
        case .diplomatic:
            "Polite, warm, diplomatic register preserving subtle hedging, softeners, and relationship-safe phrasing."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ParallelSplitReaderL10n.string("split.register.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ParallelSplitReaderL10n.string("split.register.\(rawValue).desc", localeCode: localeCode)
    }
}

// MARK: - Paragraph Pair & Deck Snapshot

/// One horizontally aligned original/translated paragraph pair in the Split Reader deck.
public struct ParallelSplitParagraphPair: Identifiable, Hashable, Codable, Sendable {
    public let index: Int
    public let original: String
    public var translated: String
    public let initialTranslated: String
    public var matchedGlossaryTerms: [String]
    public var isEdited: Bool

    public var id: Int { index }
    public var displayIndex: Int { index + 1 }

    public var hasTranslation: Bool {
        !translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var canRevert: Bool {
        isEdited && translated != initialTranslated
    }

    public init(
        index: Int,
        original: String,
        translated: String,
        initialTranslated: String? = nil,
        matchedGlossaryTerms: [String] = [],
        isEdited: Bool = false
    ) {
        self.index = index
        self.original = original
        self.translated = translated
        self.initialTranslated = initialTranslated ?? translated
        self.matchedGlossaryTerms = matchedGlossaryTerms
        self.isEdited = isEdited
    }
}

/// Complete paragraph-paired snapshot loaded into the Split Reader Studio.
public struct ParallelSplitDeckSnapshot: Equatable, Sendable {
    public let sourceLanguageCode: String?
    public let targetLanguage: TranslationTargetLanguage
    public let translatedSubject: String
    public let pairs: [ParallelSplitParagraphPair]
    public let hasActiveTranslation: Bool
    public let isDemoSynthetic: Bool

    public init(
        sourceLanguageCode: String?,
        targetLanguage: TranslationTargetLanguage,
        translatedSubject: String,
        pairs: [ParallelSplitParagraphPair],
        hasActiveTranslation: Bool,
        isDemoSynthetic: Bool = false
    ) {
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.pairs = pairs
        self.hasActiveTranslation = hasActiveTranslation
        self.isDemoSynthetic = isDemoSynthetic
    }
}

// MARK: - Sentence-Level Alignment & Omission Risk

/// Severity level indicating whether conditional clauses, numbers, dates, or softeners drifted.
public enum ParallelAlignmentOmissionRisk: String, Codable, Sendable, CaseIterable, Identifiable {
    case none
    case minor
    case attention

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .none: "checkmark.seal.fill"
        case .minor: "info.circle.fill"
        case .attention: "exclamationmark.triangle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ParallelSplitReaderL10n.string("split.risk.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> ParallelAlignmentOmissionRisk {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "attention", "high", "warning", "risk":
            return .attention
        case "minor", "low", "subtle", "caution":
            return .minor
        default:
            return .none
        }
    }
}

/// One aligned source/target sentence pair with nuance commentary and omission risk tag.
public struct ParallelSentenceAlignmentItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let sentenceIndex: Int
    public let sourceSentence: String
    public let translatedSentence: String
    public let nuanceNote: String
    public let omissionRisk: ParallelAlignmentOmissionRisk

    public init(
        id: String? = nil,
        sentenceIndex: Int,
        sourceSentence: String,
        translatedSentence: String,
        nuanceNote: String,
        omissionRisk: ParallelAlignmentOmissionRisk = .none
    ) {
        self.id = id ?? "sent-\(sentenceIndex)"
        self.sentenceIndex = sentenceIndex
        self.sourceSentence = sourceSentence
        self.translatedSentence = translatedSentence
        self.nuanceNote = nuanceNote
        self.omissionRisk = omissionRisk
    }
}

/// Structured sentence alignment report produced by streaming AI analysis for a paragraph.
public struct ParallelParagraphAlignmentReport: Hashable, Codable, Sendable {
    public let paragraphIndex: Int
    public let summaryNote: String
    public let items: [ParallelSentenceAlignmentItem]
    public let overallRisk: ParallelAlignmentOmissionRisk
    public let isDemo: Bool

    public init(
        paragraphIndex: Int,
        summaryNote: String,
        items: [ParallelSentenceAlignmentItem],
        overallRisk: ParallelAlignmentOmissionRisk,
        isDemo: Bool = false
    ) {
        self.paragraphIndex = paragraphIndex
        self.summaryNote = summaryNote
        self.items = items
        self.overallRisk = overallRisk
        self.isDemo = isDemo
    }
}

// MARK: - Parallel Export Formats

/// Clipboard export format for parallel bilingual paragraphs.
public enum ParallelSplitExportFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case markdownTable = "markdown_table"
    case tsv = "tsv"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .markdownTable: "tablecells"
        case .tsv: "doc.plaintext"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ParallelSplitReaderL10n.string("split.export.\(rawValue)", localeCode: localeCode)
    }
}
