import Foundation

/// Overall letter grade summarizing inbox security posture.
public enum SecurityAuditGrade: String, Codable, Sendable, CaseIterable, Equatable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case f = "F"
}

/// Severity level for an individual [`SecurityAuditFinding`].
public enum SecurityAuditSeverity: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case high
    case medium
    case low

    public var id: String { rawValue }
}

/// A single actionable finding returned by `security.audit_inbox`.
public struct SecurityAuditFinding: Codable, Sendable, Equatable, Identifiable {
    public let severity: SecurityAuditSeverity
    public let category: String
    public let messageId: String?
    public let subject: String?
    public let senderAddr: String
    public let domain: String?
    public let detail: String
    public let dateTs: Int64

    public init(
        severity: SecurityAuditSeverity,
        category: String,
        messageId: String?,
        subject: String?,
        senderAddr: String,
        domain: String?,
        detail: String,
        dateTs: Int64
    ) {
        self.severity = severity
        self.category = category
        self.messageId = messageId
        self.subject = subject
        self.senderAddr = senderAddr
        self.domain = domain
        self.detail = detail
        self.dateTs = dateTs
    }

    public var id: String {
        "\(messageId ?? senderAddr)|\(category)|\(severity.rawValue)|\(dateTs)"
    }

    /// Normalized domain suitable for 1-click Domain Trust Policy remediation.
    public var remediationDomain: String? {
        if let domain, !domain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return DomainTrustPolicyHelper.normalizeDomainInput(senderAddr)
    }

    enum CodingKeys: String, CodingKey {
        case severity
        case category
        case messageId = "message_id"
        case subject
        case senderAddr = "sender_addr"
        case domain
        case detail
        case dateTs = "date_ts"
    }
}

/// Aggregate counters computed during a single-pass inbox security audit.
public struct SecurityAuditSummary: Codable, Sendable, Equatable {
    public let scannedMessages: Int
    public let highRiskCount: Int
    public let cautionCount: Int
    public let authFailureCount: Int
    public let punycodeCount: Int
    public let blockedDomainHits: Int
    public let suspiciousDomainHits: Int
    public let trackersBlocked: Int

    public init(
        scannedMessages: Int,
        highRiskCount: Int,
        cautionCount: Int,
        authFailureCount: Int,
        punycodeCount: Int,
        blockedDomainHits: Int,
        suspiciousDomainHits: Int,
        trackersBlocked: Int
    ) {
        self.scannedMessages = scannedMessages
        self.highRiskCount = highRiskCount
        self.cautionCount = cautionCount
        self.authFailureCount = authFailureCount
        self.punycodeCount = punycodeCount
        self.blockedDomainHits = blockedDomainHits
        self.suspiciousDomainHits = suspiciousDomainHits
        self.trackersBlocked = trackersBlocked
    }

    public static let empty = SecurityAuditSummary(
        scannedMessages: 0,
        highRiskCount: 0,
        cautionCount: 0,
        authFailureCount: 0,
        punycodeCount: 0,
        blockedDomainHits: 0,
        suspiciousDomainHits: 0,
        trackersBlocked: 0
    )

    public var policyHitsCount: Int {
        blockedDomainHits + suspiciousDomainHits
    }

    enum CodingKeys: String, CodingKey {
        case scannedMessages = "scanned_messages"
        case highRiskCount = "high_risk_count"
        case cautionCount = "caution_count"
        case authFailureCount = "auth_failure_count"
        case punycodeCount = "punycode_count"
        case blockedDomainHits = "blocked_domain_hits"
        case suspiciousDomainHits = "suspicious_domain_hits"
        case trackersBlocked = "trackers_blocked"
    }
}

/// Complete inbox security audit report returned by `security.audit_inbox`.
public struct SecurityAuditReport: Codable, Sendable, Equatable {
    public let grade: SecurityAuditGrade
    public let score: Int
    public let generatedAtTs: Int64
    public let summary: SecurityAuditSummary
    public let findings: [SecurityAuditFinding]

    public init(
        grade: SecurityAuditGrade,
        score: Int,
        generatedAtTs: Int64,
        summary: SecurityAuditSummary,
        findings: [SecurityAuditFinding]
    ) {
        self.grade = grade
        self.score = score
        self.generatedAtTs = generatedAtTs
        self.summary = summary
        self.findings = findings
    }

    public func filteredFindings(severity: SecurityAuditSeverity?) -> [SecurityAuditFinding] {
        guard let severity else { return findings }
        return findings.filter { $0.severity == severity }
    }

    public func count(for severity: SecurityAuditSeverity) -> Int {
        findings.reduce(into: 0) { acc, item in
            if item.severity == severity {
                acc += 1
            }
        }
    }

    enum CodingKeys: String, CodingKey {
        case grade
        case score
        case generatedAtTs = "generated_at_ts"
        case summary
        case findings
    }
}

/// Formats a [`SecurityAuditReport`] into a shareable Markdown report.
public enum SecurityAuditReportFormatter: Sendable {
    public static func toMarkdown(_ report: SecurityAuditReport, localeCode: String) -> String {
        let title = SecurityAuditL10n.string("security.audit.md.title", localeCode: localeCode)
        let gradeLine = SecurityAuditL10n.format(
            "security.audit.md.grade_line",
            localeCode: localeCode,
            report.grade.rawValue,
            Int64(report.score),
            Int64(report.summary.scannedMessages)
        )
        let summaryHeading = SecurityAuditL10n.string("security.audit.md.summary_heading", localeCode: localeCode)
        let findingsHeading = SecurityAuditL10n.string("security.audit.md.findings_heading", localeCode: localeCode)

        let isoDate = ISO8601DateFormatter().string(
            from: Date(timeIntervalSince1970: TimeInterval(report.generatedAtTs))
        )
        let generatedLine = SecurityAuditL10n.format(
            "security.audit.md.generated_at",
            localeCode: localeCode,
            isoDate
        )

        var lines: [String] = [
            "# \(title)",
            "",
            "- \(gradeLine)",
            "- \(generatedLine)",
            "",
            "## \(summaryHeading)",
            "",
            "- \(SecurityAuditL10n.string("security.audit.metric.auth_failures", localeCode: localeCode)): \(report.summary.authFailureCount)",
            "- \(SecurityAuditL10n.string("security.audit.metric.spoof_idn", localeCode: localeCode)): \(report.summary.punycodeCount)",
            "- \(SecurityAuditL10n.string("security.audit.metric.policy_hits", localeCode: localeCode)): \(report.summary.policyHitsCount) (\(report.summary.blockedDomainHits) / \(report.summary.suspiciousDomainHits))",
            "- \(SecurityAuditL10n.string("security.audit.metric.trackers_blocked", localeCode: localeCode)): \(report.summary.trackersBlocked)",
            "",
            "## \(findingsHeading) (\(report.findings.count))",
            "",
        ]

        if report.findings.isEmpty {
            lines.append(SecurityAuditL10n.string("security.audit.empty_desc", localeCode: localeCode))
        } else {
            for finding in report.findings {
                let sev = SecurityAuditL10n.severityLabel(finding.severity, localeCode: localeCode)
                let cat = SecurityAuditL10n.categoryLabel(finding.category, localeCode: localeCode)
                let subjectText = finding.subject?.trimmingCharacters(in: .whitespacesAndNewlines)
                let subjectSegment = (subjectText?.isEmpty == false) ? " — \(subjectText!)" : ""
                lines.append("- **[\(sev)] \(cat)** · `\(finding.senderAddr)`\(subjectSegment): \(finding.detail)")
            }
        }

        return lines.joined(separator: "\n")
    }
}
