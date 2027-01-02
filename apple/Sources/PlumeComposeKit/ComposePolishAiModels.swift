import Foundation
import PlumeModels

/// Word/CJK-level diff segment produced by `ComposePolishAiEngine.computeDiff`.
public enum ComposePolishDiffSegment: Codable, Sendable, Equatable, Hashable {
    case unchanged(String)
    case added(String)
    case removed(String)

    public var text: String {
        switch self {
        case .unchanged(let s), .added(let s), .removed(let s):
            return s
        }
    }

    public var isUnchanged: Bool {
        if case .unchanged = self { return true }
        return false
    }

    public var isAdded: Bool {
        if case .added = self { return true }
        return false
    }

    public var isRemoved: Bool {
        if case .removed = self { return true }
        return false
    }
}

/// Display mode for `ComposePolishAiDiffStripView`.
public enum ComposePolishInlineDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case clean
    case diff

    public var id: String { rawValue }
}

/// Critical factual token category tracked by the Fact-Guard auditor.
public enum ComposePolishFactKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case number
    case currency
    case date
    case percentage
    case email
    case url

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposePolishAiL10n.string("polish_studio.fact_kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Single factual token audited between the original draft and an AI rewrite.
public struct ComposePolishFactItem: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let kind: ComposePolishFactKind
    public let token: String
    public let isPreserved: Bool

    public init(kind: ComposePolishFactKind, token: String, isPreserved: Bool) {
        self.id = "\(kind.rawValue):\(token.lowercased())"
        self.kind = kind
        self.token = token
        self.isPreserved = isPreserved
    }
}

/// Complete Fact-Guard report comparing extracted critical tokens between source and rewrite.
public struct ComposePolishFactCheckReport: Codable, Sendable, Equatable {
    public let items: [ComposePolishFactItem]
    public let preservedCount: Int
    public let totalCount: Int
    public let missingTokens: [String]
    public let isClean: Bool

    public init(
        items: [ComposePolishFactItem] = [],
        preservedCount: Int = 0,
        totalCount: Int? = nil,
        missingTokens: [String] = [],
        isClean: Bool? = nil
    ) {
        self.items = items
        let clampedPreserved = max(0, preservedCount)
        self.preservedCount = clampedPreserved
        self.totalCount = max(totalCount ?? items.count, clampedPreserved + missingTokens.count)
        self.missingTokens = missingTokens
        self.isClean = isClean ?? missingTokens.isEmpty
    }
}

/// Selectable constraint chips in the Multi-Variant & Bilingual Polish Studio.
public enum ComposePolishConstraint: String, Codable, Sendable, CaseIterable, Identifiable {
    case under120Words = "under_120_words"
    case preserveBullets = "preserve_bullets"
    case addClearCta = "add_clear_cta"
    case softenPushback = "soften_pushback"
    case preserveExactNumbers = "preserve_exact_numbers"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .under120Words: "scissors"
        case .preserveBullets: "list.bullet"
        case .addClearCta: "arrow.right.circle"
        case .softenPushback: "heart.text.square"
        case .preserveExactNumbers: "number.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposePolishAiL10n.string("polish_studio.constraint.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .under120Words:
            "Keep the body tight and under 120 words (or equivalent concise CJK length)."
        case .preserveBullets:
            "Preserve or organize key points as clean scannable bullet items."
        case .addClearCta:
            "End with a clear, specific call-to-action or next step with an owner/timeline if present."
        case .softenPushback:
            "Soften refusal or pushback language using collaborative, respectful phrasing."
        case .preserveExactNumbers:
            "Keep every number, currency amount, percentage, date, email, and URL verbatim."
        }
    }
}

/// Output language target mode for the Polish Studio.
public enum ComposePolishTargetMode: Codable, Sendable, Equatable, Hashable {
    case keepOriginal
    case translateTo(TranslationTargetLanguage)

    public var targetLanguage: TranslationTargetLanguage? {
        switch self {
        case .keepOriginal: nil
        case .translateTo(let lang): lang
        }
    }

    public var isCrossLanguage: Bool {
        if case .translateTo = self { return true }
        return false
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .keepOriginal:
            return ComposePolishAiL10n.string("polish_studio.target.keep_original", localeCode: localeCode)
        case .translateTo(let lang):
            return lang.nativeName
        }
    }
}

/// Three side-by-side register variants generated in a single studio pass.
public enum ComposePolishVariantKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveConcise = "executive_concise"
    case warmDiplomatic = "warm_diplomatic"
    case firmAndClear = "firm_and_clear"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .executiveConcise: "bolt.horizontal.circle"
        case .warmDiplomatic: "heart.text.square"
        case .firmAndClear: "checkmark.shield"
        }
    }

    public var mappedPolishStyle: ComposePolishStyle {
        switch self {
        case .executiveConcise: .concise
        case .warmDiplomatic: .polite
        case .firmAndClear: .professional
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposePolishAiL10n.string("polish_studio.variant.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposePolishAiL10n.string("polish_studio.variant.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Single AI-generated polish variant with deterministic diff/fact metrics and optional native back-gloss.
public struct ComposePolishVariant: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: ComposePolishVariantKind
    public let title: String
    public var subject: String
    public var body: String
    public let rationale: String
    public let nativeBackGloss: String?
    public let wordDeltaPercent: Int
    public let factReport: ComposePolishFactCheckReport

    public init(
        id: String? = nil,
        kind: ComposePolishVariantKind,
        title: String,
        subject: String,
        body: String,
        rationale: String,
        nativeBackGloss: String? = nil,
        wordDeltaPercent: Int,
        factReport: ComposePolishFactCheckReport
    ) {
        self.id = id ?? kind.rawValue
        self.kind = kind
        self.title = title
        self.subject = subject
        self.body = body
        self.rationale = rationale
        self.nativeBackGloss = nativeBackGloss
        self.wordDeltaPercent = wordDeltaPercent
        self.factReport = factReport
    }
}

/// Selective apply scope when adopting a studio variant back into the compose editor.
public enum ComposePolishApplyScope: Sendable, Equatable {
    case subjectAndBody
    case bodyOnly
    case subjectOnly
}

/// Complete multi-variant result returned by the Compose AI Polish Studio.
public struct ComposePolishStudioResult: Codable, Sendable, Equatable {
    public let variants: [ComposePolishVariant]
    public let targetMode: ComposePolishTargetMode
    public let isDemoFallback: Bool
    public let generatedAt: Date
    public let elapsedMs: Int
    public let usedLocalAi: Bool
    public let endpointHost: String

    public init(
        variants: [ComposePolishVariant],
        targetMode: ComposePolishTargetMode,
        isDemoFallback: Bool,
        generatedAt: Date = Date(),
        elapsedMs: Int = 0,
        usedLocalAi: Bool = false,
        endpointHost: String = ""
    ) {
        self.variants = variants
        self.targetMode = targetMode
        self.isDemoFallback = isDemoFallback
        self.generatedAt = generatedAt
        self.elapsedMs = max(0, elapsedMs)
        self.usedLocalAi = usedLocalAi
        self.endpointHost = endpointHost
    }
}
