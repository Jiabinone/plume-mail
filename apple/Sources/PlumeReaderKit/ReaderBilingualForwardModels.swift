import Foundation
import Observation
import PlumeModels

/// Target stakeholder role for an AI-synthesized bilingual executive forward brief.
public enum ForwardAudienceRole: String, CaseIterable, Codable, Identifiable, Sendable {
    case executive
    case financeLegal
    case engineeringOps
    case externalPartner

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .executive: "person.crop.rectangle.stack"
        case .financeLegal: "building.columns"
        case .engineeringOps: "wrench.and.screwdriver"
        case .externalPartner: "person.2.wave.2"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderBilingualForwardL10n.string("bilingual_forward.audience.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .executive:
            "Senior leadership / VP / CEO: lead with bottom-line business impact, strategic options, budget/timeline exposure, and a crisp yes/no decision ask."
        case .financeLegal:
            "Finance, procurement, or legal counsel: spotlight exact prices, currencies, payment terms, penalties, liability caps, SLA obligations, and compliance caveats."
        case .engineeringOps:
            "Engineering, SRE, or delivery operations: highlight technical blockers, dependencies, environment/system IDs, rollout dates, and explicit owner tasks."
        case .externalPartner:
            "External vendor, client, or cross-company partner: keep tone diplomatic, omit internal friction, focus on aligned milestones, shared deliverables, and open questions."
        }
    }
}

/// Primary handoff objective when forwarding the email to stakeholders.
public enum ForwardHandoffIntent: String, CaseIterable, Codable, Identifiable, Sendable {
    case blufDigest
    case decisionRequest
    case actionAssignment
    case fyiContext

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .blufDigest: "bolt.horizontal.circle"
        case .decisionRequest: "checkmark.seal"
        case .actionAssignment: "checklist"
        case .fyiContext: "info.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderBilingualForwardL10n.string("bilingual_forward.intent.\(rawValue)", localeCode: localeCode)
    }

    public func subjectTag(targetLanguage: TranslationTargetLanguage) -> String {
        switch (self, targetLanguage) {
        case (.blufDigest, .zhHans): "[高管摘要]"
        case (.decisionRequest, .zhHans): "[需拍板]"
        case (.actionAssignment, .zhHans): "[请跟进]"
        case (.fyiContext, .zhHans): "[知会]"
        case (.blufDigest, .ja): "[要旨]"
        case (.decisionRequest, .ja): "[要判断]"
        case (.actionAssignment, .ja): "[対応依頼]"
        case (.fyiContext, .ja): "[ご参考]"
        case (.blufDigest, _): "[BLUF]"
        case (.decisionRequest, _): "[Decision Needed]"
        case (.actionAssignment, _): "[Action Needed]"
        case (.fyiContext, _): "[FYI]"
        }
    }

    public var promptGuidance: String {
        switch self {
        case .blufDigest:
            "Synthesize a tight Bottom-Line-Up-Front executive brief summarizing what happened, why it matters, and key numbers."
        case .decisionRequest:
            "Frame around the exact approval, sign-off, or trade-off decision required from the recipient, including recommended choice and deadline."
        case .actionAssignment:
            "Clarify concrete next actions, suggested owner, dependencies, and due dates so the recipient can execute immediately."
        case .fyiContext:
            "Provide crisp situational awareness and context with zero artificial urgency while preserving critical commitments and dates."
        }
    }
}

/// Severity level for caveats, blockers, or open questions in a forward brief.
public enum ForwardRiskSeverity: String, CaseIterable, Codable, Identifiable, Sendable {
    case high
    case medium
    case info

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .high: "exclamationmark.octagon.fill"
        case .medium: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderBilingualForwardL10n.string("bilingual_forward.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> ForwardRiskSeverity {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "high", "critical", "blocker", "urgent", "高":
            return .high
        case "medium", "warn", "warning", "moderate", "中":
            return .medium
        default:
            return .info
        }
    }
}

/// Explicit decision, action ask, suggested owner, and deadline extracted for the forward recipient.
public struct ForwardDecisionAsk: Equatable, Codable, Sendable {
    public var askSummary: String
    public var suggestedOwner: String
    public var deadline: String

    public init(
        askSummary: String,
        suggestedOwner: String,
        deadline: String
    ) {
        self.askSummary = askSummary
        self.suggestedOwner = suggestedOwner
        self.deadline = deadline
    }
}

/// Severity-badged caveat or open question surfaced before forwarding.
public struct ForwardRiskCallout: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var severity: ForwardRiskSeverity
    public var title: String
    public var detail: String

    public init(
        id: String = UUID().uuidString,
        severity: ForwardRiskSeverity,
        title: String,
        detail: String
    ) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
    }
}

/// Grounded verbatim source quote paired with target-language translation and rationale.
public struct ForwardBilingualExcerpt: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var sourceQuote: String
    public var translatedQuote: String
    public var rationaleTag: String

    public init(
        id: String = UUID().uuidString,
        sourceQuote: String,
        translatedQuote: String,
        rationaleTag: String
    ) {
        self.id = id
        self.sourceQuote = sourceQuote
        self.translatedQuote = translatedQuote
        self.rationaleTag = rationaleTag
    }
}

/// Domain term preserved or translated for consistent executive handoff.
public struct ForwardGlossaryFootnote: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var sourceTerm: String
    public var targetTerm: String
    public var note: String

    public init(
        id: String = UUID().uuidString,
        sourceTerm: String,
        targetTerm: String,
        note: String
    ) {
        self.id = id
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.note = note
    }
}

/// Category of deterministic factual token audited by Fact Guard.
public enum ForwardFactKind: String, Codable, Sendable, Equatable {
    case currency
    case percentage
    case date
    case identifier

    public func localizedTitle(localeCode: String) -> String {
        ReaderBilingualForwardL10n.string("bilingual_forward.fact_kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Single deterministic fact-check item verifying whether a source token survived into the brief.
public struct ForwardFactGuardItem: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var token: String
    public var kind: ForwardFactKind
    public var preserved: Bool

    public init(
        id: String = UUID().uuidString,
        token: String,
        kind: ForwardFactKind,
        preserved: Bool
    ) {
        self.id = id
        self.token = token
        self.kind = kind
        self.preserved = preserved
    }
}

/// Aggregated deterministic verification report for currencies, percentages, dates, and IDs.
public struct ForwardFactGuardReport: Equatable, Codable, Sendable {
    public var items: [ForwardFactGuardItem]

    public init(items: [ForwardFactGuardItem]) {
        self.items = items
    }

    public var totalCount: Int { items.count }
    public var preservedCount: Int { items.filter(\.preserved).count }
    public var missingItems: [ForwardFactGuardItem] { items.filter { !$0.preserved } }
    public var isClean: Bool { missingItems.isEmpty }

    public static let empty = ForwardFactGuardReport(items: [])
}

/// User-configurable toggles controlling how the final forward email is assembled.
public struct ForwardAssemblyOptions: Equatable, Codable, Sendable {
    public var includeBilingualExcerpts: Bool
    public var includeGlossaryFootnotes: Bool
    public var appendOriginalMessage: Bool

    public init(
        includeBilingualExcerpts: Bool = true,
        includeGlossaryFootnotes: Bool = true,
        appendOriginalMessage: Bool = true
    ) {
        self.includeBilingualExcerpts = includeBilingualExcerpts
        self.includeGlossaryFootnotes = includeGlossaryFootnotes
        self.appendOriginalMessage = appendOriginalMessage
    }
}

/// Complete bilingual executive forward brief and stakeholder handoff package.
public struct ReaderBilingualForwardReport: Equatable, Codable, Sendable {
    public var detectedSourceLanguage: String
    public var targetLanguage: TranslationTargetLanguage
    public var audience: ForwardAudienceRole
    public var intent: ForwardHandoffIntent
    public var suggestedSubject: String
    public var blufHeadline: String
    public var executiveTakeaways: [String]
    public var decisionOrAsk: ForwardDecisionAsk
    public var riskCallouts: [ForwardRiskCallout]
    public var bilingualExcerpts: [ForwardBilingualExcerpt]
    public var glossaryFootnotes: [ForwardGlossaryFootnote]
    public var factGuard: ForwardFactGuardReport
    public var usedAi: Bool
    public var modelName: String?
    public var latencyMs: Int?
    public var tokens: Int?
    public var generatedAt: Date

    public init(
        detectedSourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        audience: ForwardAudienceRole,
        intent: ForwardHandoffIntent,
        suggestedSubject: String,
        blufHeadline: String,
        executiveTakeaways: [String],
        decisionOrAsk: ForwardDecisionAsk,
        riskCallouts: [ForwardRiskCallout],
        bilingualExcerpts: [ForwardBilingualExcerpt],
        glossaryFootnotes: [ForwardGlossaryFootnote],
        factGuard: ForwardFactGuardReport,
        usedAi: Bool,
        modelName: String? = nil,
        latencyMs: Int? = nil,
        tokens: Int? = nil,
        generatedAt: Date = Date()
    ) {
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.audience = audience
        self.intent = intent
        self.suggestedSubject = suggestedSubject
        self.blufHeadline = blufHeadline
        self.executiveTakeaways = executiveTakeaways
        self.decisionOrAsk = decisionOrAsk
        self.riskCallouts = riskCallouts
        self.bilingualExcerpts = bilingualExcerpts
        self.glossaryFootnotes = glossaryFootnotes
        self.factGuard = factGuard
        self.usedAi = usedAi
        self.modelName = modelName
        self.latencyMs = latencyMs
        self.tokens = tokens
        self.generatedAt = generatedAt
    }
}

/// Bounded session-scoped cache keyed by `(messageId, audience, intent, targetLanguage)`.
@Observable
@MainActor
public final class ReaderBilingualForwardCache {
    public static let shared = ReaderBilingualForwardCache()
    public static let maxEntries = 24

    private var reportsByKey: [String: ReaderBilingualForwardReport] = [:]
    private var lruKeys: [String] = []

    public init() {}

    public func cacheKey(
        messageId: String,
        audience: ForwardAudienceRole,
        intent: ForwardHandoffIntent,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        "\(messageId)|\(audience.rawValue)|\(intent.rawValue)|\(targetLanguage.rawValue)"
    }

    public func report(
        messageId: String,
        audience: ForwardAudienceRole,
        intent: ForwardHandoffIntent,
        targetLanguage: TranslationTargetLanguage
    ) -> ReaderBilingualForwardReport? {
        let key = cacheKey(
            messageId: messageId,
            audience: audience,
            intent: intent,
            targetLanguage: targetLanguage
        )
        guard let existing = reportsByKey[key] else { return nil }
        touchKey(key)
        return existing
    }

    public func store(_ report: ReaderBilingualForwardReport, forMessageId messageId: String) {
        let key = cacheKey(
            messageId: messageId,
            audience: report.audience,
            intent: report.intent,
            targetLanguage: report.targetLanguage
        )
        reportsByKey[key] = report
        touchKey(key)
        while lruKeys.count > Self.maxEntries {
            let evicted = lruKeys.removeFirst()
            reportsByKey.removeValue(forKey: evicted)
        }
    }

    public func hasAnyReport(forMessageId messageId: String) -> Bool {
        let prefix = "\(messageId)|"
        return reportsByKey.keys.contains { $0.hasPrefix(prefix) }
    }

    public func clear() {
        reportsByKey.removeAll()
        lruKeys.removeAll()
    }

    private func touchKey(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }
}
