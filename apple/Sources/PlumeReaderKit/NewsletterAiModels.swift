import Foundation
import PlumeModels

/// Display mode for paragraph-level bilingual reading inside Subscription Feed cards.
public enum NewsletterBilingualDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case bilingual = "bilingual"
    case translationOnly = "translation_only"
    case originalOnly = "original_only"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .bilingual: "nl_ai.mode.bilingual"
        case .translationOnly: "nl_ai.mode.translation_only"
        case .originalOnly: "nl_ai.mode.original_only"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        NewsletterAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Single-issue AI editorial brief (translated headline, TL;DR, key takeaways, topic tags, time saved).
public struct NewsletterAiBrief: Codable, Sendable, Equatable {
    public let messageId: String
    public let sourceLanguage: String
    public let targetLanguage: String
    public let translatedHeadline: String
    public let tldr: String
    public let keyTakeaways: [String]
    public let topicTags: [String]
    public let readingMinutesSaved: Int
    public let generatedAtTs: Int64
    public let latencyMs: Int
    public let isDemoFallback: Bool
    public let fromCache: Bool

    public init(
        messageId: String,
        sourceLanguage: String,
        targetLanguage: String,
        translatedHeadline: String,
        tldr: String,
        keyTakeaways: [String],
        topicTags: [String],
        readingMinutesSaved: Int,
        generatedAtTs: Int64,
        latencyMs: Int,
        isDemoFallback: Bool,
        fromCache: Bool
    ) {
        self.messageId = messageId
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.translatedHeadline = translatedHeadline
        self.tldr = tldr
        self.keyTakeaways = keyTakeaways
        self.topicTags = topicTags
        self.readingMinutesSaved = max(1, readingMinutesSaved)
        self.generatedAtTs = generatedAtTs
        self.latencyMs = max(0, latencyMs)
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }

    public func withFromCache(_ cached: Bool) -> NewsletterAiBrief {
        NewsletterAiBrief(
            messageId: messageId,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            translatedHeadline: translatedHeadline,
            tldr: tldr,
            keyTakeaways: keyTakeaways,
            topicTags: topicTags,
            readingMinutesSaved: readingMinutesSaved,
            generatedAtTs: generatedAtTs,
            latencyMs: latencyMs,
            isDemoFallback: isDemoFallback,
            fromCache: cached
        )
    }
}

/// Single aligned paragraph pair for bilingual newsletter reading.
public struct NewsletterBilingualParagraph: Codable, Sendable, Identifiable, Equatable {
    public var id: Int { index }
    public let index: Int
    public let original: String
    public let translated: String

    public init(index: Int, original: String, translated: String) {
        self.index = index
        self.original = original
        self.translated = translated
    }
}

/// Paragraph-aligned bilingual translation payload for a single newsletter issue.
public struct NewsletterBilingualIssue: Codable, Sendable, Equatable {
    public let messageId: String
    public let targetLanguage: String
    public let translatedSubject: String
    public let paragraphs: [NewsletterBilingualParagraph]
    public let glossaryAppliedCount: Int
    public let isTruncated: Bool
    public let generatedAtTs: Int64
    public let latencyMs: Int
    public let isDemoFallback: Bool
    public let fromCache: Bool

    public init(
        messageId: String,
        targetLanguage: String,
        translatedSubject: String,
        paragraphs: [NewsletterBilingualParagraph],
        glossaryAppliedCount: Int,
        isTruncated: Bool = false,
        generatedAtTs: Int64,
        latencyMs: Int,
        isDemoFallback: Bool,
        fromCache: Bool
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.paragraphs = paragraphs
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.isTruncated = isTruncated
        self.generatedAtTs = generatedAtTs
        self.latencyMs = max(0, latencyMs)
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }

    public func withFromCache(_ cached: Bool) -> NewsletterBilingualIssue {
        NewsletterBilingualIssue(
            messageId: messageId,
            targetLanguage: targetLanguage,
            translatedSubject: translatedSubject,
            paragraphs: paragraphs,
            glossaryAppliedCount: glossaryAppliedCount,
            isTruncated: isTruncated,
            generatedAtTs: generatedAtTs,
            latencyMs: latencyMs,
            isDemoFallback: isDemoFallback,
            fromCache: cached
        )
    }
}

/// Must-read newsletter highlight inside a cross-issue theme group.
public struct NewsletterDigestHighlight: Codable, Sendable, Identifiable, Equatable {
    public var id: String { "\(messageId)|\(translatedTitle)" }
    public let messageId: String
    public let senderName: String
    public let translatedTitle: String
    public let whyItMatters: String

    public init(
        messageId: String,
        senderName: String,
        translatedTitle: String,
        whyItMatters: String
    ) {
        self.messageId = messageId
        self.senderName = senderName
        self.translatedTitle = translatedTitle
        self.whyItMatters = whyItMatters
    }
}

/// Thematic cluster grouping related newsletter issues in a cross-issue digest.
public struct NewsletterCrossIssueTheme: Codable, Sendable, Identifiable, Equatable {
    public var id: String { themeTitle }
    public let themeTitle: String
    public let summary: String
    public let mustReadItems: [NewsletterDigestHighlight]

    public init(
        themeTitle: String,
        summary: String,
        mustReadItems: [NewsletterDigestHighlight]
    ) {
        self.themeTitle = themeTitle
        self.summary = summary
        self.mustReadItems = mustReadItems
    }
}

/// Compiled cross-issue bilingual magazine briefing across multiple visible newsletters.
public struct NewsletterCrossIssueDigest: Codable, Sendable, Equatable {
    public let headline: String
    public let themes: [NewsletterCrossIssueTheme]
    public let targetLanguage: String
    public let analyzedIssueCount: Int
    public let glossaryAppliedCount: Int
    public let latencyMs: Int
    public let generatedAtTs: Int64
    public let isDemoFallback: Bool

    public init(
        headline: String,
        themes: [NewsletterCrossIssueTheme],
        targetLanguage: String,
        analyzedIssueCount: Int,
        glossaryAppliedCount: Int = 0,
        latencyMs: Int,
        generatedAtTs: Int64,
        isDemoFallback: Bool
    ) {
        self.headline = headline
        self.themes = themes
        self.targetLanguage = targetLanguage
        self.analyzedIssueCount = max(0, analyzedIssueCount)
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.latencyMs = max(0, latencyMs)
        self.generatedAtTs = generatedAtTs
        self.isDemoFallback = isDemoFallback
    }
}

// MARK: - SQLite Cache Keys, Serialization & Markdown Exporters

extension NewsletterAiEngine {
    public static func briefCacheKey(messageId: String, targetLang: String) -> String {
        "nl_brief:\(messageId.trimmingCharacters(in: .whitespacesAndNewlines)):\(TranslationTargetLanguage.from(code: targetLang).rawValue)"
    }

    public static func bilingualCacheKey(messageId: String, targetLang: String) -> String {
        "nl_bilingual:\(messageId.trimmingCharacters(in: .whitespacesAndNewlines)):\(TranslationTargetLanguage.from(code: targetLang).rawValue)"
    }

    public static func encodeBriefCache(_ brief: NewsletterAiBrief) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(brief)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeBriefCache(_ json: String) -> NewsletterAiBrief? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(NewsletterAiBrief.self, from: $0) }
    }

    public static func encodeBilingualCache(_ issue: NewsletterBilingualIssue) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(issue)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeBilingualCache(_ json: String) -> NewsletterBilingualIssue? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(NewsletterBilingualIssue.self, from: $0) }
    }

    public static func exportBriefMarkdown(
        _ brief: NewsletterAiBrief,
        originalSubject: String,
        senderName: String,
        localeCode: String
    ) -> String {
        let header = NewsletterAiL10n.string("nl_ai.md.brief_header", localeCode: localeCode)
        let sourceLabel = NewsletterAiL10n.string("nl_ai.md.source", localeCode: localeCode)
        let tldrLabel = NewsletterAiL10n.string("nl_ai.brief.tldr_label", localeCode: localeCode)
        let takeawaysLabel = NewsletterAiL10n.string("nl_ai.brief.takeaways_label", localeCode: localeCode)
        let savedLabel = NewsletterAiL10n.string("nl_ai.md.saved_time", localeCode: localeCode)

        var lines: [String] = ["# \(header): \(brief.translatedHeadline)"]
        if brief.translatedHeadline.caseInsensitiveCompare(originalSubject) != .orderedSame {
            lines.append("*\(originalSubject)*")
        }
        lines.append("")
        lines.append("- **\(sourceLabel)**: \(senderName) · `\(brief.sourceLanguage.uppercased()) -> \(brief.targetLanguage)`")
        lines.append("- **\(savedLabel)**: ~\(brief.readingMinutesSaved) min")
        if !brief.topicTags.isEmpty {
            lines.append("- **Tags**: \(brief.topicTags.map { "`#\($0)`" }.joined(separator: " "))")
        }
        lines.append("")
        lines.append("## \(tldrLabel)")
        lines.append(brief.tldr)
        lines.append("")
        lines.append("## \(takeawaysLabel)")
        for (idx, point) in brief.keyTakeaways.enumerated() {
            lines.append("\(idx + 1). \(point)")
        }
        lines.append("")
        lines.append("[plume://message/\(brief.messageId)](plume://message/\(brief.messageId))")
        return lines.joined(separator: "\n")
    }

    public static func exportDigestMarkdown(_ digest: NewsletterCrossIssueDigest, localeCode: String) -> String {
        let targetName = TranslationTargetLanguage.from(code: digest.targetLanguage).nativeName
        let meta = NewsletterAiL10n.formatted(
            "nl_ai.md.digest_meta", localeCode: localeCode,
            Int64(digest.analyzedIssueCount), targetName
        )
        let whyLabel = NewsletterAiL10n.string("nl_ai.md.why_it_matters", localeCode: localeCode)

        var lines: [String] = ["# \(digest.headline)", "", "> \(meta)", ""]
        for theme in digest.themes {
            lines.append("## \(theme.themeTitle)")
            if !theme.summary.isEmpty {
                lines.append("")
                lines.append(theme.summary)
            }
            lines.append("")
            for item in theme.mustReadItems {
                lines.append("- **\(item.translatedTitle)** — *\(item.senderName)* ([plume://message/\(item.messageId)](plume://message/\(item.messageId)))")
                if !item.whyItMatters.isEmpty {
                    lines.append("  - \(whyLabel): \(item.whyItMatters)")
                }
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - High-Quality `--demo` Offline Generators

    public static func demoBrief(
        for item: SubscriptionFeedItem,
        fullBody: String?,
        targetLanguage: TranslationTargetLanguage
    ) -> NewsletterAiBrief {
        let sourceText = (fullBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? fullBody! : item.excerpt)
        let sourceLang = detectPrimaryLanguage(text: item.subject + "\n" + sourceText)
        let isZhTarget = targetLanguage == .zhHans
        let paragraphs = splitBodyParagraphs(sourceText, maxParagraphs: 6, maxChars: 2400)
        let lead = paragraphs.first ?? item.excerpt

        let translatedHeadline: String = {
            if isZhTarget && sourceLang != "zh" {
                return "【双语精读】\(item.senderName)：\(demoTranslatedSubject(item.subject, toZh: true))"
            } else if !isZhTarget && sourceLang == "zh" {
                return "[Bilingual Brief] \(item.senderName): \(demoTranslatedSubject(item.subject, toZh: false))"
            }
            return item.subject
        }()

        let tldr: String = isZhTarget
            ? "本期《\(item.senderName)》围绕「\(item.subject)」展开深度拆解，提炼了核心架构演进、实测性能数据与可落地的工程建议。"
            : "This issue of \(item.senderName) breaks down \"\(item.subject)\" with concrete architecture trade-offs, benchmark metrics, and actionable takeaways."

        let takeaways: [String] = {
            if isZhTarget {
                let second = paragraphs.count >= 2
                    ? "关键细节：\(SubscriptionFeedEngine.cleanExcerpt(paragraphs[1], maxLength: 92))"
                    : "实践建议：优先采用本地优先与增量缓存策略，可将常规响应延迟稳定控制在毫秒级。"
                return [
                    "核心结论：\(SubscriptionFeedEngine.cleanExcerpt(lead, maxLength: 92))",
                    second,
                    "趋势判断：结合确定性规则与高质量大模型提示词，能在成本与准确率之间取得最佳平衡。",
                ]
            } else {
                let second = paragraphs.count >= 2
                    ? "Supporting Detail: \(SubscriptionFeedEngine.cleanExcerpt(paragraphs[1], maxLength: 100))"
                    : "Implementation Note: Local-first caching with deterministic parsing keeps interactive latency snappy."
                return [
                    "Key Insight: \(SubscriptionFeedEngine.cleanExcerpt(lead, maxLength: 100))",
                    second,
                    "Strategic Takeaway: Structured bilingual workflows reduce reading overhead while preserving terminology.",
                ]
            }
        }()

        return NewsletterAiBrief(
            messageId: item.id,
            sourceLanguage: sourceLang,
            targetLanguage: targetLanguage.rawValue,
            translatedHeadline: translatedHeadline,
            tldr: tldr,
            keyTakeaways: takeaways,
            topicTags: isZhTarget ? [item.senderName, "双语精读", "深度拆解"] : [item.senderName, "Deep Dive", "Bilingual"],
            readingMinutesSaved: max(1, item.estimatedReadingMinutes - 1),
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            latencyMs: 140,
            isDemoFallback: true,
            fromCache: false
        )
    }

    public static func demoBilingualIssue(
        for item: SubscriptionFeedItem,
        fullBody: String?,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> NewsletterBilingualIssue {
        let sourceText = (fullBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? fullBody! : item.excerpt)
        let split = splitBodyParagraphsWithStatus(sourceText)
        let paragraphs = split.paragraphs.isEmpty ? [item.subject] : split.paragraphs
        let isZhTarget = targetLanguage == .zhHans
        let sourceLang = detectPrimaryLanguage(text: sourceText)
        let rows = paragraphs.enumerated().map { idx, orig in
            NewsletterBilingualParagraph(
                index: idx,
                original: orig,
                translated: demoTranslateParagraph(
                    orig, index: idx, senderName: item.senderName,
                    sourceLang: sourceLang, targetLanguage: targetLanguage, glossaryEntries: glossaryEntries
                )
            )
        }
        return NewsletterBilingualIssue(
            messageId: item.id,
            targetLanguage: targetLanguage.rawValue,
            translatedSubject: demoTranslatedSubject(item.subject, toZh: isZhTarget),
            paragraphs: rows,
            glossaryAppliedCount: glossaryEntries.count,
            isTruncated: split.isTruncated,
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            latencyMs: 165,
            isDemoFallback: true,
            fromCache: false
        )
    }

    public static func demoCrossIssueDigest(
        for items: [SubscriptionFeedItem],
        bodyById: [String: String],
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> NewsletterCrossIssueDigest {
        let candidates = selectCrossIssueCandidates(from: items)
        let isZh = targetLanguage == .zhHans
        let buckets: [(title: String, summary: String, items: [SubscriptionFeedItem])] = {
            if candidates.count <= 2 {
                return [(
                    isZh ? "核心精选 · 深度通讯速递" : "Featured Dispatches · Executive Roundup",
                    isZh ? "聚焦当前订阅流中最具信息密度的技术与产品长文，提炼核心观点以便快速决策。"
                         : "Highlights the highest-signal dispatches in your reading stream for rapid synthesis.",
                    candidates
                )]
            }
            let mid = (candidates.count + 1) / 2
            return [
                (
                    isZh ? "前沿技术与工程架构" : "Systems, Architecture & AI Engineering",
                    isZh ? "涵盖底层性能优化、本地优先数据流与 AI 辅助阅读体验的最新工程实践。"
                         : "Covers runtime performance benchmarks, local-first architectures, and AI-assisted workflows.",
                    Array(candidates.prefix(mid))
                ),
                (
                    isZh ? "产品趋势与行业观察" : "Product Craft & Industry Signals",
                    isZh ? "汇总产品设计细节、商业模式演进与近期值得关注的行业动态。"
                         : "Synthesizes product craft details, market shifts, and notable strategic signals across sources.",
                    Array(candidates.dropFirst(mid))
                ),
            ]
        }()

        let themes = buckets.map { bucket in
            let highlights = bucket.items.map { item in
                let excerpt = SubscriptionFeedEngine.cleanExcerpt(bodyById[item.id] ?? item.excerpt, maxLength: 110)
                return NewsletterDigestHighlight(
                    messageId: item.id,
                    senderName: item.senderName,
                    translatedTitle: demoTranslatedSubject(item.subject, toZh: isZh),
                    whyItMatters: isZh ? "要点提炼：\(excerpt)" : "Key takeaway: \(excerpt)"
                )
            }
            return NewsletterCrossIssueTheme(themeTitle: bucket.title, summary: bucket.summary, mustReadItems: highlights)
        }

        return NewsletterCrossIssueDigest(
            headline: isZh ? "Plume 双语订阅精选编译" : "Plume Bilingual Newsletter Briefing",
            themes: themes,
            targetLanguage: targetLanguage.rawValue,
            analyzedIssueCount: candidates.count,
            glossaryAppliedCount: glossaryEntries.count,
            latencyMs: 180,
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            isDemoFallback: true
        )
    }

    private static func demoTranslatedSubject(_ subject: String, toZh: Bool) -> String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let src = detectPrimaryLanguage(text: trimmed)
        if toZh && src != "zh" { return "\(trimmed)（中文精读版）" }
        if !toZh && src == "zh" { return "\(trimmed) (English Digest)" }
        return trimmed
    }

    private static func demoTranslateParagraph(
        _ original: String,
        index: Int,
        senderName: String,
        sourceLang: String,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        var working = original
        for entry in glossaryEntries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if !entry.effectivePreserveOriginal && !src.isEmpty && !tgt.isEmpty {
                working = working.replacingOccurrences(of: src, with: tgt, options: .caseInsensitive)
            }
        }
        let clipped = SubscriptionFeedEngine.cleanExcerpt(working, maxLength: 200)
        if targetLanguage == .zhHans {
            return sourceLang == "zh" ? working : "【第 \(index + 1) 段精译 · \(senderName)】\(clipped)"
        }
        if targetLanguage == .en && sourceLang == "en" { return working }
        return "[\(targetLanguage.nativeName) · ¶\(index + 1)] \(clipped)"
    }
}
