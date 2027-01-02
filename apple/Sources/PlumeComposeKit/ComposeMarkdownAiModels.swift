import Foundation
import PlumeModels

/// Preview display modes available in the Compose Markdown split-preview pane.
public enum ComposeMarkdownPreviewMode: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case source
    case translated
    case interleavedBilingual = "interleaved_bilingual"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .source: return "doc.plaintext"
        case .translated: return "character.book.closed"
        case .interleavedBilingual: return "rectangle.split.2x1"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeMarkdownAiL10n.string("compose_md_ai.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Register / tone presets for Markdown bilingual translation & polish.
public enum ComposeMarkdownAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case executive
    case technical
    case warm
    case concise

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeMarkdownAiL10n.string("compose_md_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptInstruction: String {
        switch self {
        case .executive:
            return "Executive leadership tone: crisp, decisive, outcome-focused, polite, and scannable."
        case .technical:
            return "Technical engineering tone: precise terminology, accurate architecture/API phrasing, zero fluff."
        case .warm:
            return "Warm partner/client tone: collaborative, courteous, natural, and clear."
        case .concise:
            return "Concise action-first tone: short sentences, direct verbs, minimal filler."
        }
    }
}

/// Logical Markdown AST block kind produced by `ComposeMarkdownAiEngine.segmentMarkdownBlocks`.
public enum ComposeMarkdownBlockKind: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case heading
    case paragraph
    case listItem = "list_item"
    case blockquote
    case codeBlock = "code_block"
    case table
    case divider

    public var sfSymbol: String {
        switch self {
        case .heading: return "number"
        case .paragraph: return "text.alignleft"
        case .listItem: return "list.bullet"
        case .blockquote: return "text.quote"
        case .codeBlock: return "chevron.left.forwardslash.chevron.right"
        case .table: return "tablecells"
        case .divider: return "minus"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeMarkdownAiL10n.string("compose_md_ai.block.\(rawValue)", localeCode: localeCode)
    }
}

/// Paired source and localized Markdown block, keeping code blocks frozen verbatim.
public struct ComposeMarkdownBlockPair: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: Int
    public let kind: ComposeMarkdownBlockKind
    public let sourceMarkdown: String
    public var translatedMarkdown: String
    public let isFrozenLiteral: Bool

    public init(
        id: Int,
        kind: ComposeMarkdownBlockKind,
        sourceMarkdown: String,
        translatedMarkdown: String,
        isFrozenLiteral: Bool
    ) {
        self.id = id
        self.kind = kind
        self.sourceMarkdown = sourceMarkdown
        self.translatedMarkdown = translatedMarkdown
        self.isFrozenLiteral = isFrozenLiteral
    }
}

/// Deterministic integrity verification across code fences, headings, URLs, and numeric facts.
public struct ComposeMarkdownIntegrityReport: Codable, Sendable, Equatable, Hashable {
    public let sourceCodeFenceCount: Int
    public let translatedCodeFenceCount: Int
    public let preservedUrlCount: Int
    public let totalSourceUrlCount: Int
    public let missingUrls: [String]
    public let preservedNumberCount: Int
    public let totalSourceNumberCount: Int
    public let missingNumbers: [String]
    public let sourceHeadingCount: Int
    public let translatedHeadingCount: Int
    public let isClean: Bool

    public init(
        sourceCodeFenceCount: Int,
        translatedCodeFenceCount: Int,
        preservedUrlCount: Int,
        totalSourceUrlCount: Int,
        missingUrls: [String],
        preservedNumberCount: Int,
        totalSourceNumberCount: Int,
        missingNumbers: [String],
        sourceHeadingCount: Int = 0,
        translatedHeadingCount: Int = 0,
        isClean: Bool? = nil
    ) {
        self.sourceCodeFenceCount = sourceCodeFenceCount
        self.translatedCodeFenceCount = translatedCodeFenceCount
        self.preservedUrlCount = preservedUrlCount
        self.totalSourceUrlCount = totalSourceUrlCount
        self.missingUrls = missingUrls
        self.preservedNumberCount = preservedNumberCount
        self.totalSourceNumberCount = totalSourceNumberCount
        self.missingNumbers = missingNumbers
        self.sourceHeadingCount = sourceHeadingCount
        self.translatedHeadingCount = translatedHeadingCount
        if let isClean {
            self.isClean = isClean
        } else {
            self.isClean = sourceCodeFenceCount == translatedCodeFenceCount
                && missingUrls.isEmpty
                && missingNumbers.isEmpty
                && sourceHeadingCount == translatedHeadingCount
        }
    }

    public var issueCount: Int {
        var count = missingUrls.count + missingNumbers.count
        if sourceCodeFenceCount != translatedCodeFenceCount { count += 1 }
        if sourceHeadingCount != translatedHeadingCount { count += 1 }
        return count
    }
}

/// Provenance of a `ComposeMarkdownAiResult`.
public enum ComposeMarkdownAiSource: String, Codable, Sendable, Equatable, Hashable {
    case ai
    case localFallback = "local_fallback"
}

/// Full structured output of the Markdown Bilingual Translator Studio.
public struct ComposeMarkdownAiResult: Codable, Sendable, Equatable, Hashable {
    public let targetLanguage: TranslationTargetLanguage
    public let tone: ComposeMarkdownAiTone
    public let translatedMarkdown: String
    public let interleavedMarkdown: String
    public let blockPairs: [ComposeMarkdownBlockPair]
    public let structureSuggestions: [String]
    public let tldrCallout: String?
    public let integrity: ComposeMarkdownIntegrityReport
    public let source: ComposeMarkdownAiSource
    public var isFromCache: Bool
    public var glossaryAppliedCount: Int

    public init(
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeMarkdownAiTone,
        translatedMarkdown: String,
        interleavedMarkdown: String,
        blockPairs: [ComposeMarkdownBlockPair],
        structureSuggestions: [String],
        tldrCallout: String?,
        integrity: ComposeMarkdownIntegrityReport,
        source: ComposeMarkdownAiSource,
        isFromCache: Bool = false,
        glossaryAppliedCount: Int = 0
    ) {
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.translatedMarkdown = translatedMarkdown
        self.interleavedMarkdown = interleavedMarkdown
        self.blockPairs = blockPairs
        self.structureSuggestions = structureSuggestions
        self.tldrCallout = tldrCallout
        self.integrity = integrity
        self.source = source
        self.isFromCache = isFromCache
        self.glossaryAppliedCount = glossaryAppliedCount
    }

    public func markdown(for mode: ComposeMarkdownPreviewMode, sourceMarkdown: String) -> String {
        switch mode {
        case .source:
            return sourceMarkdown
        case .translated:
            return translatedMarkdown
        case .interleavedBilingual:
            return interleavedMarkdown
        }
    }
}
