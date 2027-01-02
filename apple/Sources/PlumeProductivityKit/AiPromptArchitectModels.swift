import Foundation
import PlumeModels

/// Active mode inside the collapsible AI Prompt Architect drawer.
public enum AiPromptArchitectTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case architect
    case localize

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .architect: "wand.and.stars"
        case .localize: "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiPromptArchitectL10n.string("drawer.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Overall quality band for a prompt template audit.
public enum AiPromptQualityGrade: String, Codable, Sendable, Equatable {
    case excellent
    case good
    case needsWork

    public static func from(score: Int) -> AiPromptQualityGrade {
        if score >= 80 { return .excellent }
        if score >= 60 { return .good }
        return .needsWork
    }

    public func localizedTitle(localeCode: String) -> String {
        AiPromptArchitectL10n.string("audit.grade.\(rawValue)", localeCode: localeCode)
    }
}

/// Individual rubric check in the deterministic Prompt Quality Audit.
public struct AiPromptQualityDimension: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var passed: Bool
    public var detail: String

    public init(id: String, title: String, passed: Bool, detail: String) {
        self.id = id
        self.title = title
        self.passed = passed
        self.detail = detail
    }
}

/// Deterministic + AI-assisted quality audit report for a prompt template.
public struct AiPromptQualityAudit: Codable, Sendable, Equatable {
    public var score: Int
    public var grade: AiPromptQualityGrade
    public var dimensions: [AiPromptQualityDimension]
    public var detectedPlaceholders: [String]
    public var invalidPlaceholders: [String]
    public var strengths: [String]
    public var suggestions: [String]

    public init(
        score: Int,
        grade: AiPromptQualityGrade,
        dimensions: [AiPromptQualityDimension] = [],
        detectedPlaceholders: [String] = [],
        invalidPlaceholders: [String] = [],
        strengths: [String] = [],
        suggestions: [String] = []
    ) {
        self.score = score
        self.grade = grade
        self.dimensions = dimensions
        self.detectedPlaceholders = detectedPlaceholders
        self.invalidPlaceholders = invalidPlaceholders
        self.strengths = strengths
        self.suggestions = suggestions
    }
}

/// AI-synthesized prompt template proposal returned by Prompt Architect.
public struct AiPromptArchitectProposal: Codable, Sendable, Equatable {
    public var name: String
    public var icon: String
    public var category: AiPromptCategory
    public var mode: AiPromptActionMode
    public var instructionTemplate: String
    public var rationale: String
    public var bilingualSummary: String
    public var targetLanguage: TranslationTargetLanguage
    public var qualityAudit: AiPromptQualityAudit
    public var isFromCache: Bool
    public var isDemo: Bool
    public var generatedAtTs: Int64

    public init(
        name: String,
        icon: String,
        category: AiPromptCategory,
        mode: AiPromptActionMode,
        instructionTemplate: String,
        rationale: String,
        bilingualSummary: String,
        targetLanguage: TranslationTargetLanguage,
        qualityAudit: AiPromptQualityAudit,
        isFromCache: Bool = false,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.name = name
        self.icon = icon
        self.category = category
        self.mode = mode
        self.instructionTemplate = instructionTemplate
        self.rationale = rationale
        self.bilingualSummary = bilingualSummary
        self.targetLanguage = targetLanguage
        self.qualityAudit = qualityAudit
        self.isFromCache = isFromCache
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// Token-shield mapping preserving `{{placeholder}}` variables across translation.
public struct AiPromptTokenShieldResult: Codable, Sendable, Equatable {
    public struct TokenPair: Codable, Sendable, Equatable {
        public var marker: String
        public var original: String

        public init(marker: String, original: String) {
            self.marker = marker
            self.original = original
        }
    }

    public var shieldedText: String
    public var tokens: [String: String]
    public var orderedPairs: [TokenPair]

    public init(
        shieldedText: String,
        tokens: [String: String],
        orderedPairs: [TokenPair]
    ) {
        self.shieldedText = shieldedText
        self.tokens = tokens
        self.orderedPairs = orderedPairs
    }
}

/// Placeholder preservation verification between source and localized instructions.
public struct AiPromptPlaceholderGuardResult: Codable, Sendable, Equatable {
    public var expectedTokens: [String]
    public var presentTokens: [String]
    public var missingTokens: [String]
    public var extraTokens: [String]
    public var isExactMatch: Bool

    public init(
        expectedTokens: [String],
        presentTokens: [String],
        missingTokens: [String],
        extraTokens: [String],
        isExactMatch: Bool
    ) {
        self.expectedTokens = expectedTokens
        self.presentTokens = presentTokens
        self.missingTokens = missingTokens
        self.extraTokens = extraTokens
        self.isExactMatch = isExactMatch
    }
}

/// Multilingual localization result with optional UI-language back-translation and token guard.
public struct AiPromptLocalizationResult: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var localizedName: String
    public var localizedInstruction: String
    public var backTranslationName: String
    public var backTranslationInstruction: String
    public var notes: String
    public var placeholderGuard: AiPromptPlaceholderGuardResult
    public var glossaryAppliedCount: Int
    public var isFromCache: Bool
    public var isDemo: Bool
    public var generatedAtTs: Int64

    public init(
        targetLanguage: TranslationTargetLanguage,
        localizedName: String,
        localizedInstruction: String,
        backTranslationName: String,
        backTranslationInstruction: String,
        notes: String,
        placeholderGuard: AiPromptPlaceholderGuardResult,
        glossaryAppliedCount: Int = 0,
        isFromCache: Bool = false,
        isDemo: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.localizedName = localizedName
        self.localizedInstruction = localizedInstruction
        self.backTranslationName = backTranslationName
        self.backTranslationInstruction = backTranslationInstruction
        self.notes = notes
        self.placeholderGuard = placeholderGuard
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isFromCache = isFromCache
        self.isDemo = isDemo
        self.generatedAtTs = generatedAtTs
    }
}

/// Email sample item available inside the Live Sandbox selector.
public struct AiPromptSandboxSample: Identifiable, Sendable, Equatable {
    public var id: String
    public var title: String
    public var sender: String
    public var subject: String
    public var dateText: String
    public var bodyText: String
    public var messageId: String?
    public var isDemoSample: Bool

    public init(
        id: String,
        title: String,
        sender: String,
        subject: String,
        dateText: String,
        bodyText: String,
        messageId: String? = nil,
        isDemoSample: Bool = false
    ) {
        self.id = id
        self.title = title
        self.sender = sender
        self.subject = subject
        self.dateText = dateText
        self.bodyText = bodyText
        self.messageId = messageId
        self.isDemoSample = isDemoSample
    }
}

/// Output and timing metrics from a single Live Sandbox dry-run.
public struct AiPromptSandboxRunResult: Codable, Sendable, Equatable {
    public var sampleTitle: String
    public var renderedInstruction: String
    public var outputText: String
    public var translatedOutput: String?
    public var translatedTargetLanguage: TranslationTargetLanguage?
    public var elapsedMs: Int
    public var inputCharCount: Int
    public var outputCharCount: Int
    public var isDemo: Bool
    public var executedAtTs: Int64

    public init(
        sampleTitle: String,
        renderedInstruction: String,
        outputText: String,
        translatedOutput: String? = nil,
        translatedTargetLanguage: TranslationTargetLanguage? = nil,
        elapsedMs: Int,
        inputCharCount: Int,
        outputCharCount: Int,
        isDemo: Bool = false,
        executedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.sampleTitle = sampleTitle
        self.renderedInstruction = renderedInstruction
        self.outputText = outputText
        self.translatedOutput = translatedOutput
        self.translatedTargetLanguage = translatedTargetLanguage
        self.elapsedMs = elapsedMs
        self.inputCharCount = inputCharCount
        self.outputCharCount = outputCharCount
        self.isDemo = isDemo
        self.executedAtTs = executedAtTs
    }
}

/// AI-refined instruction proposal generated from a sandbox run and user feedback.
public struct AiPromptRefineProposal: Codable, Sendable, Equatable {
    public var refinedInstruction: String
    public var changeSummary: String
    public var placeholderGuard: AiPromptPlaceholderGuardResult
    public var isDemo: Bool

    public init(
        refinedInstruction: String,
        changeSummary: String,
        placeholderGuard: AiPromptPlaceholderGuardResult,
        isDemo: Bool = false
    ) {
        self.refinedInstruction = refinedInstruction
        self.changeSummary = changeSummary
        self.placeholderGuard = placeholderGuard
        self.isDemo = isDemo
    }
}

/// Versioned SQLite KV cache envelope with TTL validation.
public struct AiPromptArchitectCacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
    public var version: Int
    public var cachedAtTs: Int64
    public var payload: T

    public init(version: Int = 1, cachedAtTs: Int64, payload: T) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970), ttlSeconds: Int64) -> Bool {
        ttlSeconds <= 0 || (nowTs - cachedAtTs) > ttlSeconds
    }
}
