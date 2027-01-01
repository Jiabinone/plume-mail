import Foundation
import PlumeModels

/// High-level service category for discovered account registrations.
public enum ServiceCategory: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case devCloud = "dev_cloud"
    case aiTools = "ai_tools"
    case financeBank = "finance_bank"
    case productivity = "productivity"
    case workSaas = "work_saas"
    case shoppingTravel = "shopping_travel"
    case socialCommunity = "social_community"
    case other = "other"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .devCloud: "chevron.left.forwardslash.chevron.right"
        case .aiTools: "sparkles"
        case .financeBank: "building.columns.fill"
        case .productivity: "square.grid.2x2.fill"
        case .workSaas: "briefcase.fill"
        case .shoppingTravel: "bag.fill"
        case .socialCommunity: "bubble.left.and.bubble.right.fill"
        case .other: "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ServiceFootprintL10n.string("footprint.category.\(rawValue)", localeCode: localeCode)
    }
}

/// User-tracked migration or cleanup status for a registered service.
public enum ServiceMigrationStatus: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case unreviewed
    case keep
    case migrate
    case close

    public var id: String { rawValue }

    public var isReviewed: Bool {
        self != .unreviewed
    }

    public var systemImage: String {
        switch self {
        case .unreviewed: "circle.dashed"
        case .keep: "checkmark.circle.fill"
        case .migrate: "arrow.triangle.2.circlepath.circle.fill"
        case .close: "xmark.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ServiceFootprintL10n.string("footprint.status.\(rawValue)", localeCode: localeCode)
    }
}

/// Aggregated footprint record for a single normalized service domain across all accounts.
public struct ServiceAccountRecord: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public var serviceDomain: String
    public var displayName: String
    public var category: ServiceCategory
    public var aliasesUsed: [String]
    public var accountIds: [String]
    public var firstSeenTs: Int64
    public var lastActivityTs: Int64
    public var emailCount: Int
    public var securitySignalCount: Int
    public var hasPasswordResetSignal: Bool
    public var hasWelcomeSignal: Bool
    public var latestMessageId: String
    public var latestSubject: String
    public var migrationStatus: ServiceMigrationStatus
    public var isDemoSample: Bool

    public var deepLinkURL: String {
        let trimmed = latestMessageId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "plume://message/" }
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trimmed
        return "plume://message/\(encoded)"
    }

    public init(
        id: String? = nil,
        serviceDomain: String,
        displayName: String,
        category: ServiceCategory,
        aliasesUsed: [String],
        accountIds: [String],
        firstSeenTs: Int64,
        lastActivityTs: Int64,
        emailCount: Int,
        securitySignalCount: Int,
        hasPasswordResetSignal: Bool,
        hasWelcomeSignal: Bool,
        latestMessageId: String,
        latestSubject: String,
        migrationStatus: ServiceMigrationStatus = .unreviewed,
        isDemoSample: Bool = false
    ) {
        let normalizedId = (id ?? serviceDomain).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = normalizedId
        self.serviceDomain = serviceDomain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.displayName = displayName
        self.category = category
        self.aliasesUsed = aliasesUsed
        self.accountIds = accountIds
        self.firstSeenTs = firstSeenTs
        self.lastActivityTs = lastActivityTs
        self.emailCount = emailCount
        self.securitySignalCount = securitySignalCount
        self.hasPasswordResetSignal = hasPasswordResetSignal
        self.hasWelcomeSignal = hasWelcomeSignal
        self.latestMessageId = latestMessageId
        self.latestSubject = latestSubject
        self.migrationStatus = migrationStatus
        self.isDemoSample = isDemoSample
    }
}

/// Services grouped under a single receiving email address or `+tag` alias.
public struct AliasExposureBucket: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String { aliasEmail }
    public var aliasEmail: String
    public var isPlusAlias: Bool
    public var plusTag: String?
    public var serviceCount: Int
    public var services: [ServiceAccountRecord]

    public var pendingActionCount: Int {
        services.filter { $0.migrationStatus == .migrate || $0.migrationStatus == .close }.count
    }

    public var unreviewedCount: Int {
        services.filter { $0.migrationStatus == .unreviewed }.count
    }

    public init(
        aliasEmail: String,
        isPlusAlias: Bool,
        plusTag: String?,
        serviceCount: Int? = nil,
        services: [ServiceAccountRecord]
    ) {
        self.aliasEmail = aliasEmail
        self.isPlusAlias = isPlusAlias
        self.plusTag = plusTag
        self.services = services
        self.serviceCount = serviceCount ?? services.count
    }
}

/// Portfolio-level KPI summary across discovered services and aliases.
public struct ServiceFootprintSummary: Codable, Sendable, Equatable {
    public var totalServices: Int
    public var uniqueAliases: Int
    public var plusAliasCount: Int
    public var withSecurityCount: Int
    public var unreviewedCount: Int
    public var keepCount: Int
    public var migrateCount: Int
    public var closeCount: Int
    public var completionRatio: Double

    public var pendingActionCount: Int {
        migrateCount + closeCount
    }

    public var reviewedCount: Int {
        keepCount + migrateCount + closeCount
    }

    public static let empty = ServiceFootprintSummary(
        totalServices: 0,
        uniqueAliases: 0,
        plusAliasCount: 0,
        withSecurityCount: 0,
        unreviewedCount: 0,
        keepCount: 0,
        migrateCount: 0,
        closeCount: 0,
        completionRatio: 0
    )

    public init(
        totalServices: Int,
        uniqueAliases: Int,
        plusAliasCount: Int,
        withSecurityCount: Int,
        unreviewedCount: Int,
        keepCount: Int,
        migrateCount: Int,
        closeCount: Int,
        completionRatio: Double
    ) {
        self.totalServices = totalServices
        self.uniqueAliases = uniqueAliases
        self.plusAliasCount = plusAliasCount
        self.withSecurityCount = withSecurityCount
        self.unreviewedCount = unreviewedCount
        self.keepCount = keepCount
        self.migrateCount = migrateCount
        self.closeCount = closeCount
        self.completionRatio = completionRatio
    }
}

// MARK: - Markdown & Formula-Safe RFC 4180 CSV Exports

public extension ServiceFootprintEngine {
    static func exportMarkdownChecklist(
        _ records: [ServiceAccountRecord],
        localeCode: String,
        generatedAt: Date = Date()
    ) -> String {
        let summary = summarize(records)
        let timestamp = ISO8601DateFormatter().string(from: generatedAt)

        var lines: [String] = [
            "# \(ServiceFootprintL10n.string("footprint.md.title", localeCode: localeCode))",
            "",
            ServiceFootprintL10n.format("footprint.md.generated_at", localeCode: localeCode, timestamp),
            ServiceFootprintL10n.format(
                "footprint.md.summary",
                localeCode: localeCode,
                Int64(summary.totalServices),
                Int64(summary.uniqueAliases),
                Int64(summary.plusAliasCount),
                Int64(summary.keepCount),
                Int64(summary.migrateCount),
                Int64(summary.closeCount),
                Int64(summary.unreviewedCount)
            ),
            "",
        ]

        if records.isEmpty {
            lines.append(ServiceFootprintL10n.string("footprint.md.empty", localeCode: localeCode))
            return lines.joined(separator: "\n")
        }

        let aliasesLabel = ServiceFootprintL10n.string("footprint.md.aliases_label", localeCode: localeCode)
        let secLabel = ServiceFootprintL10n.string("footprint.md.security_label", localeCode: localeCode)
        let openLabel = ServiceFootprintL10n.string("footprint.md.open_link", localeCode: localeCode)

        for category in ServiceCategory.allCases {
            let group = records.filter { $0.category == category }
            guard !group.isEmpty else { continue }

            lines.append("## \(category.localizedTitle(localeCode: localeCode)) (\(group.count))")
            lines.append("")

            for rec in group {
                let checked = rec.migrationStatus == .keep ? "x" : " "
                let statusText = rec.migrationStatus.localizedTitle(localeCode: localeCode)
                let aliasText = rec.aliasesUsed.isEmpty ? "-" : rec.aliasesUsed.joined(separator: ", ")
                lines.append(
                    "- [\(checked)] **\(rec.displayName)** (`\(rec.serviceDomain)`) · [\(statusText)] · "
                    + "\(aliasesLabel): `\(aliasText)` · \(secLabel): \(rec.securitySignalCount) · "
                    + "[\(openLabel)](\(rec.deepLinkURL))"
                )
            }
            lines.append("")
        }

        return lines.joined(separator: "\n")
    }

    /// Exports an RFC 4180 CSV with UTF-8 BOM and spreadsheet formula-injection neutralization.
    static func exportCSV(
        _ records: [ServiceAccountRecord],
        includeUTF8BOM: Bool = true
    ) -> String {
        let header = [
            "service_domain", "display_name", "category", "migration_status",
            "aliases_used", "account_ids", "email_count", "security_signal_count",
            "has_password_reset", "has_welcome_signal", "first_seen_ts",
            "last_activity_ts", "latest_message_id", "latest_subject",
            "deep_link", "is_demo_sample",
        ].joined(separator: ",")

        var rows: [String] = [header]
        for rec in records {
            let fields: [String] = [
                rec.serviceDomain, rec.displayName, rec.category.rawValue, rec.migrationStatus.rawValue,
                rec.aliasesUsed.joined(separator: "; "), rec.accountIds.joined(separator: "; "),
                String(rec.emailCount), String(rec.securitySignalCount),
                rec.hasPasswordResetSignal ? "true" : "false",
                rec.hasWelcomeSignal ? "true" : "false",
                String(rec.firstSeenTs), String(rec.lastActivityTs),
                rec.latestMessageId, rec.latestSubject, rec.deepLinkURL,
                rec.isDemoSample ? "true" : "false",
            ]
            rows.append(fields.map { escapeCSVField(neutralizeFormulaCell($0)) }.joined(separator: ","))
        }

        let csv = rows.joined(separator: "\r\n")
        return includeUTF8BOM ? "\u{FEFF}\(csv)" : csv
    }

    private static let formulaTriggerScalars: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r", "\n"]
    private static let formulaTrimmedScalars: Set<Unicode.Scalar> = ["=", "+", "-", "@"]

    private static func neutralizeFormulaCell(_ cell: String) -> String {
        guard let first = cell.unicodeScalars.first else {
            return cell
        }
        if formulaTriggerScalars.contains(first) ||
            (cell.unicodeScalars.drop(while: { CharacterSet.whitespacesAndNewlines.contains($0) }).first.map {
                formulaTrimmedScalars.contains($0)
            } ?? false)
        {
            return "'\(cell)"
        }
        return cell
    }

    private static func escapeCSVField(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") || field.contains("\r\n") {
            return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return field
    }
}
