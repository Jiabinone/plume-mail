import Foundation
import PlumeModels

/// Target stakeholder lens for compiling an AI executive dossier brief.
public enum ThreadCaseFileAiAudience: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveHandoff = "executive_handoff"
    case legalAudit = "legal_audit"
    case vendorDispute = "vendor_dispute"
    case projectSignoff = "project_signoff"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveHandoff: "briefcase.fill"
        case .legalAudit: "scale.3d"
        case .vendorDispute: "exclamationmark.shield.fill"
        case .projectSignoff: "checkmark.seal.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadCaseFileAiL10n.string("cf_ai.audience.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ThreadCaseFileAiL10n.string("cf_ai.audience.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executiveHandoff:
            "Executive Handoff: Distill the overarching deal/project state, key decisions, financial/schedule commitments, and blockers for leadership sign-off."
        case .legalAudit:
            "Legal Audit: Emphasize contractual clauses, liability caps, SLA obligations, consent milestones, and compliance or evidentiary risks with exact [#N] citations."
        case .vendorDispute:
            "Vendor Dispute: Highlight contested terms, unmet SLAs, disputed invoices or change orders, escalation timeline, and each party's stated position."
        case .projectSignoff:
            "Project Sign-off: Summarize approved deliverables, acceptance windows, owner responsibilities, open questions, and readiness for final closure."
        }
    }
}

/// Risk severity classification for open issues in an archival thread case file.
public enum ThreadCaseFileAiRiskSeverity: String, Codable, Sendable, CaseIterable {
    case high
    case medium
    case low

    public static func from(raw: String?) -> ThreadCaseFileAiRiskSeverity {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "high", "critical", "severe", "blocker": return .high
        case "medium", "watch", "moderate", "warning": return .medium
        default: return .low
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadCaseFileAiL10n.string("cf_ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

/// Chronological decision or turning point anchored to a source exhibit index `[#N]`.
public struct ThreadCaseFileAiDecision: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let messageIndex: Int
    public let speaker: String
    public let summary: String
    public let impact: String

    enum CodingKeys: String, CodingKey {
        case id
        case messageIndex = "message_index"
        case speaker
        case summary
        case impact
    }

    public init(
        id: String = UUID().uuidString,
        messageIndex: Int,
        speaker: String,
        summary: String,
        impact: String
    ) {
        self.id = id
        self.messageIndex = messageIndex
        self.speaker = speaker
        self.summary = summary
        self.impact = impact
    }
}

/// Explicit obligation, monetary figure, or deadline extracted into the commitment ledger.
public struct ThreadCaseFileAiCommitment: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let owner: String
    public let obligation: String
    public let deadlineOrAmount: String
    public let messageIndex: Int

    enum CodingKeys: String, CodingKey {
        case id
        case owner
        case obligation
        case deadlineOrAmount = "deadline_or_amount"
        case messageIndex = "message_index"
    }

    public init(
        id: String = UUID().uuidString,
        owner: String,
        obligation: String,
        deadlineOrAmount: String,
        messageIndex: Int
    ) {
        self.id = id
        self.owner = owner
        self.obligation = obligation
        self.deadlineOrAmount = deadlineOrAmount
        self.messageIndex = messageIndex
    }
}

/// Unresolved risk or open question identified in the thread.
public struct ThreadCaseFileAiRisk: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let severity: ThreadCaseFileAiRiskSeverity
    public let detail: String

    public init(
        id: String = UUID().uuidString,
        severity: ThreadCaseFileAiRiskSeverity,
        detail: String
    ) {
        self.id = id
        self.severity = severity
        self.detail = detail
    }
}

/// Stance summary for an individual participant in the correspondence.
public struct ThreadCaseFileAiStance: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let participant: String
    public let stance: String

    public init(
        id: String = UUID().uuidString,
        participant: String,
        stance: String
    ) {
        self.id = id
        self.participant = participant
        self.stance = stance
    }
}

/// Deterministic verification report checking exhibit citations (`[#N]`) and figures against source entries.
public struct ThreadCaseFileAiFactCheck: Codable, Sendable, Equatable {
    public let validCitations: [Int]
    public let invalidCitations: [Int]
    public let verifiedFigures: [String]
    public let unmatchedFigures: [String]
    public let isHealthy: Bool

    enum CodingKeys: String, CodingKey {
        case validCitations = "valid_citations"
        case invalidCitations = "invalid_citations"
        case verifiedFigures = "verified_figures"
        case unmatchedFigures = "unmatched_figures"
        case isHealthy = "is_healthy"
    }

    public init(
        validCitations: [Int],
        invalidCitations: [Int],
        verifiedFigures: [String],
        unmatchedFigures: [String],
        isHealthy: Bool
    ) {
        self.validCitations = validCitations
        self.invalidCitations = invalidCitations
        self.verifiedFigures = verifiedFigures
        self.unmatchedFigures = unmatchedFigures
        self.isHealthy = isHealthy
    }

    public static let empty = ThreadCaseFileAiFactCheck(
        validCitations: [],
        invalidCitations: [],
        verifiedFigures: [],
        unmatchedFigures: [],
        isHealthy: true
    )
}

/// Parallel secondary-language cover summary used when rendering a bilingual executive dossier cover.
public struct ThreadCaseFileAiSecondaryBrief: Codable, Sendable, Equatable {
    public let languageCode: String
    public let headline: String
    public let executiveSummary: String

    enum CodingKeys: String, CodingKey {
        case languageCode = "language_code"
        case headline
        case executiveSummary = "executive_summary"
    }

    public init(languageCode: String, headline: String, executiveSummary: String) {
        self.languageCode = languageCode
        self.headline = headline
        self.executiveSummary = executiveSummary
    }
}

/// Complete structured AI executive brief for a compiled thread case file.
public struct ThreadCaseFileAiBrief: Codable, Sendable, Equatable {
    public let audience: ThreadCaseFileAiAudience
    public let targetLanguage: TranslationTargetLanguage
    public let headline: String
    public let executiveSummary: String
    public let decisions: [ThreadCaseFileAiDecision]
    public let commitments: [ThreadCaseFileAiCommitment]
    public let openRisks: [ThreadCaseFileAiRisk]
    public let participantStances: [ThreadCaseFileAiStance]
    public let factCheck: ThreadCaseFileAiFactCheck
    public let wasPiiRedacted: Bool
    public let generatedAtTs: Int64
    public var fromCache: Bool
    public var isHeuristicFallback: Bool
    public var isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case audience
        case targetLanguage = "target_language"
        case headline
        case executiveSummary = "executive_summary"
        case decisions
        case commitments
        case openRisks = "open_risks"
        case participantStances = "participant_stances"
        case factCheck = "fact_check"
        case wasPiiRedacted = "was_pii_redacted"
        case generatedAtTs = "generated_at_ts"
        case fromCache = "from_cache"
        case isHeuristicFallback = "is_heuristic_fallback"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        audience: ThreadCaseFileAiAudience,
        targetLanguage: TranslationTargetLanguage,
        headline: String,
        executiveSummary: String,
        decisions: [ThreadCaseFileAiDecision],
        commitments: [ThreadCaseFileAiCommitment],
        openRisks: [ThreadCaseFileAiRisk],
        participantStances: [ThreadCaseFileAiStance],
        factCheck: ThreadCaseFileAiFactCheck,
        wasPiiRedacted: Bool,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.audience = audience
        self.targetLanguage = targetLanguage
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.decisions = decisions
        self.commitments = commitments
        self.openRisks = openRisks
        self.participantStances = participantStances
        self.factCheck = factCheck
        self.wasPiiRedacted = wasPiiRedacted
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFallback = isDemoFallback
    }
}

/// Translated subject & body callout for an individual correspondence entry in the case file.
public struct ThreadCaseFileTurnTranslation: Identifiable, Codable, Sendable, Equatable {
    public var id: String { messageId }
    public let messageId: String
    public let messageIndex: Int
    public let sourceLanguageCode: String
    public let targetLanguageCode: String
    public let translatedSubject: String
    public let translatedBody: String

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case messageIndex = "message_index"
        case sourceLanguageCode = "source_language_code"
        case targetLanguageCode = "target_language_code"
        case translatedSubject = "translated_subject"
        case translatedBody = "translated_body"
    }

    public init(
        messageId: String,
        messageIndex: Int,
        sourceLanguageCode: String,
        targetLanguageCode: String,
        translatedSubject: String,
        translatedBody: String
    ) {
        self.messageId = messageId
        self.messageIndex = messageIndex
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguageCode = targetLanguageCode
        self.translatedSubject = translatedSubject
        self.translatedBody = translatedBody
    }
}

/// Purpose preset for generating a cross-language stakeholder handoff cover email.
public enum ThreadCaseFileHandoffIntent: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveBriefing = "executive_briefing"
    case legalEscalation = "legal_escalation"
    case clientSignoff = "client_signoff"
    case vendorAuditFollowup = "vendor_audit_followup"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveBriefing: "doc.richtext"
        case .legalEscalation: "exclamationmark.triangle"
        case .clientSignoff: "signature"
        case .vendorAuditFollowup: "checklist"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadCaseFileAiL10n.string("cf_ai.handoff.intent.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executiveBriefing:
            "Executive Briefing: Deliver the compiled case file cleanly to leadership with headline outcomes, financial/schedule anchors, and next actions."
        case .legalEscalation:
            "Legal Escalation: Frame the dossier for counsel review, highlighting liability clauses, disputed terms, and exact exhibit references."
        case .clientSignoff:
            "Client Sign-off: Present finalized terms and commitments clearly and invite prompt written approval."
        case .vendorAuditFollowup:
            "Vendor Audit Follow-up: Request confirmation on invoice/PO reconciliation, remediation steps, and acceptance deadlines."
        }
    }
}

/// Register/tone preset for cross-language stakeholder handoff cover emails.
public enum ThreadCaseFileHandoffTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case formal
    case concise
    case diplomatic

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ThreadCaseFileAiL10n.string("cf_ai.handoff.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .formal: "Formal executive & legal register; structured, authoritative, and unambiguous."
        case .concise: "Crisp, high-signal bullet style respecting busy stakeholder time."
        case .diplomatic: "Constructive, collaborative tone that preserves goodwill while anchoring firm facts."
        }
    }
}

/// Editable cross-language stakeholder cover email draft with mother-tongue back-translation and fact check.
public struct ThreadCaseFileHandoffDraft: Codable, Sendable, Equatable {
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var targetLanguage: TranslationTargetLanguage
    public var intent: ThreadCaseFileHandoffIntent
    public var tone: ThreadCaseFileHandoffTone
    public var factCheck: ThreadCaseFileAiFactCheck
    public var isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case subject
        case body
        case backTranslation = "back_translation"
        case targetLanguage = "target_language"
        case intent
        case tone
        case factCheck = "fact_check"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        subject: String,
        body: String,
        backTranslation: String,
        targetLanguage: TranslationTargetLanguage,
        intent: ThreadCaseFileHandoffIntent,
        tone: ThreadCaseFileHandoffTone,
        factCheck: ThreadCaseFileAiFactCheck,
        isDemoFallback: Bool = false
    ) {
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.targetLanguage = targetLanguage
        self.intent = intent
        self.tone = tone
        self.factCheck = factCheck
        self.isDemoFallback = isDemoFallback
    }
}

/// SQLite KV cache envelope for AI executive briefs (24h TTL).
public struct ThreadCaseFileAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let brief: ThreadCaseFileAiBrief
    public let secondaryBrief: ThreadCaseFileAiSecondaryBrief?

    enum CodingKeys: String, CodingKey {
        case cachedAtTs = "cached_at_ts"
        case brief
        case secondaryBrief = "secondary_brief"
    }

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        brief: ThreadCaseFileAiBrief,
        secondaryBrief: ThreadCaseFileAiSecondaryBrief? = nil
    ) {
        self.cachedAtTs = cachedAtTs
        self.brief = brief
        self.secondaryBrief = secondaryBrief
    }
}

/// SQLite KV cache envelope for batch `[SEG N]` inline turn translations (24h TTL).
public struct ThreadCaseFileTurnsCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let translations: [String: ThreadCaseFileTurnTranslation]

    enum CodingKeys: String, CodingKey {
        case cachedAtTs = "cached_at_ts"
        case translations
    }

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        translations: [String: ThreadCaseFileTurnTranslation]
    ) {
        self.cachedAtTs = cachedAtTs
        self.translations = translations
    }
}
