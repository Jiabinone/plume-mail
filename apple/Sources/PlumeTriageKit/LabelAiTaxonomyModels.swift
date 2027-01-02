import Foundation
import PlumeModels

// MARK: - AI Taxonomy Drawer & Auto-Tagger Domain Models

/// Active tab inside the trailing AI Label Taxonomy Architect drawer.
public enum LabelAiDrawerTab: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case taxonomy
    case bilingual

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        LabelAiTaxonomyL10n.string("labels_ai.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Candidate scope for the AI Inbox Auto-Tagger preview studio.
public enum LabelAiAutoTagScope: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case unlabeledFirst = "unlabeled_first"
    case allRecent = "all_recent"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        LabelAiTaxonomyL10n.string("labels_ai.autotag.scope.\(rawValue)", localeCode: localeCode)
    }
}

/// Cross-language semantic duplicate merge suggestion targeting an existing label.
public struct LabelAiSemanticMergeProposal: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var sourceLabelIds: [String]
    public var targetLabelId: String
    public var rationale: String
    public var confidence: Int

    public init(
        id: String,
        sourceLabelIds: [String],
        targetLabelId: String,
        rationale: String,
        confidence: Int
    ) {
        self.id = id
        self.sourceLabelIds = sourceLabelIds
        self.targetLabelId = targetLabelId
        self.rationale = rationale
        self.confidence = min(100, max(0, confidence))
    }
}

/// High-value missing label recommended by analyzing recent mailbox themes.
public struct LabelAiSuggestedNewLabel: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
    public var color: String
    public var rationale: String
    public var sampleMessageCount: Int

    public init(
        id: String,
        name: String,
        color: String,
        rationale: String,
        sampleMessageCount: Int
    ) {
        self.id = id
        self.name = name
        self.color = MailLabel.normalizedColor(color)
        self.rationale = rationale
        self.sampleMessageCount = max(0, sampleMessageCount)
    }
}

/// Full AI taxonomy health audit for existing labels and recent inbox messages.
public struct LabelAiTaxonomyAudit: Codable, Sendable, Equatable {
    public var healthScore: Int
    public var executiveSummary: String
    public var mergeProposals: [LabelAiSemanticMergeProposal]
    public var suggestedLabels: [LabelAiSuggestedNewLabel]
    public var targetLanguage: String
    public var generatedAt: Date
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public var resolvedTargetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: targetLanguage)
    }

    public init(
        healthScore: Int,
        executiveSummary: String,
        mergeProposals: [LabelAiSemanticMergeProposal],
        suggestedLabels: [LabelAiSuggestedNewLabel],
        targetLanguage: String,
        generatedAt: Date = Date(),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.healthScore = min(100, max(0, healthScore))
        self.executiveSummary = executiveSummary
        self.mergeProposals = mergeProposals
        self.suggestedLabels = suggestedLabels
        self.targetLanguage = targetLanguage
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

/// Bilingual gloss and optional naming standardization proposal for one label.
public struct LabelAiBilingualEntry: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { labelId }
    public var labelId: String
    public var originalName: String
    public var color: String
    public var messageCount: Int64
    public var translatedGloss: String
    public var standardizedName: String
    public var needsNormalization: Bool

    public init(
        labelId: String,
        originalName: String,
        color: String,
        messageCount: Int64,
        translatedGloss: String,
        standardizedName: String,
        needsNormalization: Bool
    ) {
        self.labelId = labelId
        self.originalName = originalName
        self.color = MailLabel.normalizedColor(color)
        self.messageCount = messageCount
        self.translatedGloss = translatedGloss
        self.standardizedName = standardizedName
        self.needsNormalization = needsNormalization
    }
}

/// Complete bilingual gloss and normalization report across all current labels.
public struct LabelAiBilingualGlossReport: Codable, Sendable, Equatable {
    public var entries: [LabelAiBilingualEntry]
    public var targetLanguage: String
    public var glossaryAppliedCount: Int
    public var generatedAt: Date
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public var resolvedTargetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: targetLanguage)
    }

    public init(
        entries: [LabelAiBilingualEntry],
        targetLanguage: String,
        glossaryAppliedCount: Int = 0,
        generatedAt: Date = Date(),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.entries = entries
        self.targetLanguage = targetLanguage
        self.glossaryAppliedCount = glossaryAppliedCount
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

/// Batch auto-tagging recommendation for one recent inbox message.
public struct LabelAiAutoTagProposal: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { messageId }
    public var messageId: String
    public var subject: String
    public var senderDisplay: String
    public var existingLabelIds: [String]
    public var recommendedLabelIds: [String]
    public var confidence: Int
    public var rationale: String
    public var detectedLanguageCode: String

    public init(
        messageId: String,
        subject: String,
        senderDisplay: String,
        existingLabelIds: [String],
        recommendedLabelIds: [String],
        confidence: Int,
        rationale: String,
        detectedLanguageCode: String
    ) {
        self.messageId = messageId
        self.subject = subject
        self.senderDisplay = senderDisplay
        self.existingLabelIds = existingLabelIds
        self.recommendedLabelIds = recommendedLabelIds
        self.confidence = min(100, max(0, confidence))
        self.rationale = rationale
        self.detectedLanguageCode = detectedLanguageCode
    }
}

/// Batch auto-tagging preview report over recent inbox messages.
public struct LabelAiAutoTagBatchReport: Codable, Sendable, Equatable {
    public var proposals: [LabelAiAutoTagProposal]
    public var targetLanguage: String
    public var scope: LabelAiAutoTagScope
    public var evaluatedCount: Int
    public var generatedAt: Date
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public var resolvedTargetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: targetLanguage)
    }

    public init(
        proposals: [LabelAiAutoTagProposal],
        targetLanguage: String,
        scope: LabelAiAutoTagScope,
        evaluatedCount: Int,
        generatedAt: Date = Date(),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.proposals = proposals
        self.targetLanguage = targetLanguage
        self.scope = scope
        self.evaluatedCount = evaluatedCount
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}
