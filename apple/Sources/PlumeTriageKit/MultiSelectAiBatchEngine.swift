import Foundation
import PlumeModels

/// Pure, deterministic helper engine for Multi-Select AI Batch Intelligence:
/// selection fingerprinting, priority bucket partitioning, cross-language badges,
/// and grounded Markdown report generation.
public enum MultiSelectAiBatchEngine {
    /// Maximum number of messages dispatched per batch AI request.
    public static let maxBatchSize: Int = 20

    /// Stable fingerprint for detecting changes in the active multi-selection.
    public static func selectionFingerprint(for messages: [MessageSummary]) -> String {
        messages
            .map(\.id)
            .sorted()
            .joined(separator: "|")
    }

    /// Returns up to `limit` unique message IDs preserving the user's current list order.
    public static func cappedMessageIds(
        for messages: [MessageSummary],
        limit: Int = maxBatchSize
    ) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        let safeLimit = max(0, limit)
        for msg in messages {
            if seen.insert(msg.id).inserted {
                result.append(msg.id)
                if result.count >= safeLimit {
                    break
                }
            }
        }
        return result
    }

    /// Partitions live selected `MessageSummary` values into P0, P1, and P2 slices
    /// according to the AI triage plan (preserving original order within each bucket).
    public static func priorityBuckets(
        for report: MultiSelectAiBatchReport,
        in targets: [MessageSummary]
    ) -> MultiSelectAiPriorityBuckets {
        var priorityById: [String: MultiSelectAiPriority] = [:]
        for item in report.triageItems {
            priorityById[item.messageId] = item.priority
        }

        var p0: [MessageSummary] = []
        var p1: [MessageSummary] = []
        var p2: [MessageSummary] = []

        for msg in targets {
            guard let priority = priorityById[msg.id] else { continue }
            switch priority {
            case .p0: p0.append(msg)
            case .p1: p1.append(msg)
            case .p2: p2.append(msg)
            }
        }

        return MultiSelectAiPriorityBuckets(
            p0Messages: p0,
            p1Messages: p1,
            p2Messages: p2
        )
    }

    /// Normalizes a language tag (e.g. `"zh-Hans"`, `"en-US"`) into a compact uppercase badge.
    public static func normalizedLanguageBadge(_ code: String) -> String {
        let lower = code.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if lower.hasPrefix("zh") { return "ZH" }
        if lower.hasPrefix("en") { return "EN" }
        if lower.hasPrefix("ja") { return "JA" }
        if lower.hasPrefix("ko") { return "KO" }
        if lower.hasPrefix("fr") { return "FR" }
        if lower.hasPrefix("de") { return "DE" }
        if lower.hasPrefix("es") { return "ES" }
        let prefix = lower.split(separator: "-").first.map(String.init) ?? lower
        return prefix.isEmpty ? "EN" : prefix.uppercased()
    }

    /// Human-readable short output language name for the cross-language fusion badge.
    public static func localizedShortLanguageName(_ code: String, localeCode: String) -> String {
        let badge = normalizedLanguageBadge(code).lowercased()
        let key = "batch.ai.lang.short.\(badge)"
        let resolved = MultiSelectAiBatchL10n.string(key, localeCode: localeCode)
        return resolved == key ? badge.uppercased() : resolved
    }

    /// Builds a concise cross-language fusion badge string when multiple languages
    /// or cross-language translation occurred (e.g. `融合 EN/ZH/JA → 中文输出`).
    public static func languageFusionLabel(
        languagesDetected: [String],
        outputLanguage: String,
        localeCode: String
    ) -> String? {
        var uniqueBadges: [String] = []
        for lang in languagesDetected {
            let badge = normalizedLanguageBadge(lang)
            if !uniqueBadges.contains(badge) {
                uniqueBadges.append(badge)
            }
        }
        guard !uniqueBadges.isEmpty else { return nil }
        let outBadge = normalizedLanguageBadge(outputLanguage)
        let isCrossLanguage = uniqueBadges.count > 1 || uniqueBadges.contains { $0 != outBadge }
        guard isCrossLanguage else { return nil }

        let joined = uniqueBadges.joined(separator: "/")
        let targetName = localizedShortLanguageName(outputLanguage, localeCode: localeCode)
        return MultiSelectAiBatchL10n.format(
            "batch.ai.badge.fusion",
            localeCode: localeCode,
            joined,
            targetName
        )
    }

    /// Generates a copy-ready, grounded Markdown synthesis report including executive summary,
    /// cross-email findings, comparison matrix with `plume://message/<id>` deep links,
    /// and the P0/P1/P2 triage plan.
    public static func buildMarkdownReport(
        report: MultiSelectAiBatchReport,
        targets: [MessageSummary],
        localeCode: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let locale = Locale(identifier: localeCode)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        let messageById = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0) })
        let noSubject = MultiSelectAiBatchL10n.string("batch.ai.no_subject", localeCode: localeCode)
        let openLabel = MultiSelectAiBatchL10n.string("batch.ai.md.open", localeCode: localeCode)
        let outputName = localizedShortLanguageName(report.outputLanguage, localeCode: localeCode)

        var lines: [String] = [
            MultiSelectAiBatchL10n.format(
                "batch.ai.md.title",
                localeCode: localeCode,
                report.lens.localizedTitle(localeCode: localeCode)
            ),
            "",
            MultiSelectAiBatchL10n.format(
                "batch.ai.md.meta",
                localeCode: localeCode,
                formatter.string(from: now),
                Int64(report.analyzedCount),
                outputName
            ),
        ]

        if !report.languagesDetected.isEmpty {
            let langs = report.languagesDetected
                .map(normalizedLanguageBadge)
                .joined(separator: ", ")
            lines.append(
                MultiSelectAiBatchL10n.format("batch.ai.md.languages", localeCode: localeCode, langs)
            )
        }

        lines.append("")
        lines.append(MultiSelectAiBatchL10n.string("batch.ai.md.headline", localeCode: localeCode))
        lines.append("")
        lines.append(report.headline)

        if !report.keyFindings.isEmpty {
            lines.append("")
            lines.append(MultiSelectAiBatchL10n.string("batch.ai.md.findings", localeCode: localeCode))
            lines.append("")
            for finding in report.keyFindings {
                lines.append("- \(escapeInline(finding))")
            }
        }

        if !report.comparisonRows.isEmpty {
            lines.append("")
            lines.append(MultiSelectAiBatchL10n.string("batch.ai.md.comparison", localeCode: localeCode))
            lines.append("")
            let cSender = MultiSelectAiBatchL10n.string("batch.ai.md.col_sender", localeCode: localeCode)
            let cTopic = MultiSelectAiBatchL10n.string("batch.ai.md.col_topic", localeCode: localeCode)
            let cValue = MultiSelectAiBatchL10n.string("batch.ai.md.col_value", localeCode: localeCode)
            let cLang = MultiSelectAiBatchL10n.string("batch.ai.md.col_lang", localeCode: localeCode)
            let cSummary = MultiSelectAiBatchL10n.string("batch.ai.md.col_summary", localeCode: localeCode)
            let cSource = MultiSelectAiBatchL10n.string("batch.ai.md.col_source", localeCode: localeCode)

            lines.append("| \(cSender) | \(cTopic) | \(cValue) | \(cLang) | \(cSummary) | \(cSource) |")
            lines.append("| --- | --- | --- | --- | --- | --- |")

            for row in report.comparisonRows {
                let deepLink = PlumeDeepLinkBuilder.messageURLString(id: row.messageId)
                let lang = normalizedLanguageBadge(row.detectedLanguage)
                lines.append(
                    "| \(escapeTableCell(row.sender)) | \(escapeTableCell(row.topic)) | \(escapeTableCell(row.keyValue)) | \(lang) | \(escapeTableCell(row.translatedSummary)) | [\(openLabel)](\(deepLink)) |"
                )
            }
        }

        if !report.triageItems.isEmpty {
            lines.append("")
            lines.append(MultiSelectAiBatchL10n.string("batch.ai.md.triage", localeCode: localeCode))
            lines.append("")
            for item in report.triageItems {
                let msg = messageById[item.messageId]
                let sender = msg?.from.displayLabel ?? item.messageId
                let rawSubj = msg?.subject.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let subject = rawSubj.isEmpty ? noSubject : rawSubj
                let deepLink = PlumeDeepLinkBuilder.messageURLString(id: item.messageId)
                let actionLabel = item.recommendedAction.localizedLabel(localeCode: localeCode)
                lines.append(
                    "- **[\(item.priority.badgeCode) · \(actionLabel)]** \(escapeInline(sender)) — \(escapeInline(subject)): \(escapeInline(item.reason)) ([\(openLabel)](\(deepLink)))"
                )
            }
        }

        return lines.joined(separator: "\n")
    }

    private static func escapeInline(_ text: String) -> String {
        text
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private static func escapeTableCell(_ text: String) -> String {
        escapeInline(text).replacingOccurrences(of: "|", with: "\\|")
    }
}
