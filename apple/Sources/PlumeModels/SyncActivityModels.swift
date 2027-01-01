import Foundation

/// Severity level for a sync activity event.
public enum SyncActivityLevel: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case info
    case warn
    case error

    public var id: String { rawValue }

    public func label(localeCode: String) -> String {
        SyncActivityL10n.string("sync_activity.level.\(rawValue)", localeCode: localeCode)
    }
}

/// Lifecycle transition kind recorded in the daemon's sync activity ring buffer.
public enum SyncActivityKind: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case started
    case succeeded
    case idleEntered = "idle_entered"
    case backoff
    case error

    public var id: String { rawValue }

    public func label(localeCode: String) -> String {
        SyncActivityL10n.string("sync_activity.kind.\(rawValue)", localeCode: localeCode)
    }

    public var symbolName: String {
        switch self {
        case .started: return "arrow.triangle.2.circlepath"
        case .succeeded: return "checkmark.circle.fill"
        case .idleEntered: return "bolt.horizontal.circle.fill"
        case .backoff: return "clock.badge.exclamationmark.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }
}

/// Single chronological sync activity event returned by `sync.activity_log`.
public struct SyncActivityEntry: Codable, Sendable, Equatable, Identifiable {
    public let seq: UInt64
    public let ts: Int64
    public let accountId: String
    public let displayName: String
    public let email: String
    public let protocolName: String
    public let kind: SyncActivityKind
    public let level: SyncActivityLevel
    public let durationMs: UInt64?
    public let backoffSecs: UInt64?
    public let consecutiveErrors: UInt32
    public let message: String?

    public var id: String { "\(accountId)-\(ts)-\(seq)" }

    enum CodingKeys: String, CodingKey {
        case seq
        case ts
        case accountId = "account_id"
        case displayName = "display_name"
        case email
        case protocolName = "protocol"
        case kind
        case level
        case durationMs = "duration_ms"
        case backoffSecs = "backoff_secs"
        case consecutiveErrors = "consecutive_errors"
        case message
    }

    public init(
        seq: UInt64,
        ts: Int64,
        accountId: String,
        displayName: String,
        email: String,
        protocolName: String,
        kind: SyncActivityKind,
        level: SyncActivityLevel,
        durationMs: UInt64? = nil,
        backoffSecs: UInt64? = nil,
        consecutiveErrors: UInt32 = 0,
        message: String? = nil
    ) {
        self.seq = seq
        self.ts = ts
        self.accountId = accountId
        self.displayName = displayName
        self.email = email
        self.protocolName = protocolName
        self.kind = kind
        self.level = level
        self.durationMs = durationMs
        self.backoffSecs = backoffSecs
        self.consecutiveErrors = consecutiveErrors
        self.message = message
    }

    /// Compact display badge for the underlying mail protocol.
    public var protocolBadge: String {
        switch protocolName {
        case "gmail_api": return "Gmail API"
        case "microsoft_graph": return "Graph"
        case "jmap": return "JMAP"
        default: return "IMAP"
        }
    }
}

/// Aggregated KPI metrics over the returned sync activity entries.
public struct SyncActivitySummary: Codable, Sendable, Equatable {
    public let totalCount: Int
    public let successCount: Int
    public let warnCount: Int
    public let errorCount: Int
    public let avgDurationMs: UInt64?

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case successCount = "success_count"
        case warnCount = "warn_count"
        case errorCount = "error_count"
        case avgDurationMs = "avg_duration_ms"
    }

    public init(
        totalCount: Int,
        successCount: Int,
        warnCount: Int,
        errorCount: Int,
        avgDurationMs: UInt64? = nil
    ) {
        self.totalCount = totalCount
        self.successCount = successCount
        self.warnCount = warnCount
        self.errorCount = errorCount
        self.avgDurationMs = avgDurationMs
    }

    public static func from(entries: [SyncActivityEntry]) -> SyncActivitySummary {
        var successCount = 0
        var warnCount = 0
        var errorCount = 0
        var durationSum: UInt64 = 0
        var durationCount: UInt64 = 0

        for entry in entries {
            if entry.kind == .succeeded {
                successCount += 1
            }
            switch entry.level {
            case .info: break
            case .warn: warnCount += 1
            case .error: errorCount += 1
            }
            if let ms = entry.durationMs {
                let (next, overflow) = durationSum.addingReportingOverflow(ms)
                durationSum = overflow ? UInt64.max : next
                durationCount += 1
            }
        }

        let avg = durationCount > 0 ? durationSum / durationCount : nil
        return SyncActivitySummary(
            totalCount: entries.count,
            successCount: successCount,
            warnCount: warnCount,
            errorCount: errorCount,
            avgDurationMs: avg
        )
    }
}

/// Response payload returned by `sync.activity_log`.
public struct SyncActivityReport: Codable, Sendable, Equatable {
    public let generatedAtTs: Int64
    public let summary: SyncActivitySummary
    public let entries: [SyncActivityEntry]

    enum CodingKeys: String, CodingKey {
        case generatedAtTs = "generated_at_ts"
        case summary
        case entries
    }

    public init(
        generatedAtTs: Int64,
        summary: SyncActivitySummary,
        entries: [SyncActivityEntry]
    ) {
        self.generatedAtTs = generatedAtTs
        self.summary = summary
        self.entries = entries
    }

    /// Deterministic demo fallback mirroring the daemon's multi-protocol demo fixtures.
    public static func demoSample(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> SyncActivityReport {
        let entries: [SyncActivityEntry] = [
            SyncActivityEntry(
                seq: 12,
                ts: nowTs - 95,
                accountId: "gmail",
                displayName: "Personal Gmail",
                email: "jiabin@gmail.com",
                protocolName: "gmail_api",
                kind: .idleEntered,
                level: .info,
                message: "Push watch & IDLE channel active"
            ),
            SyncActivityEntry(
                seq: 23,
                ts: nowTs - 260,
                accountId: "work",
                displayName: "Work AliMail",
                email: "jiabin@studio.example.com",
                protocolName: "microsoft_graph",
                kind: .succeeded,
                level: .info,
                durationMs: 312,
                message: "Sync recovered; delta token updated"
            ),
            SyncActivityEntry(
                seq: 11,
                ts: nowTs - 619,
                accountId: "gmail",
                displayName: "Personal Gmail",
                email: "jiabin@gmail.com",
                protocolName: "gmail_api",
                kind: .succeeded,
                level: .info,
                durationMs: 184,
                message: "Fetched 3 new messages, 1 flag update"
            ),
            SyncActivityEntry(
                seq: 32,
                ts: nowTs - 1_140,
                accountId: "icloud",
                displayName: "iCloud",
                email: "jiabin@icloud.com",
                protocolName: "imap_smtp",
                kind: .backoff,
                level: .warn,
                durationMs: 640,
                backoffSecs: 30,
                consecutiveErrors: 2,
                message: "IMAP connection reset by peer (p99-imap.mail.me.com:993)"
            ),
            SyncActivityEntry(
                seq: 31,
                ts: nowTs - 1_162,
                accountId: "icloud",
                displayName: "iCloud",
                email: "jiabin@icloud.com",
                protocolName: "imap_smtp",
                kind: .error,
                level: .error,
                durationMs: 1_940,
                consecutiveErrors: 1,
                message: "IMAP login failed for imaps://[REDACTED]@p99-imap.mail.me.com:993"
            ),
        ]
        return SyncActivityReport(
            generatedAtTs: nowTs,
            summary: .from(entries: entries),
            entries: entries
        )
    }
}

/// Result returned by `sync.clear_activity_log`.
public struct SyncClearActivityLogResult: Codable, Sendable, Equatable {
    public let clearedCount: UInt64

    enum CodingKeys: String, CodingKey {
        case clearedCount = "cleared_count"
    }

    public init(clearedCount: UInt64) {
        self.clearedCount = clearedCount
    }
}

/// Formatting helpers for durations and timestamps in the Sync Activity Log Studio.
public enum SyncActivityFormatter {
    public static func duration(_ ms: UInt64?) -> String {
        guard let ms else { return "—" }
        if ms < 1_000 {
            return "\(ms) ms"
        }
        let secs = Double(ms) / 1_000.0
        return String(format: "%.2f s", secs)
    }

    public static func clockTime(ts: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    public static func isoTimestamp(ts: Int64) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

/// Defense-in-depth client-side credential scrubber mirroring the Rust daemon scrubber.
public enum SyncActivityScrubber {
    private static let maxChars = 280

    private static let urlCredRegex = try! NSRegularExpression(
        pattern: #"([A-Za-z][A-Za-z0-9+.\-]*://)([^/\s:@?#]+):([^/\s@?#]+)@"#,
        options: []
    )
    private static let authHeaderRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(authorization)\s*([:=])\s*(?:bearer|basic|digest|token|xoauth2)?\s*(?:"[^"]*"|'[^']*'|[^\s,;\"')\]}]+)"#,
        options: []
    )
    private static let bearerRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(bearer|xoauth2|basic)\s+[A-Za-z0-9._~+/=\-]{4,}"#,
        options: []
    )
    private static let kvSecretRegex = try! NSRegularExpression(
        pattern: #"(?i)(["']?(?:password|passwd|pwd|access_token|refresh_token|id_token|auth_token|token|client_secret|api_key|apikey|secret|cookie|set-cookie|session_id|x-api-key)["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|[^\s,;\"')\]}&]+)"#,
        options: []
    )

    public static func scrub(_ raw: String) -> String {
        let flattened = raw.unicodeScalars.map { scalar -> String in
            if CharacterSet.controlCharacters.contains(scalar) {
                return " "
            }
            return String(scalar)
        }.joined()

        var text = flattened
        text = replace(urlCredRegex, in: text, template: "$1[REDACTED]@")
        text = replace(authHeaderRegex, in: text, template: "$1$2 [REDACTED]")
        text = replace(bearerRegex, in: text, template: "$1 [REDACTED]")
        text = replace(kvSecretRegex, in: text, template: "$1[REDACTED]")

        let collapsed = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if collapsed.count <= maxChars {
            return collapsed
        }
        return String(collapsed.prefix(maxChars - 1)) + "…"
    }

    private static func replace(_ regex: NSRegularExpression, in text: String, template: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}

/// Generates a shareable, secret-scrubbed Markdown diagnostic report.
public enum SyncActivityMarkdownExporter {
    public static func format(report: SyncActivityReport, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        var lines: [String] = []
        lines.append(isZh ? "# Plume Mail — 同步活动诊断日志（已脱敏）" : "# Plume Mail — Scrubbed Sync Activity Diagnostic Log")
        lines.append("")
        let generated = SyncActivityFormatter.isoTimestamp(ts: report.generatedAtTs)
        lines.append("- **\(isZh ? "生成时间" : "Generated")**: `\(generated)`")
        lines.append("- **\(isZh ? "事件总数" : "Total Events")**: \(report.summary.totalCount)")
        lines.append("- **\(isZh ? "同步成功" : "Succeeded")**: \(report.summary.successCount)")
        lines.append("- **\(isZh ? "警告 / 退避" : "Warnings / Backoff")**: \(report.summary.warnCount)")
        lines.append("- **\(isZh ? "错误" : "Errors")**: \(report.summary.errorCount)")
        lines.append("- **\(isZh ? "平均耗时" : "Avg Duration")**: \(SyncActivityFormatter.duration(report.summary.avgDurationMs))")
        lines.append("")

        if report.entries.isEmpty {
            lines.append(isZh ? "_暂无同步活动记录。_" : "_No sync activity events recorded._")
            return lines.joined(separator: "\n")
        }

        lines.append(isZh ? "| 时间 | 账户 | 协议 | 级别 | 事件 | 耗时 | 详情 |" : "| Timestamp | Account | Protocol | Level | Event | Duration | Detail |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")

        for entry in report.entries {
            let ts = SyncActivityFormatter.isoTimestamp(ts: entry.ts)
            let acct = "\(entry.displayName) (`\(entry.accountId)`)"
            let proto = entry.protocolBadge
            let level = entry.level.rawValue.uppercased()
            let kind = entry.kind.label(localeCode: localeCode)
            let duration = SyncActivityFormatter.duration(entry.durationMs)
            var detailParts: [String] = []
            if let backoff = entry.backoffSecs {
                detailParts.append("retry=\(backoff)s")
            }
            if entry.consecutiveErrors > 0 {
                detailParts.append("errors=#\(entry.consecutiveErrors)")
            }
            if let msg = entry.message, !msg.isEmpty {
                detailParts.append(SyncActivityScrubber.scrub(msg).replacingOccurrences(of: "|", with: "\\|"))
            }
            let detail = detailParts.isEmpty ? "—" : detailParts.joined(separator: " · ")
            lines.append("| `\(ts)` | \(acct) | `\(proto)` | `\(level)` | \(kind) | `\(duration)` | \(detail) |")
        }

        return lines.joined(separator: "\n")
    }
}
