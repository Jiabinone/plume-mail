import Foundation
import PlumeModels

// MARK: - Reader Persona & Cultural Lens

/// Recipient persona and business-culture lens used to simulate first-glance reactions
/// and surface role-specific objections before sending a cross-language email.
package enum ComposeReaderPersona: String, CaseIterable, Identifiable, Codable, Sendable {
    case busyExecutive = "busy_executive"
    case procurementLegal = "procurement_legal"
    case eastAsianEnterprise = "east_asian_enterprise"
    case dachDirectBuyer = "dach_direct_buyer"
    case engineeringLead = "engineering_lead"

    package var id: String { rawValue }

    package var sfSymbol: String {
        switch self {
        case .busyExecutive: "crown"
        case .procurementLegal: "doc.text.magnifyingglass"
        case .eastAsianEnterprise: "building.2"
        case .dachDirectBuyer: "eurosign.circle"
        case .engineeringLead: "cpu"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ComposePersuasionLabL10n.string("persuasion.persona.\(rawValue).title", localeCode: localeCode)
    }

    package func localizedSubtitle(localeCode: String) -> String {
        ComposePersuasionLabL10n.string("persuasion.persona.\(rawValue).sub", localeCode: localeCode)
    }

    package var promptCulturalLens: String {
        switch self {
        case .busyExecutive:
            """
            Busy VP / C-Suite Executive (US/Global): Skims on mobile in ~10 seconds. Demands BLUF (Bottom Line Up Front), crisp ROI/impact numbers, clear decision ask with deadline, and zero rambling background. Rejects vague "just checking in" emails.
            """
        case .procurementLegal:
            """
            Enterprise Procurement & Legal Reviewer: Scrutinizes liability caps, SLA guarantees, pricing lock-in, auto-renewal traps, data residency/GDPR compliance, and missing redlines. Distrusts hand-wavy assurances without written clauses.
            """
        case .eastAsianEnterprise:
            """
            Japanese / Korean Enterprise Stakeholder: Values ringi consensus-building, face-saving cushioned framing, proper keigo/honorific deference, clear escalation safety, and explicit non-disruptive transition plans. Penalizes abrupt imperatives or unilateral deadlines.
            """
        case .dachDirectBuyer:
            """
            DACH / Northern European Direct Buyer: Values factual precision, formal Sie / structured clarity, zero hype/fluff, transparent TCO/unit breakdown, concrete milestone dates, and clear accountability. Penalizes American-style sales hyperbole.
            """
        case .engineeringLead:
            """
            Principal / Staff Engineering Lead: Ignores marketing buzzwords. Immediately checks latency/uptime SLAs, API compatibility, migration effort, rollback plan, security posture, and concrete technical owner.
            """
        }
    }
}

// MARK: - Target Language Picker

/// Target output language option for persuasion simulation and preemption clause drafting.
package enum PersuasionTargetLanguageOption: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto = "auto"
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    package var id: String { rawValue }

    package var translationTarget: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        switch self {
        case .auto:
            ComposePersuasionLabL10n.string("persuasion.lang.auto", localeCode: localeCode)
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    package var shortBadgeTitle: String {
        switch self {
        case .auto: "AUTO"
        case .en: "EN"
        case .zhHans: "ZH"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        case .es: "ES"
        }
    }
}

// MARK: - Severity & Likelihood Enums

package enum PersuasionObjectionSeverity: String, Codable, Sendable {
    case high
    case medium
    case low

    package init(rawFlexible: String?) {
        let norm = (rawFlexible ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "high", "critical", "blocker", "高":
            self = .high
        case "low", "minor", "info", "低":
            self = .low
        default:
            self = .medium
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ComposePersuasionLabL10n.string("persuasion.severity.\(rawValue)", localeCode: localeCode)
    }
}

package enum PersuasionReplyLikelihood: String, Codable, Sendable {
    case high
    case medium
    case low

    package init(rawFlexible: String?) {
        let norm = (rawFlexible ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "high", "strong", "likely", "高":
            self = .high
        case "low", "unlikely", "weak", "低":
            self = .low
        default:
            self = .medium
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ComposePersuasionLabL10n.string("persuasion.likelihood.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Local Metrics, Objections & Report

/// Zero-latency local heuristic pre-scan of the editable draft (excluding trailing signature).
package struct ComposePersuasionLocalMetrics: Equatable, Sendable {
    package let wordCount: Int
    package let estimatedSkimSeconds: Int
    package let askPositionLabel: String
    package let askBuriedWarning: Bool
    package let hedgeCount: Int
    package let hedgeExamples: [String]
    package let evidenceSignalCount: Int
    package let detectedLanguageCode: String

    package init(
        wordCount: Int,
        estimatedSkimSeconds: Int,
        askPositionLabel: String,
        askBuriedWarning: Bool,
        hedgeCount: Int,
        hedgeExamples: [String],
        evidenceSignalCount: Int,
        detectedLanguageCode: String
    ) {
        self.wordCount = wordCount
        self.estimatedSkimSeconds = estimatedSkimSeconds
        self.askPositionLabel = askPositionLabel
        self.askBuriedWarning = askBuriedWarning
        self.hedgeCount = hedgeCount
        self.hedgeExamples = hedgeExamples
        self.evidenceSignalCount = evidenceSignalCount
        self.detectedLanguageCode = detectedLanguageCode
    }
}

/// A predicted objection from the simulated recipient, paired with a selectable bilingual preemption clause.
package struct PredictedRecipientObjection: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let title: String
    package let severity: PersuasionObjectionSeverity
    package let recipientThought: String
    package let culturalRootCause: String
    package let preemptionClauseTarget: String
    package let preemptionClauseBackTranslation: String

    package init(
        id: String = UUID().uuidString,
        title: String,
        severity: PersuasionObjectionSeverity,
        recipientThought: String,
        culturalRootCause: String,
        preemptionClauseTarget: String,
        preemptionClauseBackTranslation: String
    ) {
        self.id = id
        self.title = title
        self.severity = severity
        self.recipientThought = recipientThought
        self.culturalRootCause = culturalRootCause
        self.preemptionClauseTarget = preemptionClauseTarget
        self.preemptionClauseBackTranslation = preemptionClauseBackTranslation
    }
}

/// Full simulation report containing verdict, top 3 objections, and strengthened bilingual draft.
package struct ComposePersuasionLabReport: Equatable, Codable, Sendable {
    package let persona: ComposeReaderPersona
    package let targetLanguageCode: String
    package let readinessScore: Int
    package let replyLikelihood: PersuasionReplyLikelihood
    package let firstImpressionMonologue: String
    package let askClarityDiagnosis: String
    package let objections: [PredictedRecipientObjection]
    package let upgradedSubject: String
    package let upgradedBodyTarget: String
    package let upgradedBodyBackTranslation: String
    package let isAiEnriched: Bool
    package let isDemoFallback: Bool
    package let latencyMs: Int

    package init(
        persona: ComposeReaderPersona,
        targetLanguageCode: String,
        readinessScore: Int,
        replyLikelihood: PersuasionReplyLikelihood,
        firstImpressionMonologue: String,
        askClarityDiagnosis: String,
        objections: [PredictedRecipientObjection],
        upgradedSubject: String,
        upgradedBodyTarget: String,
        upgradedBodyBackTranslation: String,
        isAiEnriched: Bool,
        isDemoFallback: Bool = false,
        latencyMs: Int = 0
    ) {
        self.persona = persona
        self.targetLanguageCode = targetLanguageCode
        self.readinessScore = max(0, min(100, readinessScore))
        self.replyLikelihood = replyLikelihood
        self.firstImpressionMonologue = firstImpressionMonologue
        self.askClarityDiagnosis = askClarityDiagnosis
        self.objections = objections
        self.upgradedSubject = upgradedSubject
        self.upgradedBodyTarget = upgradedBodyTarget
        self.upgradedBodyBackTranslation = upgradedBodyBackTranslation
        self.isAiEnriched = isAiEnriched
        self.isDemoFallback = isDemoFallback
        self.latencyMs = latencyMs
    }
}

/// Snapshot enabling lossless one-click undo back to the exact pre-apply subject and body.
package struct ComposePersuasionApplyUndoSnapshot: Equatable, Sendable {
    package let beforeSubject: String
    package let beforeBody: String
    package let afterSubject: String
    package let afterBody: String
    package let appliedKind: String

    package init(
        beforeSubject: String,
        beforeBody: String,
        afterSubject: String,
        afterBody: String,
        appliedKind: String
    ) {
        self.beforeSubject = beforeSubject
        self.beforeBody = beforeBody
        self.afterSubject = afterSubject
        self.afterBody = afterBody
        self.appliedKind = appliedKind
    }
}
