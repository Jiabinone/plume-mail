import Foundation
import Observation

/// Classification of factual drift, silent edits, contradictions, or scope creep detected across messages.
public enum FactDriftCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case all
    case priceTerms
    case dateDeadline
    case scopeDeliverable
    case ownershipDecision
    case quantitySpec
    case policyCondition

    public var id: String { rawValue }

    public static var filterCases: [FactDriftCategory] {
        allCases
    }

    public static var findingCases: [FactDriftCategory] {
        [.priceTerms, .dateDeadline, .scopeDeliverable, .ownershipDecision, .quantitySpec, .policyCondition]
    }

    public var sfSymbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .priceTerms: "dollarsign.circle"
        case .dateDeadline: "calendar.badge.exclamationmark"
        case .scopeDeliverable: "shippingbox"
        case .ownershipDecision: "person.2.wave.2"
        case .quantitySpec: "slider.horizontal.3"
        case .policyCondition: "doc.text.magnifyingglass"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadFactDriftAuditorL10n.string("fact_drift.category.\(rawValue)", localeCode: localeCode)
    }

    /// Normalizes free-form AI category strings into a canonical `FactDriftCategory`.
    public static func parse(_ raw: String?) -> FactDriftCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "priceterms", "price", "pricing", "payment", "fee", "cost", "budget", "vat", "tax", "invoice":
            return .priceTerms
        case "datedeadline", "date", "deadline", "schedule", "timeline", "eta", "deliverydate", "milestone":
            return .dateDeadline
        case "scopedeliverable", "scope", "scopecreep", "deliverable", "deliverables", "feature", "requirement":
            return .scopeDeliverable
        case "ownershipdecision", "ownership", "owner", "assignee", "decision", "approval", "signoff":
            return .ownershipDecision
        case "quantityspec", "quantity", "qty", "spec", "specification", "sla", "metric", "capacity":
            return .quantitySpec
        case "policycondition", "policy", "condition", "warranty", "legal", "compliance", "liability", "terms":
            return .policyCondition
        default:
            return .scopeDeliverable
        }
    }
}

/// Risk severity tier for a factual drift or contradiction finding.
public enum FactDriftSeverity: String, CaseIterable, Codable, Sendable, Comparable {
    case critical
    case warning
    case watch

    private var sortRank: Int {
        switch self {
        case .watch: 1
        case .warning: 2
        case .critical: 3
        }
    }

    public static func < (lhs: FactDriftSeverity, rhs: FactDriftSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public var sfSymbol: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .watch: "eye.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadFactDriftAuditorL10n.string("fact_drift.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> FactDriftSeverity {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "critical", "high", "severe", "blocker", "major":
            return .critical
        case "warning", "medium", "moderate", "drift":
            return .warning
        case "watch", "low", "info", "minor", "note":
            return .watch
        default:
            return .warning
        }
    }
}

/// Audit target scope: whole chronological thread vs internal consistency within the active message.
public enum FactDriftAuditScope: String, CaseIterable, Codable, Sendable, Identifiable {
    case fullThread
    case singleMessage

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ThreadFactDriftAuditorL10n.string("fact_drift.scope.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> FactDriftAuditScope {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        if norm == "singlemessage" || norm == "single" || norm == "thismessage" || norm == "message" {
            return .singleMessage
        }
        return .fullThread
    }
}

/// Overall factual consistency verdict across the audited messages.
public enum FactDriftVerdict: String, Codable, Sendable {
    case consistent
    case minorDrift
    case contradictionDetected

    public var sfSymbol: String {
        switch self {
        case .consistent: "checkmark.seal.fill"
        case .minorDrift: "exclamationmark.triangle.fill"
        case .contradictionDetected: "xmark.octagon.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadFactDriftAuditorL10n.string("fact_drift.verdict.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?, score: Int, findings: [FactDriftFinding]) -> FactDriftVerdict {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "consistent", "aligned", "clean", "ok":
            return findings.contains(where: { $0.severity == .critical }) ? .contradictionDetected : .consistent
        case "minordrift", "drift", "warning", "partial":
            return .minorDrift
        case "contradictiondetected", "contradiction", "conflict", "critical":
            return .contradictionDetected
        default:
            if findings.contains(where: { $0.severity == .critical }) || score < 65 {
                return .contradictionDetected
            }
            if !findings.isEmpty || score < 90 {
                return .minorDrift
            }
            return .consistent
        }
    }
}

/// Grounded evidence quote extracted from an earlier or later turn (or section) with bilingual translation.
public struct FactDriftEvidenceQuote: Codable, Sendable, Equatable {
    public var messageTag: String
    public var senderName: String
    public var timestampLabel: String
    public var originalQuote: String
    public var translatedQuote: String

    public init(
        messageTag: String,
        senderName: String,
        timestampLabel: String,
        originalQuote: String,
        translatedQuote: String
    ) {
        self.messageTag = messageTag
        self.senderName = senderName
        self.timestampLabel = timestampLabel
        self.originalQuote = originalQuote
        self.translatedQuote = translatedQuote
    }
}

/// Single audited discrepancy comparing an earlier statement against a later contradictory or shifted statement.
public struct FactDriftFinding: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var title: String
    public var category: FactDriftCategory
    public var severity: FactDriftSeverity
    public var earlier: FactDriftEvidenceQuote
    public var later: FactDriftEvidenceQuote
    public var bilingualImpact: String
    public var clarificationQuestion: String
    public var clarificationPointTarget: String
    public var clarificationPointNative: String

    public init(
        id: String = UUID().uuidString,
        title: String,
        category: FactDriftCategory,
        severity: FactDriftSeverity,
        earlier: FactDriftEvidenceQuote,
        later: FactDriftEvidenceQuote,
        bilingualImpact: String,
        clarificationQuestion: String,
        clarificationPointTarget: String,
        clarificationPointNative: String
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.severity = severity
        self.earlier = earlier
        self.later = later
        self.bilingualImpact = bilingualImpact
        self.clarificationQuestion = clarificationQuestion
        self.clarificationPointTarget = clarificationPointTarget
        self.clarificationPointNative = clarificationPointNative
    }
}

/// Complete consistency audit report with scorecard, evidence findings, and bilingual clarification scaffolding.
public struct ThreadFactDriftReport: Codable, Sendable, Equatable {
    public var consistencyScore: Int
    public var verdict: FactDriftVerdict
    public var scope: FactDriftAuditScope
    public var analyzedMessageCount: Int
    public var executiveSummary: String
    public var findings: [FactDriftFinding]
    public var clarificationOpeningTarget: String
    public var clarificationOpeningNative: String
    public var clarificationClosingTarget: String
    public var clarificationClosingNative: String
    public var generatedAt: Date
    public var isDemoData: Bool
    public var isAiEnriched: Bool

    public init(
        consistencyScore: Int,
        verdict: FactDriftVerdict,
        scope: FactDriftAuditScope,
        analyzedMessageCount: Int,
        executiveSummary: String,
        findings: [FactDriftFinding],
        clarificationOpeningTarget: String,
        clarificationOpeningNative: String,
        clarificationClosingTarget: String,
        clarificationClosingNative: String,
        generatedAt: Date = Date(),
        isDemoData: Bool = false,
        isAiEnriched: Bool = false
    ) {
        self.consistencyScore = min(100, max(0, consistencyScore))
        self.verdict = verdict
        self.scope = scope
        self.analyzedMessageCount = max(1, analyzedMessageCount)
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.clarificationOpeningTarget = clarificationOpeningTarget
        self.clarificationOpeningNative = clarificationOpeningNative
        self.clarificationClosingTarget = clarificationClosingTarget
        self.clarificationClosingNative = clarificationClosingNative
        self.generatedAt = generatedAt
        self.isDemoData = isDemoData
        self.isAiEnriched = isAiEnriched
    }

    public var criticalCount: Int {
        findings.filter { $0.severity == .critical }.count
    }

    public var warningCount: Int {
        findings.filter { $0.severity == .warning }.count
    }

    public var watchCount: Int {
        findings.filter { $0.severity == .watch }.count
    }

    public var unresolvedCount: Int {
        findings.count
    }
}

/// Zero-latency deterministic local pre-scan summary for the Reader toolbar indicator dot.
public struct FactDriftLocalCandidateSummary: Sendable, Equatable {
    public var candidateCount: Int
    public var currencyShifts: Int
    public var dateShifts: Int
    public var percentageShifts: Int
    public var hasMultiMessageThread: Bool

    public init(
        candidateCount: Int,
        currencyShifts: Int,
        dateShifts: Int,
        percentageShifts: Int = 0,
        hasMultiMessageThread: Bool
    ) {
        self.candidateCount = candidateCount
        self.currencyShifts = currencyShifts
        self.dateShifts = dateShifts
        self.percentageShifts = percentageShifts
        self.hasMultiMessageThread = hasMultiMessageThread
    }
}

/// Bounded in-memory `@MainActor` LRU cache (max 32 reports) for Thread Fact-Drift Audit reports.
@Observable
@MainActor
public final class ThreadFactDriftAuditorCache {
    public static let shared = ThreadFactDriftAuditorCache()
    public static let maxEntries = 32

    private var reportsByKey: [String: ThreadFactDriftReport] = [:]
    private var lruKeys: [String] = []

    public init() {}

    public func cacheKey(
        messageId: String,
        threadCount: Int,
        scope: FactDriftAuditScope,
        outputLocaleCode: String,
        replyTargetCode: String
    ) -> String {
        "\(messageId)|\(threadCount)|\(scope.rawValue)|\(outputLocaleCode)|\(replyTargetCode)"
    }

    public func report(forKey key: String) -> ThreadFactDriftReport? {
        guard let existing = reportsByKey[key] else { return nil }
        touchKey(key)
        return existing
    }

    public func store(_ report: ThreadFactDriftReport, forKey key: String) {
        reportsByKey[key] = report
        touchKey(key)
        while lruKeys.count > Self.maxEntries {
            let evicted = lruKeys.removeFirst()
            reportsByKey.removeValue(forKey: evicted)
        }
    }

    public func remove(forKey key: String) {
        reportsByKey.removeValue(forKey: key)
        lruKeys.removeAll { $0 == key }
    }

    public func hasAnyReport(forMessageId messageId: String) -> Bool {
        let prefix = "\(messageId)|"
        return reportsByKey.keys.contains { $0.hasPrefix(prefix) }
    }

    public func clear() {
        reportsByKey.removeAll()
        lruKeys.removeAll()
    }

    public var count: Int {
        reportsByKey.count
    }

    private func touchKey(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }
}
