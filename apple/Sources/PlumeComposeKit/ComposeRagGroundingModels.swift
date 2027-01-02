import Foundation
import PlumeModels

/// Tabs available inside the Compose Cross-Inbox RAG Grounding & Bilingual Citation Copilot Studio.
public enum ComposeRagStudioTab: String, CaseIterable, Identifiable, Sendable {
    case evidence = "evidence"
    case consistencyAudit = "consistency_audit"
    case groundedDraft = "grounded_draft"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .evidence: "doc.text.magnifyingglass"
        case .consistencyAudit: "checkmark.shield"
        case .groundedDraft: "text.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeRagGroundingL10n.string("rag.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Writing intents for evidence-grounded bilingual paragraph generation.
public enum ComposeRagDraftIntent: String, CaseIterable, Identifiable, Sendable {
    case confirmWithCitation = "confirm_with_citation"
    case clarifyChange = "clarify_change"
    case alignMilestones = "align_milestones"
    case answerWithHistory = "answer_with_history"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .confirmWithCitation: "checkmark.seal"
        case .clarifyChange: "arrow.triangle.2.circlepath"
        case .alignMilestones: "calendar.badge.clock"
        case .answerWithHistory: "quote.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeRagGroundingL10n.string("rag.intent.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .confirmWithCitation:
            return "Confirm exact figures, dates, or terms by explicitly referencing the pinned prior email(s) by date and sender."
        case .clarifyChange:
            return "Politely explain any updated figure, timeline, or scope relative to the prior email commitment and propose a clear path forward."
        case .alignMilestones:
            return "Reconcile delivery milestones, dependencies, and target dates from the pinned history into a crisp confirmation paragraph."
        case .answerWithHistory:
            return "Directly answer the recipient using verified facts from the pinned historical emails without inventing missing details."
        }
    }
}

/// Cultural tone options for grounded bilingual drafting.
public enum ComposeRagDraftTone: String, CaseIterable, Identifiable, Sendable {
    case professional = "professional"
    case warm = "warm"
    case executive = "executive"
    case concise = "concise"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .professional: "briefcase"
        case .warm: "sun.max"
        case .executive: "crown"
        case .concise: "bolt"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeRagGroundingL10n.string("rag.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .professional:
            return "Polished, respectful, idiomatic business correspondence."
        case .warm:
            return "Collaborative, relationship-first, appreciative yet clear."
        case .executive:
            return "Crisp, high-signal, decision-oriented executive tone."
        case .concise:
            return "Short, direct, zero filler while preserving politeness and exact facts."
        }
    }
}

/// Immutable snapshot of the active compose draft used for RAG query derivation and AI grounding.
public struct ComposeRagDraftSnapshot: Equatable, Sendable {
    public var to: String
    public var cc: String
    public var subject: String
    public var body: String
    public var suggestedTargetLanguage: TranslationTargetLanguage?

    public init(
        to: String,
        cc: String,
        subject: String,
        body: String,
        suggestedTargetLanguage: TranslationTargetLanguage? = nil
    ) {
        self.to = to
        self.cc = cc
        self.subject = subject
        self.body = body
        self.suggestedTargetLanguage = suggestedTargetLanguage
    }

    public var isEffectivelyEmpty: Bool {
        subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// One-click smart retrieval query chip derived from the active compose draft.
public struct ComposeRagQueryChip: Identifiable, Hashable, Sendable {
    public var id: String
    public var label: String
    public var query: String
    public var systemImage: String

    public init(
        id: String,
        label: String,
        query: String,
        systemImage: String
    ) {
        self.id = id
        self.label = label
        self.query = query
        self.systemImage = systemImage
    }
}

/// Structured historical email evidence card recalled across the user's inbox.
public struct ComposeRagEvidenceItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var messageId: String
    public var senderName: String
    public var senderAddress: String
    public var subject: String
    public var dateTs: Int64
    public var excerpt: String
    public var detectedLanguage: String
    public var relevanceReason: String
    public var isPinned: Bool
    public var translatedExcerpt: String?
    public var isTranslating: Bool

    public init(
        id: String? = nil,
        messageId: String,
        senderName: String,
        senderAddress: String,
        subject: String,
        dateTs: Int64,
        excerpt: String,
        detectedLanguage: String,
        relevanceReason: String,
        isPinned: Bool = false,
        translatedExcerpt: String? = nil,
        isTranslating: Bool = false
    ) {
        self.id = id ?? messageId
        self.messageId = messageId
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.subject = subject
        self.dateTs = dateTs
        self.excerpt = excerpt
        self.detectedLanguage = detectedLanguage
        self.relevanceReason = relevanceReason
        self.isPinned = isPinned
        self.translatedExcerpt = translatedExcerpt
        self.isTranslating = isTranslating
    }

    public var displaySender: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let addr = senderAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        return addr.isEmpty ? "Unknown" : addr
    }

    public var formattedDate: String {
        guard dateTs > 0 else { return "" }
        return PlumeDateFormatterPool.shared.string(
            from: Date(timeIntervalSince1970: TimeInterval(dateTs)),
            dateFormat: "yyyy-MM-dd"
        )
    }

    public var languageBadgeCode: String {
        let normalized = detectedLanguage
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if normalized.hasPrefix("zh") { return "ZH" }
        if normalized.hasPrefix("ja") { return "JA" }
        if normalized.hasPrefix("ko") { return "KO" }
        if normalized.hasPrefix("fr") { return "FR" }
        if normalized.hasPrefix("de") { return "DE" }
        if normalized.hasPrefix("es") { return "ES" }
        if normalized.hasPrefix("en") { return "EN" }
        return normalized.isEmpty ? "EN" : String(normalized.prefix(2)).uppercased()
    }
}

/// Structured result extracted from a grounded bilingual draft stream.
public struct ComposeRagExtractedDraft: Equatable, Sendable {
    public var targetParagraph: String
    public var backTranslation: String
    public var citedMessageIds: [String]

    public init(
        targetParagraph: String,
        backTranslation: String = "",
        citedMessageIds: [String] = []
    ) {
        self.targetParagraph = targetParagraph
        self.backTranslation = backTranslation
        self.citedMessageIds = citedMessageIds
    }

    public var hasTargetParagraph: Bool {
        !targetParagraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasBackTranslation: Bool {
        !backTranslation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Per-tab local snapshot of a streaming AI completion so switching tabs preserves output and telemetry.
public struct ComposeRagStreamSnapshot: Equatable, Sendable {
    public var text: String
    public var reasoningText: String
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var glossaryInjectedCount: Int
    public var isDemo: Bool
    public var wasCanceled: Bool
    public var errorMessage: String?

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
            || !reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
