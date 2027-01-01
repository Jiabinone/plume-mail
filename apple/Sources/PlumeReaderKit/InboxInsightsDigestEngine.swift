import Foundation
import PlumeModels

/// Letter grade summarizing overall inbox hygiene and signal-to-noise ratio.
public enum InboxHealthGrade: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case f = "F"

    public static func from(score: Int) -> InboxHealthGrade {
        switch score {
        case 90...: return .a
        case 80..<90: return .b
        case 70..<80: return .c
        case 55..<70: return .d
        default: return .f
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        InboxInsightsDigestL10n.string("insights.digest.grade.\(rawValue.lowercased())", localeCode: localeCode)
    }
}

/// Priority tier for an actionable inbox health recommendation.
public enum InboxHealthRecommendationSeverity: String, Codable, Equatable, Hashable, Sendable {
    case positive
    case advisory
    case warning
}

/// A concise, localized recommendation derived from local inbox telemetry.
public struct InboxHealthRecommendation: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let severity: InboxHealthRecommendationSeverity
    public let title: String
    public let actionHint: String
    public let filterQuery: String?

    public init(
        id: String,
        severity: InboxHealthRecommendationSeverity,
        title: String,
        actionHint: String,
        filterQuery: String? = nil
    ) {
        self.id = id
        self.severity = severity
        self.title = title
        self.actionHint = actionHint
        self.filterQuery = filterQuery
    }
}

/// A high-volume, low-read-rate sender surfaced for quick filtering or VIP curation.
public struct NoisySenderCandidate: Codable, Equatable, Identifiable, Sendable {
    public var id: String { senderAddr }
    public let senderAddr: String
    public let senderName: String?
    public let totalCount: Int
    public let unreadCount: Int
    public let readRatePct: Double

    public init(
        senderAddr: String,
        senderName: String?,
        totalCount: Int,
        unreadCount: Int,
        readRatePct: Double
    ) {
        self.senderAddr = senderAddr
        self.senderName = senderName
        self.totalCount = totalCount
        self.unreadCount = unreadCount
        self.readRatePct = readRatePct
    }

    public init(sender: TopSenderInsight) {
        self.senderAddr = sender.senderAddr
        self.senderName = sender.senderName
        self.totalCount = sender.totalCount
        self.unreadCount = sender.unreadCount
        self.readRatePct = sender.readRatePct
    }

    public var displayTitle: String {
        if let name = senderName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return senderAddr
    }

    public var formattedReadRate: String {
        InboxInsightsReport.formatPercent(readRatePct)
    }

    public var searchFilterQuery: String {
        "from:\(senderAddr)"
    }
}

/// Complete deterministic health assessment derived from an `InboxInsightsReport`.
public struct InboxHealthAssessment: Codable, Equatable, Sendable {
    public let score: Int
    public let grade: InboxHealthGrade
    public let unreadRatio: Double
    public let automatedNoiseRatio: Double
    public let lowReadNoisySenderCount: Int
    public let needsReplyCount: Int
    public let noisySenders: [NoisySenderCandidate]
    public let recommendations: [InboxHealthRecommendation]

    public init(
        score: Int,
        grade: InboxHealthGrade,
        unreadRatio: Double,
        automatedNoiseRatio: Double,
        lowReadNoisySenderCount: Int,
        needsReplyCount: Int,
        noisySenders: [NoisySenderCandidate],
        recommendations: [InboxHealthRecommendation]
    ) {
        self.score = score
        self.grade = grade
        self.unreadRatio = unreadRatio
        self.automatedNoiseRatio = automatedNoiseRatio
        self.lowReadNoisySenderCount = lowReadNoisySenderCount
        self.needsReplyCount = needsReplyCount
        self.noisySenders = noisySenders
        self.recommendations = recommendations
    }
}

/// Supported file export formats for Inbox Insights Digests.
public enum InboxDigestExportFormat: String, Codable, CaseIterable, Sendable {
    case markdown
    case json

    public var fileExtension: String {
        switch self {
        case .markdown: return "md"
        case .json: return "json"
        }
    }
}

/// Versioned UTF-8 JSON export envelope for Inbox Insights Digests.
public struct InboxDigestJSONDocument: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let generatedAtIso: String
    public let generatedAtTs: Int64
    public let accountId: String?
    public let overview: InboxInsightsOverview
    public let categories: [CategoryBreakdownItem]
    public let topSenders: [TopSenderInsight]
    public let assessment: InboxHealthAssessment

    public init(
        schemaVersion: Int = 1,
        generatedAtIso: String,
        generatedAtTs: Int64,
        accountId: String?,
        overview: InboxInsightsOverview,
        categories: [CategoryBreakdownItem],
        topSenders: [TopSenderInsight],
        assessment: InboxHealthAssessment
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAtIso = generatedAtIso
        self.generatedAtTs = generatedAtTs
        self.accountId = accountId
        self.overview = overview
        self.categories = categories
        self.topSenders = topSenders
        self.assessment = assessment
    }
}

/// Pure-Swift local scoring, noisy-sender extraction, and Markdown/JSON digest renderer.
public enum InboxInsightsDigestEngine: Sendable {
    private static let noisySenderMinVolume = 3
    private static let noisySenderMaxReadRatePct = 45.0
    private static let scoringNoisySenderMaxReadRatePct = 40.0
    private static let maxNoisyCandidates = 4

    /// Computes a deterministic 0–100 health score, A–F grade, noisy sender candidates,
    /// and 1–3 localized actionable recommendations from an `InboxInsightsReport`.
    public static func assess(
        report: InboxInsightsReport,
        localeCode: String = "en"
    ) -> InboxHealthAssessment {
        let noisy = noisySenders(from: report)

        guard !report.isEmpty else {
            return InboxHealthAssessment(
                score: 100,
                grade: .a,
                unreadRatio: 0.0,
                automatedNoiseRatio: 0.0,
                lowReadNoisySenderCount: 0,
                needsReplyCount: 0,
                noisySenders: [],
                recommendations: [
                    InboxHealthRecommendation(
                        id: "empty_clear",
                        severity: .positive,
                        title: InboxInsightsDigestL10n.string("insights.digest.rec.empty.title", localeCode: localeCode),
                        actionHint: InboxInsightsDigestL10n.string("insights.digest.rec.empty.hint", localeCode: localeCode)
                    )
                ]
            )
        }

        let total = Double(max(1, report.overview.totalReceived))
        let unreadCount = max(0, report.overview.unreadCount)
        let unreadRatio = min(1.0, max(0.0, Double(unreadCount) / total))

        let automatedCount = report.categories.reduce(0) { sum, item in
            let cat = item.category.lowercased()
            if cat == "newsletters" || cat == "promotions" {
                return sum + max(0, item.count)
            }
            return sum
        }
        let automatedNoiseRatio = min(1.0, max(0.0, Double(automatedCount) / total))

        let lowReadNoisyCount = report.topSenders.filter {
            $0.totalCount >= noisySenderMinVolume && $0.readRatePct < scoringNoisySenderMaxReadRatePct
        }.count

        let needsReplyCount = max(0, report.overview.needsReplyCount)

        let unreadPenalty = unreadRatio * 40.0
        let noisePenalty = automatedNoiseRatio * 25.0
        let noisySenderPenalty = min(20.0, Double(lowReadNoisyCount) * 6.0)
        let needsReplyPenalty = min(15.0, Double(needsReplyCount) * 1.5)

        let rawScore = 100.0 - unreadPenalty - noisePenalty - noisySenderPenalty - needsReplyPenalty
        let score = max(0, min(100, Int(rawScore.rounded())))
        let grade = InboxHealthGrade.from(score: score)

        let recommendations = buildRecommendations(
            unreadCount: unreadCount,
            unreadRatio: unreadRatio,
            automatedNoiseRatio: automatedNoiseRatio,
            needsReplyCount: needsReplyCount,
            noisySenders: noisy,
            localeCode: localeCode
        )

        return InboxHealthAssessment(
            score: score,
            grade: grade,
            unreadRatio: unreadRatio,
            automatedNoiseRatio: automatedNoiseRatio,
            lowReadNoisySenderCount: lowReadNoisyCount,
            needsReplyCount: needsReplyCount,
            noisySenders: noisy,
            recommendations: recommendations
        )
    }

    /// Extracts up to 4 high-volume (`totalCount >= 3`) low-read-rate (`readRatePct < 45%`) senders,
    /// deterministically sorted by `unreadCount` desc, `totalCount` desc, `readRatePct` asc, `senderAddr` asc.
    public static func noisySenders(from report: InboxInsightsReport) -> [NoisySenderCandidate] {
        report.topSenders
            .filter { $0.totalCount >= noisySenderMinVolume && $0.readRatePct < noisySenderMaxReadRatePct }
            .sorted { lhs, rhs in
                if lhs.unreadCount != rhs.unreadCount {
                    return lhs.unreadCount > rhs.unreadCount
                }
                if lhs.totalCount != rhs.totalCount {
                    return lhs.totalCount > rhs.totalCount
                }
                if lhs.readRatePct != rhs.readRatePct {
                    return lhs.readRatePct < rhs.readRatePct
                }
                return lhs.senderAddr.localizedCaseInsensitiveCompare(rhs.senderAddr) == .orderedAscending
            }
            .prefix(maxNoisyCandidates)
            .map(NoisySenderCandidate.init(sender:))
    }

    /// Renders a clean, localized Markdown report with escaped table cells.
    public static func renderMarkdownDigest(
        report: InboxInsightsReport,
        assessment: InboxHealthAssessment,
        localeCode: String = "en",
        generatedAt: Date = Date(),
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0)!
    ) -> String {
        let timestamp = formatIsoTimestamp(generatedAt, timeZone: timeZone)
        let scopeValue: String = {
            if let accountId = report.accountId?.trimmingCharacters(in: .whitespacesAndNewlines), !accountId.isEmpty {
                return escapeMarkdownTableCell(accountId)
            }
            return InboxInsightsDigestL10n.string("insights.digest.md.meta_scope_unified", localeCode: localeCode)
        }()

        let unreadPctStr = InboxInsightsReport.formatPercent(assessment.unreadRatio * 100.0)
        let noisePctStr = InboxInsightsReport.formatPercent(assessment.automatedNoiseRatio * 100.0)

        var lines: [String] = []
        lines.append("# \(InboxInsightsDigestL10n.string("insights.digest.md.title", localeCode: localeCode))")
        lines.append("")
        lines.append("- **\(InboxInsightsDigestL10n.string("insights.digest.md.meta_window", localeCode: localeCode))**: \(InboxInsightsDigestL10n.format("insights.digest.md.meta_window_val", localeCode: localeCode, Int64(report.overview.windowDays)))")
        lines.append("- **\(InboxInsightsDigestL10n.string("insights.digest.md.meta_scope", localeCode: localeCode))**: \(scopeValue)")
        lines.append("- **\(InboxInsightsDigestL10n.string("insights.digest.md.meta_generated", localeCode: localeCode))**: \(timestamp)")
        lines.append("")

        lines.append("## \(InboxInsightsDigestL10n.string("insights.digest.md.sec_health", localeCode: localeCode))")
        lines.append("")
        lines.append(
            InboxInsightsDigestL10n.format(
                "insights.digest.md.health_summary",
                localeCode: localeCode,
                Int64(assessment.score),
                assessment.grade.localizedLabel(localeCode: localeCode),
                unreadPctStr,
                noisePctStr
            )
        )
        lines.append("")

        lines.append("## \(InboxInsightsDigestL10n.string("insights.digest.md.sec_kpis", localeCode: localeCode))")
        lines.append("")
        let colMetric = InboxInsightsDigestL10n.string("insights.digest.md.col_metric", localeCode: localeCode)
        let colValue = InboxInsightsDigestL10n.string("insights.digest.md.col_value", localeCode: localeCode)
        lines.append("| \(colMetric) | \(colValue) |")
        lines.append("| --- | ---: |")
        lines.append("| \(InboxInsightsL10n.string("insights.kpi.received", localeCode: localeCode)) | \(report.overview.totalReceived) |")
        lines.append("| \(InboxInsightsDigestL10n.string("insights.digest.md.col_unread", localeCode: localeCode)) | \(report.overview.unreadCount) |")
        lines.append("| \(InboxInsightsL10n.string("insights.kpi.read_rate", localeCode: localeCode)) | \(report.overview.formattedReadRate) |")
        lines.append("| \(InboxInsightsL10n.string("insights.kpi.avg_per_day", localeCode: localeCode)) | \(report.overview.formattedAvgPerDay) |")
        lines.append("| \(InboxInsightsL10n.string("insights.kpi.needs_reply", localeCode: localeCode)) | \(report.overview.needsReplyCount) |")
        lines.append("")

        if !report.categories.isEmpty {
            lines.append("## \(InboxInsightsDigestL10n.string("insights.digest.md.sec_categories", localeCode: localeCode))")
            lines.append("")
            let colCat = InboxInsightsDigestL10n.string("insights.digest.md.col_category", localeCode: localeCode)
            let colCount = InboxInsightsDigestL10n.string("insights.digest.md.col_count", localeCode: localeCode)
            let colShare = InboxInsightsDigestL10n.string("insights.digest.md.col_share", localeCode: localeCode)
            lines.append("| \(colCat) | \(colCount) | \(colShare) |")
            lines.append("| --- | ---: | ---: |")
            for item in report.categories {
                let name = escapeMarkdownTableCell(item.localizedName(localeCode: localeCode))
                lines.append("| \(name) | \(item.count) | \(item.formattedSharePct) |")
            }
            lines.append("")
        }

        if !assessment.noisySenders.isEmpty {
            lines.append("## \(InboxInsightsDigestL10n.string("insights.digest.md.sec_noisy", localeCode: localeCode))")
            lines.append("")
            for candidate in assessment.noisySenders {
                let name = escapeMarkdownTableCell(candidate.displayTitle)
                let addr = escapeMarkdownTableCell(candidate.senderAddr)
                let stats = InboxInsightsDigestL10n.format(
                    "insights.digest.noisy.stats",
                    localeCode: localeCode,
                    Int64(candidate.unreadCount),
                    candidate.formattedReadRate
                )
                lines.append("- **\(name)** (`\(addr)`) — \(stats) (`\(candidate.searchFilterQuery)`)")
            }
            lines.append("")
        }

        if !report.topSenders.isEmpty {
            lines.append("## \(InboxInsightsDigestL10n.string("insights.digest.md.sec_top_senders", localeCode: localeCode))")
            lines.append("")
            let cSender = InboxInsightsDigestL10n.string("insights.digest.md.col_sender", localeCode: localeCode)
            let cAddr = InboxInsightsDigestL10n.string("insights.digest.md.col_address", localeCode: localeCode)
            let cTotal = InboxInsightsDigestL10n.string("insights.digest.md.col_total", localeCode: localeCode)
            let cUnread = InboxInsightsDigestL10n.string("insights.digest.md.col_unread", localeCode: localeCode)
            let cRate = InboxInsightsDigestL10n.string("insights.digest.md.col_read_rate", localeCode: localeCode)
            lines.append("| \(cSender) | \(cAddr) | \(cTotal) | \(cUnread) | \(cRate) |")
            lines.append("| --- | --- | ---: | ---: | ---: |")
            for sender in report.topSenders {
                let title = escapeMarkdownTableCell(sender.displayTitle)
                let addr = escapeMarkdownTableCell(sender.senderAddr)
                lines.append("| \(title) | `\(addr)` | \(sender.totalCount) | \(sender.unreadCount) | \(sender.formattedReadRate) |")
            }
            lines.append("")
        }

        lines.append("## \(InboxInsightsDigestL10n.string("insights.digest.md.sec_recommendations", localeCode: localeCode))")
        lines.append("")
        for rec in assessment.recommendations {
            lines.append("- **\(rec.title)** — \(rec.actionHint)")
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// Renders a deterministic, pretty-printed UTF-8 JSON document for archival or automation.
    public static func renderJSONDigest(
        report: InboxInsightsReport,
        assessment: InboxHealthAssessment,
        generatedAt: Date = Date()
    ) throws -> String {
        let document = InboxDigestJSONDocument(
            schemaVersion: 1,
            generatedAtIso: formatIsoTimestamp(generatedAt, timeZone: TimeZone(secondsFromGMT: 0)!),
            generatedAtTs: Int64(generatedAt.timeIntervalSince1970),
            accountId: report.accountId,
            overview: report.overview,
            categories: report.categories,
            topSenders: report.topSenders,
            assessment: assessment
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(document)
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    /// Returns a sanitized filename such as `plume-inbox-digest-30d-2026-12-31.md`.
    public static func suggestedFilename(
        windowDays: Int,
        format: InboxDigestExportFormat,
        generatedAt: Date = Date(),
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0)!
    ) -> String {
        let safeDays = max(1, min(3650, windowDays))
        let dateStr = formatDateOnly(generatedAt, timeZone: timeZone)
        let raw = "plume-inbox-digest-\(safeDays)d-\(dateStr).\(format.fileExtension)"
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        return raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }.reduce(into: "") {
            $0.append($1)
        }
    }

    /// Escapes Markdown table pipes and flattens line breaks so cells stay single-line.
    public static func escapeMarkdownTableCell(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "|", with: "\\|")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Private Helpers

    private static func buildRecommendations(
        unreadCount: Int,
        unreadRatio: Double,
        automatedNoiseRatio: Double,
        needsReplyCount: Int,
        noisySenders: [NoisySenderCandidate],
        localeCode: String
    ) -> [InboxHealthRecommendation] {
        var recs: [InboxHealthRecommendation] = []

        if unreadRatio >= 0.20 || (unreadCount >= 10 && unreadRatio >= 0.12) {
            let pctStr = InboxInsightsReport.formatPercent(unreadRatio * 100.0)
            recs.append(
                InboxHealthRecommendation(
                    id: "unread_backlog",
                    severity: unreadRatio >= 0.40 ? .warning : .advisory,
                    title: InboxInsightsDigestL10n.format("insights.digest.rec.unread.title", localeCode: localeCode, pctStr),
                    actionHint: InboxInsightsDigestL10n.format("insights.digest.rec.unread.hint", localeCode: localeCode, Int64(unreadCount))
                )
            )
        }

        if let topNoisy = noisySenders.first {
            recs.append(
                InboxHealthRecommendation(
                    id: "noisy_senders",
                    severity: noisySenders.count >= 2 ? .warning : .advisory,
                    title: InboxInsightsDigestL10n.format("insights.digest.rec.noisy_senders.title", localeCode: localeCode, Int64(noisySenders.count)),
                    actionHint: InboxInsightsDigestL10n.format(
                        "insights.digest.rec.noisy_senders.hint",
                        localeCode: localeCode,
                        topNoisy.displayTitle,
                        topNoisy.formattedReadRate
                    ),
                    filterQuery: topNoisy.searchFilterQuery
                )
            )
        }

        if automatedNoiseRatio >= 0.25 {
            let noiseStr = InboxInsightsReport.formatPercent(automatedNoiseRatio * 100.0)
            recs.append(
                InboxHealthRecommendation(
                    id: "promo_noise",
                    severity: automatedNoiseRatio >= 0.45 ? .warning : .advisory,
                    title: InboxInsightsDigestL10n.format("insights.digest.rec.promo_noise.title", localeCode: localeCode, noiseStr),
                    actionHint: InboxInsightsDigestL10n.string("insights.digest.rec.promo_noise.hint", localeCode: localeCode)
                )
            )
        }

        if needsReplyCount >= 3 && recs.count < 3 {
            recs.append(
                InboxHealthRecommendation(
                    id: "needs_reply",
                    severity: needsReplyCount >= 6 ? .warning : .advisory,
                    title: InboxInsightsDigestL10n.format("insights.digest.rec.needs_reply.title", localeCode: localeCode, Int64(needsReplyCount)),
                    actionHint: InboxInsightsDigestL10n.string("insights.digest.rec.needs_reply.hint", localeCode: localeCode)
                )
            )
        }

        if recs.isEmpty {
            recs.append(
                InboxHealthRecommendation(
                    id: "healthy",
                    severity: .positive,
                    title: InboxInsightsDigestL10n.string("insights.digest.rec.healthy.title", localeCode: localeCode),
                    actionHint: InboxInsightsDigestL10n.string("insights.digest.rec.healthy.hint", localeCode: localeCode)
                )
            )
        }

        return Array(recs.prefix(3))
    }

    private static func formatDateOnly(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            comps.year ?? 1970,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    private static func formatIsoTimestamp(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let suffix = timeZone.secondsFromGMT() == 0 ? "Z" : ""
        return String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d%@",
            comps.year ?? 1970,
            comps.month ?? 1,
            comps.day ?? 1,
            comps.hour ?? 0,
            comps.minute ?? 0,
            comps.second ?? 0,
            suffix
        )
    }
}
