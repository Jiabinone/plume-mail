import Foundation

/// Overall health state of the local SQLite FTS5 search index (`messages_fts`).
public enum SearchIndexStatus: String, Codable, Sendable, Equatable {
    case healthy
    case drift
    case corrupt

    public var symbolName: String {
        switch self {
        case .healthy: return "checkmark.shield.fill"
        case .drift: return "exclamationmark.triangle.fill"
        case .corrupt: return "xmark.octagon.fill"
        }
    }

    public func label(localeCode: String) -> String {
        switch self {
        case .healthy:
            return SearchIndexHealthL10n.string("fts_health.status.healthy", localeCode: localeCode)
        case .drift:
            return SearchIndexHealthL10n.string("fts_health.status.drift", localeCode: localeCode)
        case .corrupt:
            return SearchIndexHealthL10n.string("fts_health.status.corrupt", localeCode: localeCode)
        }
    }

    public func summary(localeCode: String) -> String {
        switch self {
        case .healthy:
            return SearchIndexHealthL10n.string("fts_health.status.healthy_desc", localeCode: localeCode)
        case .drift:
            return SearchIndexHealthL10n.string("fts_health.status.drift_desc", localeCode: localeCode)
        case .corrupt:
            return SearchIndexHealthL10n.string("fts_health.status.corrupt_desc", localeCode: localeCode)
        }
    }
}

/// Supported maintenance operations for the local SQLite FTS5 search index.
public enum SearchIndexAction: String, Codable, Sendable, CaseIterable, Identifiable {
    case integrityCheck = "integrity_check"
    case rebuild
    case optimize

    public var id: String { rawValue }

    public func label(localeCode: String) -> String {
        switch self {
        case .integrityCheck:
            return SearchIndexHealthL10n.string("fts_health.action.integrity_check", localeCode: localeCode)
        case .rebuild:
            return SearchIndexHealthL10n.string("fts_health.action.rebuild", localeCode: localeCode)
        case .optimize:
            return SearchIndexHealthL10n.string("fts_health.action.optimize", localeCode: localeCode)
        }
    }
}

/// Per-account search index coverage row returned by `search.index_health`.
public struct AccountIndexCoverage: Codable, Sendable, Equatable, Identifiable {
    public let accountId: String
    public let displayName: String
    public let messageCount: UInt64
    public let bodyCachedCount: UInt64
    public let indexedCount: UInt64
    public let missingCount: UInt64
    public let coveragePct: Double

    public var id: String { accountId }

    public var coverageRatio: Double {
        min(max(coveragePct / 100.0, 0.0), 1.0)
    }

    public var hasMissing: Bool { missingCount > 0 }

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case displayName = "display_name"
        case messageCount = "message_count"
        case bodyCachedCount = "body_cached_count"
        case indexedCount = "indexed_count"
        case missingCount = "missing_count"
        case coveragePct = "coverage_pct"
    }

    public init(
        accountId: String,
        displayName: String,
        messageCount: UInt64,
        bodyCachedCount: UInt64,
        indexedCount: UInt64,
        missingCount: UInt64,
        coveragePct: Double
    ) {
        self.accountId = accountId
        self.displayName = displayName
        self.messageCount = messageCount
        self.bodyCachedCount = bodyCachedCount
        self.indexedCount = indexedCount
        self.missingCount = missingCount
        self.coveragePct = coveragePct
    }
}

/// Footprint estimate for a single SQLite FTS5 shadow table (e.g. `messages_fts_data`).
public struct FtsShadowTableStat: Codable, Sendable, Equatable, Identifiable {
    public let tableName: String
    public let estimatedBytes: UInt64
    public let sizeAvailable: Bool

    public var id: String { tableName }

    enum CodingKeys: String, CodingKey {
        case tableName = "table_name"
        case estimatedBytes = "estimated_bytes"
        case sizeAvailable = "size_available"
    }

    public init(
        tableName: String,
        estimatedBytes: UInt64,
        sizeAvailable: Bool
    ) {
        self.tableName = tableName
        self.estimatedBytes = estimatedBytes
        self.sizeAvailable = sizeAvailable
    }
}

/// Diagnostic snapshot returned by `search.index_health`.
public struct SearchIndexHealthReport: Codable, Sendable, Equatable {
    public let status: SearchIndexStatus
    public let tokenizer: String
    public let messageCount: UInt64
    public let bodyCachedCount: UInt64
    public let ftsRowCount: UInt64
    public let orphanFtsCount: UInt64
    public let missingFtsCount: UInt64
    public let driftCount: UInt64
    public let coveragePct: Double
    public let ftsTotalBytes: UInt64
    public let dbstatAvailable: Bool
    public let integrityOk: Bool?
    public let integrityDetail: String?
    public let accounts: [AccountIndexCoverage]
    public let shadowTables: [FtsShadowTableStat]
    public let checkedAtTs: Int64

    public var coverageRatio: Double {
        min(max(coveragePct / 100.0, 0.0), 1.0)
    }

    public var needsAttention: Bool {
        status != .healthy || driftCount > 0 || integrityOk == false
    }

    enum CodingKeys: String, CodingKey {
        case status
        case tokenizer
        case messageCount = "message_count"
        case bodyCachedCount = "body_cached_count"
        case ftsRowCount = "fts_row_count"
        case orphanFtsCount = "orphan_fts_count"
        case missingFtsCount = "missing_fts_count"
        case driftCount = "drift_count"
        case coveragePct = "coverage_pct"
        case ftsTotalBytes = "fts_total_bytes"
        case dbstatAvailable = "dbstat_available"
        case integrityOk = "integrity_ok"
        case integrityDetail = "integrity_detail"
        case accounts
        case shadowTables = "shadow_tables"
        case checkedAtTs = "checked_at_ts"
    }

    public init(
        status: SearchIndexStatus,
        tokenizer: String,
        messageCount: UInt64,
        bodyCachedCount: UInt64,
        ftsRowCount: UInt64,
        orphanFtsCount: UInt64,
        missingFtsCount: UInt64,
        driftCount: UInt64,
        coveragePct: Double,
        ftsTotalBytes: UInt64,
        dbstatAvailable: Bool,
        integrityOk: Bool?,
        integrityDetail: String?,
        accounts: [AccountIndexCoverage],
        shadowTables: [FtsShadowTableStat],
        checkedAtTs: Int64
    ) {
        self.status = status
        self.tokenizer = tokenizer
        self.messageCount = messageCount
        self.bodyCachedCount = bodyCachedCount
        self.ftsRowCount = ftsRowCount
        self.orphanFtsCount = orphanFtsCount
        self.missingFtsCount = missingFtsCount
        self.driftCount = driftCount
        self.coveragePct = coveragePct
        self.ftsTotalBytes = ftsTotalBytes
        self.dbstatAvailable = dbstatAvailable
        self.integrityOk = integrityOk
        self.integrityDetail = integrityDetail
        self.accounts = accounts
        self.shadowTables = shadowTables
        self.checkedAtTs = checkedAtTs
    }

    /// Formats the FTS5 footprint or returns an unavailable placeholder when `dbstat` is absent.
    public func formattedTotalBytes(localeCode: String = "en") -> String {
        guard dbstatAvailable else {
            return SearchIndexHealthL10n.string("fts_health.shadow.unavailable_short", localeCode: localeCode)
        }
        return PlumeByteFormatter.format(ftsTotalBytes, localeCode: localeCode)
    }

    /// Formats coverage percentage with consistent decimal formatting.
    public static func formattedCoveragePct(_ pct: Double) -> String {
        let clamped = min(max(pct, 0.0), 100.0)
        if clamped == clamped.rounded() {
            return String(format: "%.0f%%", clamped)
        }
        return String(format: "%.1f%%", clamped)
    }

    /// Derives overall health status from drift count and optional integrity flag.
    public static func deriveStatus(driftCount: UInt64, integrityOk: Bool?) -> SearchIndexStatus {
        if integrityOk == false {
            return .corrupt
        }
        if driftCount > 0 {
            return .drift
        }
        return .healthy
    }

    /// Exports a privacy-safe Markdown diagnostic report containing only index metadata
    /// (zero email subjects, senders, or bodies).
    public func exportMarkdownReport(localeCode: String = "en") -> String {
        let iso = ISO8601DateFormatter()
        let timestamp = iso.string(from: Date(timeIntervalSince1970: TimeInterval(checkedAtTs)))
        let integrityText: String
        switch integrityOk {
        case .some(true): integrityText = "PASS"
        case .some(false): integrityText = "FAIL (\(integrityDetail ?? "unknown error"))"
        case .none: integrityText = "NOT_RUN"
        }

        var lines: [String] = [
            "# Plume Mail — FTS5 Search Index Health Report",
            "",
            "- **Status**: \(status.rawValue) (\(status.label(localeCode: localeCode)))",
            "- **Tokenizer**: `\(tokenizer)`",
            "- **Checked At**: `\(timestamp)`",
            "- **Messages**: \(messageCount)",
            "- **Cached Bodies**: \(bodyCachedCount)",
            "- **FTS5 Rows**: \(ftsRowCount)",
            "- **Missing Rows**: \(missingFtsCount)",
            "- **Orphan Rows**: \(orphanFtsCount)",
            "- **Total Drift**: \(driftCount)",
            "- **Coverage**: \(Self.formattedCoveragePct(coveragePct))",
            "- **FTS Footprint**: \(dbstatAvailable ? PlumeByteFormatter.format(ftsTotalBytes, localeCode: localeCode) : "dbstat unavailable")",
            "- **Integrity Check**: \(integrityText)",
            "",
            "## Per-Account Coverage",
            "",
            "| Account | Messages | Bodies | Indexed | Missing | Coverage |",
            "| --- | ---: | ---: | ---: | ---: | ---: |",
        ]

        if accounts.isEmpty {
            lines.append("| — | 0 | 0 | 0 | 0 | 100% |")
        } else {
            for acct in accounts {
                lines.append(
                    "| \(acct.displayName) (`\(acct.accountId)`) | \(acct.messageCount) | \(acct.bodyCachedCount) | \(acct.indexedCount) | \(acct.missingCount) | \(Self.formattedCoveragePct(acct.coveragePct)) |"
                )
            }
        }

        lines.append("")
        lines.append("## FTS5 Shadow Tables")
        lines.append("")
        lines.append("| Table | Estimated Size |")
        lines.append("| --- | ---: |")
        if shadowTables.isEmpty {
            lines.append("| — | — |")
        } else {
            for st in shadowTables {
                let sizeText = st.sizeAvailable
                    ? PlumeByteFormatter.format(st.estimatedBytes, localeCode: localeCode)
                    : "dbstat unavailable"
                lines.append("| `\(st.tableName)` | \(sizeText) |")
            }
        }

        return lines.joined(separator: "\n")
    }

    /// Deterministic sample report for `--demo` fallback previews and tests.
    public static func demoSample(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> SearchIndexHealthReport {
        SearchIndexHealthReport(
            status: .healthy,
            tokenizer: "trigram",
            messageCount: 148,
            bodyCachedCount: 148,
            ftsRowCount: 148,
            orphanFtsCount: 0,
            missingFtsCount: 0,
            driftCount: 0,
            coveragePct: 100.0,
            ftsTotalBytes: 2_457_600,
            dbstatAvailable: true,
            integrityOk: true,
            integrityDetail: nil,
            accounts: [
                AccountIndexCoverage(
                    accountId: "demo-work",
                    displayName: "Work",
                    messageCount: 96,
                    bodyCachedCount: 96,
                    indexedCount: 96,
                    missingCount: 0,
                    coveragePct: 100.0
                ),
                AccountIndexCoverage(
                    accountId: "demo-personal",
                    displayName: "Personal",
                    messageCount: 52,
                    bodyCachedCount: 52,
                    indexedCount: 52,
                    missingCount: 0,
                    coveragePct: 100.0
                ),
            ],
            shadowTables: [
                FtsShadowTableStat(tableName: "messages_fts_config", estimatedBytes: 4_096, sizeAvailable: true),
                FtsShadowTableStat(tableName: "messages_fts_content", estimatedBytes: 1_024_000, sizeAvailable: true),
                FtsShadowTableStat(tableName: "messages_fts_data", estimatedBytes: 1_294_336, sizeAvailable: true),
                FtsShadowTableStat(tableName: "messages_fts_docsize", estimatedBytes: 36_864, sizeAvailable: true),
                FtsShadowTableStat(tableName: "messages_fts_idx", estimatedBytes: 98_304, sizeAvailable: true),
            ],
            checkedAtTs: nowTs
        )
    }
}

/// Outcome returned by `search.maintain_index`.
public struct SearchIndexMaintenanceResult: Codable, Sendable, Equatable {
    public let action: SearchIndexAction
    public let succeeded: Bool
    public let durationMs: UInt64
    public let message: String?
    public let before: SearchIndexHealthReport
    public let after: SearchIndexHealthReport

    public var resolvedDriftCount: UInt64 {
        before.driftCount > after.driftCount ? before.driftCount - after.driftCount : 0
    }

    enum CodingKeys: String, CodingKey {
        case action
        case succeeded
        case durationMs = "duration_ms"
        case message
        case before
        case after
    }

    public init(
        action: SearchIndexAction,
        succeeded: Bool,
        durationMs: UInt64,
        message: String?,
        before: SearchIndexHealthReport,
        after: SearchIndexHealthReport
    ) {
        self.action = action
        self.succeeded = succeeded
        self.durationMs = durationMs
        self.message = message
        self.before = before
        self.after = after
    }
}
