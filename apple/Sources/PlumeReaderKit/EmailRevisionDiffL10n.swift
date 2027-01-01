import Foundation
import PlumeModels

/// Self-contained EN / ZH-Hans localization table for Email Revision Diff Studio.
public enum EmailRevisionDiffL10n: Sendable {
    public static let enTable: [String: String] = [
        "email_diff.sheet.title": "Revision Diff Studio",
        "email_diff.sheet.subtitle": "Compare body revisions across replies in this thread",
        "email_diff.sheet.demo_badge": "Demo Sample",
        "email_diff.sheet.close": "Done",
        "email_diff.trigger.title": "Diff",
        "email_diff.trigger.help": "Compare email body revisions in this thread",
        "email_diff.stats.similarity": "%lld%% match",
        "email_diff.stats.added": "+%lld added",
        "email_diff.stats.removed": "−%lld removed",
        "email_diff.stats.modified": "~%lld edited",
        "email_diff.stats.truncated": "Capped at %lld lines",
        "email_diff.source.base_label": "Base",
        "email_diff.source.compare_label": "Compare",
        "email_diff.source.swap_help": "Swap Base and Compare emails",
        "email_diff.source.demo_sample": "Demo Sample",
        "email_diff.source.demo_sample_help": "Load built-in bilingual quote revision sample",
        "email_diff.source.fallback_snippet": "Using snippet preview (full body unavailable)",
        "email_diff.mode.unified": "Unified",
        "email_diff.mode.side_by_side": "Side-by-Side",
        "email_diff.mode.changes_only": "Changes Only",
        "email_diff.toolbar.strip_quotes": "Strip Quotes & Signatures",
        "email_diff.toolbar.strip_quotes_help": "Hide '>' quoted lines, 'On ... wrote:' tails, and '-- ' signatures",
        "email_diff.toolbar.prev_change": "Previous change",
        "email_diff.toolbar.next_change": "Next change",
        "email_diff.toolbar.hunk_counter": "%lld / %lld",
        "email_diff.toolbar.no_changes_badge": "0 changes",
        "email_diff.toolbar.copy_report": "Copy Diff Report",
        "email_diff.toolbar.copied_report": "Copied",
        "email_diff.toolbar.copy_report_help": "Copy Markdown diff report to clipboard",
        "email_diff.body.loading": "Loading message bodies…",
        "email_diff.body.no_pair_title": "Select two messages to compare",
        "email_diff.body.no_pair_subtitle": "Pick a Base and Compare email above, or open a multi-message thread.",
        "email_diff.body.identical_title": "No textual differences found",
        "email_diff.body.identical_subtitle_stripped": "No differences remained after stripping quoted replies and signatures.",
        "email_diff.body.identical_subtitle_raw": "Both selected messages have identical normalized body text.",
        "email_diff.body.collapsed_lines": "⋯ %lld unchanged lines hidden ⋯",
        "email_diff.body.col_base": "Base (Older)",
        "email_diff.body.col_compare": "Compare (Newer)",
        "email_diff.body.untitled": "(No Subject)",
        "email_diff.md.title": "# Email Revision Diff Report",
        "email_diff.md.base": "Base",
        "email_diff.md.compare": "Compare",
        "email_diff.md.summary": "Summary",
        "email_diff.md.similarity": "Similarity",
        "email_diff.md.quotes_stripped": "Quotes & Signatures",
        "email_diff.md.quotes_stripped_yes": "Stripped",
        "email_diff.md.quotes_stripped_no": "Included",
        "email_diff.md.diff_section": "Line Diff",
        "email_diff.md.no_changes": "_No differences detected._",
    ]

    public static let zhHansTable: [String: String] = [
        "email_diff.sheet.title": "正文变更对比工坊",
        "email_diff.sheet.subtitle": "精准比对会话内各封往来邮件的正文修订差异",
        "email_diff.sheet.demo_badge": "演示样例",
        "email_diff.sheet.close": "完成",
        "email_diff.trigger.title": "对比",
        "email_diff.trigger.help": "对比当前会话中邮件的正文变更",
        "email_diff.stats.similarity": "%lld%% 相似",
        "email_diff.stats.added": "+%lld 新增",
        "email_diff.stats.removed": "−%lld 删除",
        "email_diff.stats.modified": "~%lld 修改",
        "email_diff.stats.truncated": "已截取前 %lld 行",
        "email_diff.source.base_label": "基准版本",
        "email_diff.source.compare_label": "对比版本",
        "email_diff.source.swap_help": "互换基准与对比邮件",
        "email_diff.source.demo_sample": "演示样例",
        "email_diff.source.demo_sample_help": "载入内置中英双语报价修订样例",
        "email_diff.source.fallback_snippet": "当前使用摘要预览（未能获取完整正文）",
        "email_diff.mode.unified": "合并视图",
        "email_diff.mode.side_by_side": "双栏对比",
        "email_diff.mode.changes_only": "仅看变更",
        "email_diff.toolbar.strip_quotes": "过滤引用与签名",
        "email_diff.toolbar.strip_quotes_help": "隐藏 '>' 引用行、'在 ... 写道：' 回复尾部及 '-- ' 签名块",
        "email_diff.toolbar.prev_change": "上一处变更",
        "email_diff.toolbar.next_change": "下一处变更",
        "email_diff.toolbar.hunk_counter": "%lld / %lld",
        "email_diff.toolbar.no_changes_badge": "无变更",
        "email_diff.toolbar.copy_report": "复制差异报告",
        "email_diff.toolbar.copied_report": "已复制",
        "email_diff.toolbar.copy_report_help": "复制 Markdown 格式正文差异报告到剪贴板",
        "email_diff.body.loading": "正在加载邮件正文…",
        "email_diff.body.no_pair_title": "请选择两封邮件进行对比",
        "email_diff.body.no_pair_subtitle": "可在上方选择基准与对比邮件，或在多封往来的会话中打开。",
        "email_diff.body.identical_title": "两封邮件正文完全一致",
        "email_diff.body.identical_subtitle_stripped": "过滤引用回复与签名后，两封邮件正文内容一致。",
        "email_diff.body.identical_subtitle_raw": "所选两封邮件的正文文本完全相同。",
        "email_diff.body.collapsed_lines": "⋯ 已折叠 %lld 行未变更内容 ⋯",
        "email_diff.body.col_base": "基准（旧版）",
        "email_diff.body.col_compare": "对比（新版）",
        "email_diff.body.untitled": "(无主题)",
        "email_diff.md.title": "# 邮件正文变更对比报告",
        "email_diff.md.base": "基准邮件",
        "email_diff.md.compare": "对比邮件",
        "email_diff.md.summary": "变更摘要",
        "email_diff.md.similarity": "文本相似度",
        "email_diff.md.quotes_stripped": "引用与签名过滤",
        "email_diff.md.quotes_stripped_yes": "已过滤",
        "email_diff.md.quotes_stripped_no": "保留原文",
        "email_diff.md.diff_section": "逐行差异",
        "email_diff.md.no_changes": "_未检测到正文差异。_",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
