import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Smart Reader Outline & Reading Time UI.
public enum ReaderOutlineL10n: Sendable {
    public static let enTable: [String: String] = [
        "reader_outline.pill.minutes": "%lld min read",
        "reader_outline.pill.sections_singular": "%lld section",
        "reader_outline.pill.sections_plural": "%lld sections",
        "reader_outline.pill.help": "View reading time and section outline",
        "reader_outline.pill.accessibility": "Reading time and section outline",
        "reader_outline.popover.title": "Reader Outline",
        "reader_outline.popover.stats_words": "%lld min · %lld words",
        "reader_outline.popover.stats_chars": "%lld min · %lld chars",
        "reader_outline.popover.stats_mixed": "%lld min · %lld words · %lld chars",
        "reader_outline.search.placeholder": "Filter sections...",
        "reader_outline.search.clear": "Clear filter",
        "reader_outline.empty.no_headings": "No section headings were detected in this message. Reading time is estimated from the full text.",
        "reader_outline.empty.no_search_matches": "No matching sections",
        "reader_outline.hint.jump_html": "Click a section to scroll smoothly in email",
        "reader_outline.hint.readonly_plaintext": "Plain-text outline preview",
        "reader_outline.truncated_badge": "Showing first %lld sections",
    ]

    public static let zhHansTable: [String: String] = [
        "reader_outline.pill.minutes": "约 %lld 分钟",
        "reader_outline.pill.sections_singular": "%lld 个小节",
        "reader_outline.pill.sections_plural": "%lld 个小节",
        "reader_outline.pill.help": "查看阅读时长与章节大纲",
        "reader_outline.pill.accessibility": "阅读时长与章节大纲",
        "reader_outline.popover.title": "阅读大纲",
        "reader_outline.popover.stats_words": "约 %lld 分钟 · %lld 词",
        "reader_outline.popover.stats_chars": "约 %lld 分钟 · %lld 字",
        "reader_outline.popover.stats_mixed": "约 %lld 分钟 · %lld 词 · %lld 字",
        "reader_outline.search.placeholder": "筛选小节标题…",
        "reader_outline.search.clear": "清空筛选",
        "reader_outline.empty.no_headings": "当前邮件未包含章节标题，已根据正文总字数估算阅读时长。",
        "reader_outline.empty.no_search_matches": "没有匹配的小节标题",
        "reader_outline.hint.jump_html": "点击小节即可平滑定位到正文对应位置",
        "reader_outline.hint.readonly_plaintext": "纯文本大纲预览（只读）",
        "reader_outline.truncated_badge": "仅展示前 %lld 个小节",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }

    public static func pillLabel(for summary: ReaderOutlineSummary, localeCode: String) -> String {
        let minutesText = format("reader_outline.pill.minutes", localeCode: localeCode, Int64(summary.estimatedMinutes))
        guard !summary.headings.isEmpty else {
            return minutesText
        }
        let sectionKey = summary.headings.count == 1
            ? "reader_outline.pill.sections_singular"
            : "reader_outline.pill.sections_plural"
        let sectionText = format(sectionKey, localeCode: localeCode, Int64(summary.headings.count))
        return "\(minutesText) · \(sectionText)"
    }

    public static func statsLabel(for summary: ReaderOutlineSummary, localeCode: String) -> String {
        let mins = Int64(summary.estimatedMinutes)
        if summary.wordCount > 0 && summary.cjkCharCount > 0 {
            return format(
                "reader_outline.popover.stats_mixed",
                localeCode: localeCode,
                mins,
                Int64(summary.wordCount),
                Int64(summary.cjkCharCount)
            )
        } else if summary.cjkCharCount > 0 {
            return format(
                "reader_outline.popover.stats_chars",
                localeCode: localeCode,
                mins,
                Int64(summary.cjkCharCount)
            )
        } else {
            return format(
                "reader_outline.popover.stats_words",
                localeCode: localeCode,
                mins,
                Int64(summary.wordCount)
            )
        }
    }
}
