import Foundation
import PlumeModels

/// Overall AI-assessed inbox health & triage discipline grade.
public enum InboxInsightsAiHealthGrade: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case f = "F"

    public static func from(raw: String?) -> InboxInsightsAiHealthGrade {
        guard let token = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().first else {
            return .c
        }
        switch token {
        case "A": return .a
        case "B": return .b
        case "C": return .c
        case "D": return .d
        case "F": return .f
        default: return .c
        }
    }

    public static func from(score: Int) -> InboxInsightsAiHealthGrade {
        switch score {
        case 90...: return .a
        case 80..<90: return .b
        case 70..<80: return .c
        case 55..<70: return .d
        default: return .f
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        InboxInsightsAiL10n.string("insights_ai.grade.\(rawValue.lowercased())", localeCode: localeCode)
    }
}

/// Classification of an AI-detected inbox bottleneck or work-habit pattern.
public enum InboxInsightsAiFindingKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case overload
    case noise
    case latency
    case focus

    public static func from(raw: String?) -> InboxInsightsAiFindingKind {
        let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        switch norm {
        case "overload": return .overload
        case "noise": return .noise
        case "latency": return .latency
        case "focus": return .focus
        default: return .focus
        }
    }

    public var systemImage: String {
        switch self {
        case .overload: return "tray.full.fill"
        case .noise: return "waveform.path.ecg"
        case .latency: return "clock.badge.exclamationmark"
        case .focus: return "moon.stars.fill"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        InboxInsightsAiL10n.string("insights_ai.finding.kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Priority severity for an AI audit finding.
public enum InboxInsightsAiSeverity: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case high
    case medium
    case tip

    public static func from(raw: String?) -> InboxInsightsAiSeverity {
        let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        switch norm {
        case "high", "critical", "urgent": return .high
        case "medium", "moderate", "advisory": return .medium
        default: return .tip
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        InboxInsightsAiL10n.string("insights_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Actionable bottleneck or noise pattern surfaced by the AI Executive Strategist.
public struct InboxInsightsAiFinding: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let kind: InboxInsightsAiFindingKind
    public let severity: InboxInsightsAiSeverity
    public let title: String
    public let detail: String
    public let targetSenderAddr: String?
    public let targetSenderDisplay: String?
    public let recommendedActionLabel: String

    public init(
        id: String,
        kind: InboxInsightsAiFindingKind,
        severity: InboxInsightsAiSeverity,
        title: String,
        detail: String,
        targetSenderAddr: String? = nil,
        targetSenderDisplay: String? = nil,
        recommendedActionLabel: String
    ) {
        self.id = id
        self.kind = kind
        self.severity = severity
        self.title = title
        self.detail = detail
        self.targetSenderAddr = targetSenderAddr
        self.targetSenderDisplay = targetSenderDisplay
        self.recommendedActionLabel = recommendedActionLabel
    }

    public var hasSenderTarget: Bool {
        guard let addr = targetSenderAddr?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !addr.isEmpty
    }

    public var senderFilterQuery: String? {
        guard let addr = targetSenderAddr?.trimmingCharacters(in: .whitespacesAndNewlines), !addr.isEmpty else {
            return nil
        }
        return "from:\(addr)"
    }

    public var resolvedSenderDisplay: String {
        if let display = targetSenderDisplay?.trimmingCharacters(in: .whitespacesAndNewlines), !display.isEmpty {
            return display
        }
        return targetSenderAddr ?? ""
    }
}

/// Concrete time-window focus rhythm or quiet-hours recommendation anchored to telemetry.
public struct InboxInsightsAiPlaybookStep: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let windowLabel: String
    public let title: String
    public let rationale: String

    public init(id: String, windowLabel: String, title: String, rationale: String) {
        self.id = id
        self.windowLabel = windowLabel
        self.title = title
        self.rationale = rationale
    }
}

/// Complete AI Executive Strategist & Work-Habits Audit report.
public struct InboxInsightsAiAuditReport: Codable, Equatable, Sendable {
    public let grade: InboxInsightsAiHealthGrade
    public let headline: String
    public let executiveSummary: String
    public let secondarySummary: String?
    public let findings: [InboxInsightsAiFinding]
    public let playbook: [InboxInsightsAiPlaybookStep]
    public let outputLanguage: TranslationTargetLanguage
    public let isHeuristicFallback: Bool
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        grade: InboxInsightsAiHealthGrade,
        headline: String,
        executiveSummary: String,
        secondarySummary: String? = nil,
        findings: [InboxInsightsAiFinding],
        playbook: [InboxInsightsAiPlaybookStep],
        outputLanguage: TranslationTargetLanguage,
        isHeuristicFallback: Bool,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.grade = grade
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.secondarySummary = secondarySummary
        self.findings = findings
        self.playbook = playbook
        self.outputLanguage = outputLanguage
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

/// Stakeholder communication templates supported in the Bilingual Digest Studio.
public enum InboxInsightsAiDigestKind: String, Codable, Equatable, Hashable, CaseIterable, Identifiable, Sendable {
    case weeklyOpsDigest = "weekly_ops_digest"
    case focusBoundaryNotice = "focus_boundary_notice"
    case delegationHandoffBrief = "delegation_handoff_brief"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .weeklyOpsDigest: return "chart.line.uptrend.xyaxis"
        case .focusBoundaryNotice: return "clock.badge.checkmark"
        case .delegationHandoffBrief: return "person.2.badge.gearshape"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        InboxInsightsAiL10n.string("insights_ai.digest.kind.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        InboxInsightsAiL10n.string("insights_ai.digest.kind_desc.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .weeklyOpsDigest:
            return "Weekly / Period Communication Ops Digest summarizing incoming volume, unread/reply posture, dominant mail categories, and triage focus."
        case .focusBoundaryNotice:
            return "Focus-Hours & SLA Response-Boundary Notice communicating clear check-in windows, peak traffic times, and expected turnaround SLA to stakeholders."
        case .delegationHandoffBrief:
            return "Inbox Delegation & Triage Handoff Brief detailing top recurring senders, high-noise newsletters/promotions to batch, and pending reply priorities."
        }
    }
}

/// Communication tone presets for stakeholder digest generation.
public enum InboxInsightsAiDigestTone: String, Codable, Equatable, Hashable, CaseIterable, Identifiable, Sendable {
    case executive
    case collaborative
    case concise
    case boundary

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        InboxInsightsAiL10n.string("insights_ai.digest.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executive:
            return "Crisp, executive-ready, metric-first, and high-signal."
        case .collaborative:
            return "Warm, transparent, team-aligned, and constructive."
        case .concise:
            return "Ultra-brief, scannable bullet points with zero filler."
        case .boundary:
            return "Polite yet firm about protected deep-work hours and realistic SLA expectations."
        }
    }
}

/// Generated cross-language stakeholder digest paired with optional back-translation.
public struct InboxInsightsAiDigestDraft: Codable, Equatable, Sendable {
    public let kind: InboxInsightsAiDigestKind
    public let tone: InboxInsightsAiDigestTone
    public let targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String?
    public var backTranslationBody: String?
    public let isHeuristicFallback: Bool
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        kind: InboxInsightsAiDigestKind,
        tone: InboxInsightsAiDigestTone,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        isHeuristicFallback: Bool,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.kind = kind
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

/// Single deterministic metric-preservation assertion for the Metric Fact Guard.
public struct InboxInsightsAiMetricGuardItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let expectedToken: String
    public let isPreserved: Bool

    public init(id: String, label: String, expectedToken: String, isPreserved: Bool) {
        self.id = id
        self.label = label
        self.expectedToken = expectedToken
        self.isPreserved = isPreserved
    }
}

/// Deterministic Metric Fact Guard evaluation across subject + body.
public struct InboxInsightsAiMetricGuardReport: Codable, Equatable, Sendable {
    public let items: [InboxInsightsAiMetricGuardItem]
    public let allPreserved: Bool
    public let preservedCount: Int
    public let totalCount: Int

    public init(items: [InboxInsightsAiMetricGuardItem]) {
        self.items = items
        self.totalCount = items.count
        self.preservedCount = items.filter(\.isPreserved).count
        self.allPreserved = items.allSatisfy(\.isPreserved)
    }
}

/// Versioned SQLite KV cache envelope with UTC timestamp for 24h TTL expiry.
public struct InboxInsightsAiCacheEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Equatable, Sendable {
    public let cachedAtTs: Int64
    public let payload: Payload

    public init(cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970), payload: Payload) {
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
