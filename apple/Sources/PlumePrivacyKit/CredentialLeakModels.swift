import Foundation
import PlumeModels

/// High-risk credential or secret category detected in an email message.
public enum CredentialLeakCategory: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case apiKey = "api_key"
    case cloudAccessKey = "cloud_access_key"
    case privateKey = "private_key"
    case connectionString = "connection_string"
    case bearerOrJwt = "bearer_or_jwt"
    case recoveryCodes = "recovery_codes"

    public var id: String { rawValue }

    /// Precedence rank used when deduplicating overlapping findings.
    public var priority: Int {
        switch self {
        case .privateKey: 6
        case .cloudAccessKey: 5
        case .connectionString: 4
        case .apiKey: 3
        case .bearerOrJwt: 2
        case .recoveryCodes: 1
        }
    }

    public var systemImage: String {
        switch self {
        case .apiKey: "key.fill"
        case .cloudAccessKey: "cloud.fill"
        case .privateKey: "lock.doc.fill"
        case .connectionString: "cylinder.split.1x2.fill"
        case .bearerOrJwt: "person.badge.key.fill"
        case .recoveryCodes: "list.number"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakL10n.string("cred_leak.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Risk severity associated with a credential leak finding.
public enum CredentialLeakSeverity: String, CaseIterable, Identifiable, Codable, Sendable, Hashable, Comparable {
    case critical
    case high
    case medium

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .critical: 3
        case .high: 2
        case .medium: 1
        }
    }

    public static func < (lhs: CredentialLeakSeverity, rhs: CredentialLeakSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakL10n.string("cred_leak.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Remediation state tracked locally by SHA-256 fingerprint.
public enum CredentialLeakStatus: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case active
    case rotated
    case dismissed

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakL10n.string("cred_leak.status.\(rawValue)", localeCode: localeCode)
    }
}

/// Location in a message where the redacted secret was identified.
public enum CredentialLeakMatchLocation: String, CaseIterable, Codable, Sendable, Hashable {
    case subject
    case snippet
    case body

    public var priority: Int {
        switch self {
        case .subject: 3
        case .body: 2
        case .snippet: 1
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CredentialLeakL10n.string("cred_leak.location.\(rawValue)", localeCode: localeCode)
    }
}

/// Zero-plaintext representation of a credential leak finding.
/// Never stores the raw secret value—only a deterministic SHA-256 fingerprint prefix and masked preview.
public struct CredentialLeakFinding: Identifiable, Codable, Sendable, Hashable {
    public var id: String { fingerprint }
    public let fingerprint: String
    public let messageId: String
    public let accountId: String
    public let folderPath: String
    public let subject: String
    public let senderAddr: String
    public let receivedAtTs: Int64
    public let category: CredentialLeakCategory
    public let severity: CredentialLeakSeverity
    public let providerLabel: String
    public let maskedPreview: String
    public let matchLocation: CredentialLeakMatchLocation
    public var status: CredentialLeakStatus
    public let isDemoSample: Bool

    public init(
        fingerprint: String,
        messageId: String,
        accountId: String,
        folderPath: String,
        subject: String,
        senderAddr: String,
        receivedAtTs: Int64,
        category: CredentialLeakCategory,
        severity: CredentialLeakSeverity,
        providerLabel: String,
        maskedPreview: String,
        matchLocation: CredentialLeakMatchLocation,
        status: CredentialLeakStatus = .active,
        isDemoSample: Bool = false
    ) {
        self.fingerprint = fingerprint
        self.messageId = messageId
        self.accountId = accountId
        self.folderPath = folderPath
        self.subject = subject
        self.senderAddr = senderAddr
        self.receivedAtTs = receivedAtTs
        self.category = category
        self.severity = severity
        self.providerLabel = providerLabel
        self.maskedPreview = maskedPreview
        self.matchLocation = matchLocation
        self.status = status
        self.isDemoSample = isDemoSample
    }

    /// Deep link targeting the source message inside Plume Mail.
    public var deepLinkURL: String {
        PlumeDeepLinkBuilder.messageURLString(id: messageId, accountId: accountId)
    }

    /// Redacted single-line summary safe to copy to chat or incident tickets.
    public func redactedSummaryLine(localeCode: String) -> String {
        let sev = severity.localizedTitle(localeCode: localeCode)
        let statusText = status.localizedTitle(localeCode: localeCode)
        let subj = subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? CredentialLeakL10n.string("cred_leak.row.no_subject", localeCode: localeCode)
            : subject
        return "[\(sev)] \(providerLabel) · \(maskedPreview) · fp:\(fingerprint) · \(statusText) · \(subj) (\(senderAddr)) · \(deepLinkURL)"
    }
}

/// Aggregate KPI counters for the Credential Leak Radar.
/// `criticalCount`, `highCount`, and `mediumCount` track unresolved (`.active`) risk counts.
public struct CredentialLeakSummary: Sendable, Equatable {
    public let totalCount: Int
    public let criticalCount: Int
    public let highCount: Int
    public let mediumCount: Int
    public let activeCount: Int
    public let rotatedCount: Int
    public let dismissedCount: Int
    public let affectedMessageCount: Int

    public init(
        totalCount: Int,
        criticalCount: Int,
        highCount: Int,
        mediumCount: Int,
        activeCount: Int,
        rotatedCount: Int,
        dismissedCount: Int,
        affectedMessageCount: Int
    ) {
        self.totalCount = totalCount
        self.criticalCount = criticalCount
        self.highCount = highCount
        self.mediumCount = mediumCount
        self.activeCount = activeCount
        self.rotatedCount = rotatedCount
        self.dismissedCount = dismissedCount
        self.affectedMessageCount = affectedMessageCount
    }

    public static let empty = CredentialLeakSummary(
        totalCount: 0,
        criticalCount: 0,
        highCount: 0,
        mediumCount: 0,
        activeCount: 0,
        rotatedCount: 0,
        dismissedCount: 0,
        affectedMessageCount: 0
    )

    public static func summarize(_ findings: [CredentialLeakFinding]) -> CredentialLeakSummary {
        var critical = 0
        var high = 0
        var medium = 0
        var active = 0
        var rotated = 0
        var dismissed = 0
        var messageIds = Set<String>()

        for finding in findings {
            messageIds.insert(finding.messageId)
            switch finding.status {
            case .active:
                active += 1
                switch finding.severity {
                case .critical: critical += 1
                case .high: high += 1
                case .medium: medium += 1
                }
            case .rotated:
                rotated += 1
            case .dismissed:
                dismissed += 1
            }
        }

        return CredentialLeakSummary(
            totalCount: findings.count,
            criticalCount: critical,
            highCount: high,
            mediumCount: medium,
            activeCount: active,
            rotatedCount: rotated,
            dismissedCount: dismissed,
            affectedMessageCount: messageIds.count
        )
    }
}

/// Supported export formats for redacted compliance reports.
public enum CredentialLeakExportFormat: String, CaseIterable, Identifiable, Sendable {
    case markdown
    case csv

    public var id: String { rawValue }
}

// MARK: - Safe Redacted Report Exports

public extension CredentialLeakEngine {
    static func exportMarkdown(
        findings: [CredentialLeakFinding],
        localeCode: String,
        generatedAt: Date = Date()
    ) -> String {
        let summary = CredentialLeakSummary.summarize(findings)
        let timestamp = ISO8601DateFormatter().string(from: generatedAt)

        var lines: [String] = [
            "# \(CredentialLeakL10n.string("cred_leak.md.title", localeCode: localeCode))",
            "",
            "> \(CredentialLeakL10n.string("cred_leak.md.notice", localeCode: localeCode))",
            "",
            CredentialLeakL10n.format("cred_leak.md.generated_at", localeCode: localeCode, timestamp),
            "",
            "## \(CredentialLeakL10n.string("cred_leak.md.summary_heading", localeCode: localeCode))",
            "",
            "- \(CredentialLeakL10n.string("cred_leak.kpi.critical", localeCode: localeCode)): \(summary.criticalCount) · "
            + "\(CredentialLeakL10n.string("cred_leak.kpi.high", localeCode: localeCode)): \(summary.highCount) · "
            + "\(CredentialLeakL10n.string("cred_leak.kpi.active", localeCode: localeCode)): \(summary.activeCount) · "
            + "\(CredentialLeakL10n.string("cred_leak.kpi.rotated", localeCode: localeCode)): \(summary.rotatedCount) · "
            + "\(CredentialLeakL10n.string("cred_leak.kpi.affected_messages", localeCode: localeCode)): \(summary.affectedMessageCount)",
            "",
            "## \(CredentialLeakL10n.string("cred_leak.md.findings_heading", localeCode: localeCode))",
            "",
        ]

        if findings.isEmpty {
            lines.append(CredentialLeakL10n.string("cred_leak.md.empty", localeCode: localeCode))
            return lines.joined(separator: "\n")
        }

        let openLabel = CredentialLeakL10n.string("cred_leak.md.deep_link_label", localeCode: localeCode)
        for finding in findings {
            let sev = finding.severity.localizedTitle(localeCode: localeCode)
            let status = finding.status.localizedTitle(localeCode: localeCode)
            let loc = finding.matchLocation.localizedTitle(localeCode: localeCode)
            let subj = finding.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? CredentialLeakL10n.string("cred_leak.row.no_subject", localeCode: localeCode)
                : finding.subject
            lines.append(
                "- **[\(sev)] \(finding.providerLabel)** (`\(finding.maskedPreview)`) — "
                + "fp: `\(finding.fingerprint)` · \(status) · \(loc) · "
                + "\(subj) (`\(finding.senderAddr)`) · [\(openLabel)](\(finding.deepLinkURL))"
            )
        }

        return lines.joined(separator: "\n")
    }

    /// Exports findings as RFC 4180 CSV containing only masked previews and SHA-256 fingerprints.
    static func exportCSV(
        findings: [CredentialLeakFinding],
        includeUTF8BOM: Bool = true
    ) -> String {
        let header = [
            "fingerprint", "status", "severity", "category", "provider",
            "masked_preview", "match_location", "message_id", "account_id",
            "folder_path", "subject", "sender_addr", "received_at_ts",
            "deep_link", "is_demo_sample",
        ].joined(separator: ",")

        var rows: [String] = [header]
        for f in findings {
            let fields: [String] = [
                f.fingerprint, f.status.rawValue, f.severity.rawValue, f.category.rawValue, f.providerLabel,
                f.maskedPreview, f.matchLocation.rawValue, f.messageId, f.accountId,
                f.folderPath, f.subject, f.senderAddr, String(f.receivedAtTs),
                f.deepLinkURL, f.isDemoSample ? "true" : "false",
            ]
            rows.append(fields.map(escapeCSVField).joined(separator: ","))
        }

        let csv = rows.joined(separator: "\r\n")
        return includeUTF8BOM ? "\u{FEFF}\(csv)" : csv
    }

    private static let formulaLeadScalars: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r", "\n"]
    private static let formulaTrimmedScalars: Set<Unicode.Scalar> = ["=", "+", "-", "@"]

    private static func escapeCSVField(_ field: String) -> String {
        var text = field
        if let first = text.unicodeScalars.first,
           formulaLeadScalars.contains(first) ||
           (text.unicodeScalars.drop(while: { CharacterSet.whitespacesAndNewlines.contains($0) }).first.map {
               formulaTrimmedScalars.contains($0)
           } ?? false)
        {
            text = "'" + text
        }
        if text.contains(",") || text.contains("\"") || text.contains("\n") || text.contains("\r") || text.contains("\r\n") {
            let escaped = text.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return text
    }
}
