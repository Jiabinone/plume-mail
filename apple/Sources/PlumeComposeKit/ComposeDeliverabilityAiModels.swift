import Foundation
import PlumeModels

/// Rewrite tone/strategy styles offered by the AI Bilingual Deliverability Coach.
public enum DeliverabilityRewriteStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case warmHuman = "warm_human"
    case conciseExecutive = "concise_executive"
    case lowFrictionFollowUp = "low_friction_follow_up"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .warmHuman: "heart.text.square"
        case .conciseExecutive: "bolt.horizontal.circle"
        case .lowFrictionFollowUp: "paperplane.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDeliverabilityAiL10n.string("deliverability_ai.style.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeDeliverabilityAiL10n.string("deliverability_ai.style.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Output language selector (`Auto` keeping draft language + 7 supported business languages).
public enum DeliverabilityTargetLanguageOption: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var translationTarget: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .zhHans: .zhHans
        case .en: .en
        case .ja: .ja
        case .ko: .ko
        case .fr: .fr
        case .de: .de
        case .es: .es
        }
    }

    public func displayName(localeCode: String) -> String {
        if let target = translationTarget {
            return target.nativeName
        }
        return ComposeDeliverabilityAiL10n.string("deliverability_ai.lang.auto", localeCode: localeCode)
    }

    public static func from(targetLanguage: TranslationTargetLanguage) -> DeliverabilityTargetLanguageOption {
        switch targetLanguage {
        case .zhHans: .zhHans
        case .en: .en
        case .ja: .ja
        case .ko: .ko
        case .fr: .fr
        case .de: .de
        case .es: .es
        }
    }
}

/// Category of deterministic factual token guarded across AI spam-safe rewrites.
public enum DeliverabilityFactKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case amount
    case date
    case url
    case email
    case identifier
    case number

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .amount: "dollarsign.circle"
        case .date: "calendar.badge.clock"
        case .url: "link"
        case .email: "envelope"
        case .identifier: "number.square"
        case .number: "number.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeDeliverabilityAiL10n.string("deliverability_ai.fact_kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Single factual preservation verification result comparing original draft vs. rewrite.
public struct DeliverabilityFactCheckItem: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let token: String
    public let kind: DeliverabilityFactKind
    public let preserved: Bool

    public init(
        id: String? = nil,
        token: String,
        kind: DeliverabilityFactKind,
        preserved: Bool
    ) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id ?? "\(kind.rawValue):\(trimmed.lowercased())"
        self.token = trimmed
        self.kind = kind
        self.preserved = preserved
    }
}

/// Provenance mode for a Deliverability Coach report.
public enum DeliverabilityCoachSourceMode: String, Codable, Sendable, Equatable {
    case ai
    case heuristic
    case demo
}

/// Codable bridge for `ComposeDeliverabilityReport` (keeps `ComposeDeliverabilityEngine.swift` unmodified).
private struct DeliverabilityReportSnapshot: Codable, Sendable, Equatable {
    struct SignalSnapshot: Codable, Sendable, Equatable {
        let kind: String
        let severity: String
        let deduction: Int
        let matchCount: Int
        let evidence: [String]
    }

    let score: Int
    let grade: String
    let signals: [SignalSnapshot]
    let canFixSubject: Bool
    let normalizedSubjectSuggestion: String?
    let analyzedLinkCount: Int

    init(report: ComposeDeliverabilityReport) {
        self.score = report.score
        self.grade = report.grade.rawValue
        self.signals = report.signals.map {
            SignalSnapshot(
                kind: $0.kind.rawValue,
                severity: $0.severity.rawValue,
                deduction: $0.deduction,
                matchCount: $0.matchCount,
                evidence: $0.evidence
            )
        }
        self.canFixSubject = report.canFixSubject
        self.normalizedSubjectSuggestion = report.normalizedSubjectSuggestion
        self.analyzedLinkCount = report.analyzedLinkCount
    }

    func toReport() -> ComposeDeliverabilityReport {
        let mappedSignals: [ComposeDeliverabilitySignal] = signals.compactMap { item in
            guard let kind = ComposeDeliverabilitySignalKind(rawValue: item.kind),
                  let severity = ComposeDeliverabilitySeverity(rawValue: item.severity) else {
                return nil
            }
            return ComposeDeliverabilitySignal(
                kind: kind,
                severity: severity,
                deduction: item.deduction,
                matchCount: item.matchCount,
                evidence: item.evidence
            )
        }
        return ComposeDeliverabilityReport(
            score: score,
            grade: ComposeDeliverabilityGrade(rawValue: grade) ?? .empty,
            signals: mappedSignals,
            canFixSubject: canFixSubject,
            normalizedSubjectSuggestion: normalizedSubjectSuggestion,
            analyzedLinkCount: analyzedLinkCount
        )
    }
}

/// Individual spam-trigger or cross-cultural tone finding surfaced by the Coach.
public struct DeliverabilityAiFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: String
    public let severity: ComposeDeliverabilitySeverity
    public let riskySnippet: String
    public let bilingualExplanation: String
    public let remediationTip: String

    enum CodingKeys: String, CodingKey {
        case id, category
        case severity = "severity_raw"
        case riskySnippet = "risky_snippet"
        case bilingualExplanation = "bilingual_explanation"
        case remediationTip = "remediation_tip"
    }

    public init(
        id: String = UUID().uuidString,
        category: String,
        severity: ComposeDeliverabilitySeverity,
        riskySnippet: String,
        bilingualExplanation: String,
        remediationTip: String
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.riskySnippet = riskySnippet
        self.bilingualExplanation = bilingualExplanation
        self.remediationTip = remediationTip
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.category = try container.decode(String.self, forKey: .category)
        let sevRaw = try container.decode(String.self, forKey: .severity)
        self.severity = ComposeDeliverabilitySeverity(rawValue: sevRaw) ?? .warning
        self.riskySnippet = try container.decode(String.self, forKey: .riskySnippet)
        self.bilingualExplanation = try container.decode(String.self, forKey: .bilingualExplanation)
        self.remediationTip = try container.decode(String.self, forKey: .remediationTip)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(category, forKey: .category)
        try container.encode(severity.rawValue, forKey: .severity)
        try container.encode(riskySnippet, forKey: .riskySnippet)
        try container.encode(bilingualExplanation, forKey: .bilingualExplanation)
        try container.encode(remediationTip, forKey: .remediationTip)
    }
}

/// One spam-safe subject + body rewrite variant with verified deterministic score delta and fact checks.
public struct DeliverabilityRewriteVariant: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let style: DeliverabilityRewriteStyle
    public var subject: String
    public var body: String
    public let rationale: String
    public let targetLanguageCode: String
    public var backTranslationSubject: String?
    public var backTranslationBody: String?
    public var postRewriteReport: ComposeDeliverabilityReport
    public var scoreDelta: Int
    public var factChecks: [DeliverabilityFactCheckItem]

    public var allFactsPreserved: Bool {
        factChecks.allSatisfy(\.preserved)
    }

    public var missingFactTokens: [String] {
        factChecks.filter { !$0.preserved }.map(\.token)
    }

    enum CodingKeys: String, CodingKey {
        case id, style, subject, body, rationale
        case targetLanguageCode = "target_language_code"
        case backTranslationSubject = "back_translation_subject"
        case backTranslationBody = "back_translation_body"
        case postRewriteReportSnapshot = "post_rewrite_report"
        case scoreDelta = "score_delta"
        case factChecks = "fact_checks"
    }

    public init(
        id: String? = nil,
        style: DeliverabilityRewriteStyle,
        subject: String,
        body: String,
        rationale: String,
        targetLanguageCode: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        postRewriteReport: ComposeDeliverabilityReport,
        scoreDelta: Int,
        factChecks: [DeliverabilityFactCheckItem]
    ) {
        self.id = id ?? style.rawValue
        self.style = style
        self.subject = subject
        self.body = body
        self.rationale = rationale
        self.targetLanguageCode = targetLanguageCode
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.postRewriteReport = postRewriteReport
        self.scoreDelta = scoreDelta
        self.factChecks = factChecks
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.style = try container.decode(DeliverabilityRewriteStyle.self, forKey: .style)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? style.rawValue
        self.subject = try container.decode(String.self, forKey: .subject)
        self.body = try container.decode(String.self, forKey: .body)
        self.rationale = try container.decode(String.self, forKey: .rationale)
        self.targetLanguageCode = try container.decode(String.self, forKey: .targetLanguageCode)
        self.backTranslationSubject = try container.decodeIfPresent(String.self, forKey: .backTranslationSubject)
        self.backTranslationBody = try container.decodeIfPresent(String.self, forKey: .backTranslationBody)
        let snapshot = try container.decode(DeliverabilityReportSnapshot.self, forKey: .postRewriteReportSnapshot)
        self.postRewriteReport = snapshot.toReport()
        self.scoreDelta = try container.decode(Int.self, forKey: .scoreDelta)
        self.factChecks = try container.decode([DeliverabilityFactCheckItem].self, forKey: .factChecks)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(style, forKey: .style)
        try container.encode(subject, forKey: .subject)
        try container.encode(body, forKey: .body)
        try container.encode(rationale, forKey: .rationale)
        try container.encode(targetLanguageCode, forKey: .targetLanguageCode)
        try container.encodeIfPresent(backTranslationSubject, forKey: .backTranslationSubject)
        try container.encodeIfPresent(backTranslationBody, forKey: .backTranslationBody)
        try container.encode(DeliverabilityReportSnapshot(report: postRewriteReport), forKey: .postRewriteReportSnapshot)
        try container.encode(scoreDelta, forKey: .scoreDelta)
        try container.encode(factChecks, forKey: .factChecks)
    }
}

/// Complete AI / Heuristic / Demo Deliverability Coach diagnostic and multi-variant rewrite report.
public struct DeliverabilityCoachReport: Codable, Sendable, Equatable {
    public let originalReport: ComposeDeliverabilityReport
    public let overallDiagnosis: String
    public let detectedDraftLanguage: String
    public let findings: [DeliverabilityAiFinding]
    public var variants: [DeliverabilityRewriteVariant]
    public let sourceMode: DeliverabilityCoachSourceMode
    public let generatedAt: Date

    enum CodingKeys: String, CodingKey {
        case originalReportSnapshot = "original_report"
        case overallDiagnosis = "overall_diagnosis"
        case detectedDraftLanguage = "detected_draft_language"
        case findings, variants
        case sourceMode = "source_mode"
        case generatedAt = "generated_at"
    }

    public init(
        originalReport: ComposeDeliverabilityReport,
        overallDiagnosis: String,
        detectedDraftLanguage: String,
        findings: [DeliverabilityAiFinding],
        variants: [DeliverabilityRewriteVariant],
        sourceMode: DeliverabilityCoachSourceMode,
        generatedAt: Date = Date()
    ) {
        self.originalReport = originalReport
        self.overallDiagnosis = overallDiagnosis
        self.detectedDraftLanguage = detectedDraftLanguage
        self.findings = findings
        self.variants = variants
        self.sourceMode = sourceMode
        self.generatedAt = generatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let snapshot = try container.decode(DeliverabilityReportSnapshot.self, forKey: .originalReportSnapshot)
        self.originalReport = snapshot.toReport()
        self.overallDiagnosis = try container.decode(String.self, forKey: .overallDiagnosis)
        self.detectedDraftLanguage = try container.decode(String.self, forKey: .detectedDraftLanguage)
        self.findings = try container.decode([DeliverabilityAiFinding].self, forKey: .findings)
        self.variants = try container.decode([DeliverabilityRewriteVariant].self, forKey: .variants)
        self.sourceMode = try container.decode(DeliverabilityCoachSourceMode.self, forKey: .sourceMode)
        self.generatedAt = try container.decode(Date.self, forKey: .generatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(DeliverabilityReportSnapshot(report: originalReport), forKey: .originalReportSnapshot)
        try container.encode(overallDiagnosis, forKey: .overallDiagnosis)
        try container.encode(detectedDraftLanguage, forKey: .detectedDraftLanguage)
        try container.encode(findings, forKey: .findings)
        try container.encode(variants, forKey: .variants)
        try container.encode(sourceMode, forKey: .sourceMode)
        try container.encode(generatedAt, forKey: .generatedAt)
    }
}

/// 12-hour TTL SQLite KV cache envelope (`deliverability_ai_v1:<lang>:<fp>`).
public struct DeliverabilityCoachCacheEnvelope: Codable, Sendable, Equatable {
    public static let defaultTTLSeconds: TimeInterval = 12 * 3600

    public let report: DeliverabilityCoachReport
    public let cachedAt: Date

    public init(report: DeliverabilityCoachReport, cachedAt: Date = Date()) {
        self.report = report
        self.cachedAt = cachedAt
    }

    public func isExpired(now: Date = Date(), ttl: TimeInterval = Self.defaultTTLSeconds) -> Bool {
        now.timeIntervalSince(cachedAt) > ttl
    }
}

/// Reversible Undo snapshot stored by `ComposeWindowView` after applying a Coach rewrite.
public struct ComposeDeliverabilityRewriteSnapshot: Equatable, Sendable {
    public let beforeSubject: String
    public let beforeBody: String
    public let afterSubject: String
    public let afterBody: String

    public init(
        beforeSubject: String,
        beforeBody: String,
        afterSubject: String,
        afterBody: String
    ) {
        self.beforeSubject = beforeSubject
        self.beforeBody = beforeBody
        self.afterSubject = afterSubject
        self.afterBody = afterBody
    }
}
