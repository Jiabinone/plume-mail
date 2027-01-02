import Foundation
import PlumeModels

/// Five targeted span-level AI rewrite operations supported in the Compose Selection Studio.
public enum ComposeSelectionRewriteAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case translate = "translate"
    case nativePolish = "native_polish"
    case soften = "soften"
    case tighten = "tighten"
    case expand = "expand"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .translate: "character.book.closed"
        case .nativePolish: "sparkles"
        case .soften: "heart.text.square"
        case .tighten: "scissors"
        case .expand: "text.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeSelectionRewriteL10n.string("sel_rw.action.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeSelectionRewriteL10n.string("sel_rw.action.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .translate:
            return "Translate the selected span accurately into the target language so it flows naturally with the surrounding email paragraphs."
        case .nativePolish:
            return "Rewrite the selected span into idiomatic, native-sounding target-language prose, removing literal translation artifacts (e.g. Chinglish/calques) while keeping all facts verbatim."
        case .soften:
            return "Soften blunt, urgent, or confrontational phrasing into warm, culturally diplomatic business prose without diluting the core deadline or requirement."
        case .tighten:
            return "Tighten the selected span by removing filler and redundancy (~30-40% shorter) while keeping every commitment, number, date, and name intact."
        case .expand:
            return "Expand the shorthand bullets or rough mother-tongue notes into a cohesive, ready-to-send target-language paragraph matching the email's register."
        }
    }
}

/// Captured live editor selection or segmented draft paragraph span with verified UTF-16 `NSRange` bounds.
public struct ComposeDraftSpan: Identifiable, Hashable, Sendable {
    public let id: String
    public let paragraphIndex: Int
    public let text: String
    public let utf16Location: Int
    public let utf16Length: Int
    public let isActiveSelection: Bool
    public let detectedLanguageCode: String?
    public let precedingContext: String
    public let followingContext: String

    public init(
        id: String,
        paragraphIndex: Int,
        text: String,
        utf16Location: Int,
        utf16Length: Int,
        isActiveSelection: Bool,
        detectedLanguageCode: String?,
        precedingContext: String = "",
        followingContext: String = ""
    ) {
        self.id = id
        self.paragraphIndex = paragraphIndex
        self.text = text
        self.utf16Location = utf16Location
        self.utf16Length = utf16Length
        self.isActiveSelection = isActiveSelection
        self.detectedLanguageCode = detectedLanguageCode
        self.precedingContext = precedingContext
        self.followingContext = followingContext
    }

    public var nsRange: NSRange {
        NSRange(location: utf16Location, length: utf16Length)
    }

    public var previewText: String {
        let singleLine = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if singleLine.count <= 96 {
            return singleLine
        }
        return String(singleLine.prefix(93)) + "..."
    }

    public func badgeLabel(localeCode: String) -> String {
        if isActiveSelection {
            return ComposeSelectionRewriteL10n.string("sel_rw.span.active_selection", localeCode: localeCode)
        }
        return ComposeSelectionRewriteL10n.format("sel_rw.span.paragraph_fmt", localeCode: localeCode, Int64(paragraphIndex))
    }

    public func languageDisplayBadge(localeCode: String) -> String {
        guard let code = detectedLanguageCode?.lowercased(), !code.isEmpty else {
            return ComposeSelectionRewriteL10n.string("sel_rw.lang.unknown", localeCode: localeCode)
        }
        if code.hasPrefix("zh") { return "ZH" }
        if code.hasPrefix("en") { return "EN" }
        if code.hasPrefix("ja") { return "JA" }
        if code.hasPrefix("ko") { return "KO" }
        if code.hasPrefix("fr") { return "FR" }
        if code.hasPrefix("de") { return "DE" }
        if code.hasPrefix("es") { return "ES" }
        return code.uppercased()
    }
}

/// Word/CJK-level diff token between the original span and the AI-rewritten candidate.
public struct ComposeSelectionDiffToken: Identifiable, Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case unchanged
        case removed
        case added
    }

    public let id: Int
    public let kind: Kind
    public let text: String

    public init(id: Int, kind: Kind, text: String) {
        self.id = id
        self.kind = kind
        self.text = text
    }

    public static func unchanged(id: Int, text: String) -> ComposeSelectionDiffToken {
        ComposeSelectionDiffToken(id: id, kind: .unchanged, text: text)
    }

    public static func removed(id: Int, text: String) -> ComposeSelectionDiffToken {
        ComposeSelectionDiffToken(id: id, kind: .removed, text: text)
    }

    public static func added(id: Int, text: String) -> ComposeSelectionDiffToken {
        ComposeSelectionDiffToken(id: id, kind: .added, text: text)
    }
}

/// Deterministic Fact & Glossary preservation guard issue for the rewritten span.
public struct ComposeSelectionGuardIssue: Identifiable, Equatable, Sendable {
    public enum Severity: String, Equatable, Sendable {
        case ok
        case warning
    }

    public enum Category: String, Equatable, Sendable {
        case number
        case date
        case currency
        case percentage
        case url
        case email
        case glossary
    }

    public let id: String
    public let category: Category
    public let severity: Severity
    public let token: String
    public let detail: String

    public init(
        id: String,
        category: Category,
        severity: Severity,
        token: String,
        detail: String
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.token = token
        self.detail = detail
    }

    public func localizedCategoryTitle(localeCode: String) -> String {
        ComposeSelectionRewriteL10n.string("sel_rw.guard.cat.\(category.rawValue)", localeCode: localeCode)
    }
}

/// Complete parsed result for a targeted span rewrite, including blind back-translation,
/// word-level diff tokens, and fact/glossary preservation status.
public struct ComposeSelectionRewriteResult: Equatable, Sendable {
    public let action: ComposeSelectionRewriteAction
    public let targetLanguage: TranslationTargetLanguage
    public let originalText: String
    public let rewrittenText: String
    public let backTranslation: String
    public let rationale: String
    public let diffTokens: [ComposeSelectionDiffToken]
    public let guardIssues: [ComposeSelectionGuardIssue]
    public let matchedGlossaryTerms: [String]
    public let wordDeltaPercent: Int
    public let isDemo: Bool

    public init(
        action: ComposeSelectionRewriteAction,
        targetLanguage: TranslationTargetLanguage,
        originalText: String,
        rewrittenText: String,
        backTranslation: String,
        rationale: String,
        diffTokens: [ComposeSelectionDiffToken],
        guardIssues: [ComposeSelectionGuardIssue],
        matchedGlossaryTerms: [String],
        wordDeltaPercent: Int,
        isDemo: Bool
    ) {
        self.action = action
        self.targetLanguage = targetLanguage
        self.originalText = originalText
        self.rewrittenText = rewrittenText
        self.backTranslation = backTranslation
        self.rationale = rationale
        self.diffTokens = diffTokens
        self.guardIssues = guardIssues
        self.matchedGlossaryTerms = matchedGlossaryTerms
        self.wordDeltaPercent = wordDeltaPercent
        self.isDemo = isDemo
    }

    public var hasWarnings: Bool {
        guardIssues.contains { $0.severity == .warning }
    }

    public var preservedCount: Int {
        guardIssues.filter { $0.severity == .ok }.count
    }

    public var warningCount: Int {
        guardIssues.filter { $0.severity == .warning }.count
    }
}

/// Live streaming telemetry and text snapshot owned by the Compose Selection Rewrite Studio.
public struct ComposeSelectionStreamSnapshot: Equatable, Sendable {
    public var text: String = ""
    public var reasoningText: String = ""
    public var ttftMs: Int? = nil
    public var elapsedMs: Int = 0
    public var charsPerSecond: Double = 0
    public var glossaryInjectedCount: Int = 0
    public var isDemo: Bool = false
    public var wasCanceled: Bool = false
    public var errorMessage: String? = nil

    public init(
        text: String = "",
        reasoningText: String = "",
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        glossaryInjectedCount: Int = 0,
        isDemo: Bool = false,
        wasCanceled: Bool = false,
        errorMessage: String? = nil
    ) {
        self.text = text
        self.reasoningText = reasoningText
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isDemo = isDemo
        self.wasCanceled = wasCanceled
        self.errorMessage = errorMessage
    }

    public var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Demo draft scenario for testing span selection, bilingual rewrite, and surgical replacement.
public struct ComposeSelectionDemoScenario: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let to: String
    public let subject: String
    public let body: String
    public let suggestedTargetLanguage: TranslationTargetLanguage

    public init(
        id: String,
        title: String,
        to: String,
        subject: String,
        body: String,
        suggestedTargetLanguage: TranslationTargetLanguage
    ) {
        self.id = id
        self.title = title
        self.to = to
        self.subject = subject
        self.body = body
        self.suggestedTargetLanguage = suggestedTargetLanguage
    }
}
