import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Attachment Version Diff Studio.
public enum AttachmentVersionDiffL10n: Sendable {
    public static let enTable: [String: String] = [
        "diff.hub.open_button": "Compare",
        "diff.hub.open_help": "Compare attachment versions across emails",

        "diff.sheet.title": "Attachment Version Diff Studio",
        "diff.sheet.subtitle": "Auto-pair revised attachments across emails and highlight PDF, text, and CSV differences.",
        "diff.sheet.demo_badge": "Demo Mode",
        "diff.sheet.done": "Done",

        "diff.sidebar.detected_section": "Detected Pairs",
        "diff.sidebar.detected_empty": "No version pairs auto-detected. Use manual selection below.",
        "diff.sidebar.manual_section": "Manual Selection",
        "diff.sidebar.older_label": "Older",
        "diff.sidebar.newer_label": "Newer",
        "diff.sidebar.swap_button": "Swap Older & Newer",
        "diff.sidebar.same_sender": "Same sender",
        "diff.sidebar.confidence_pct": "%lld%% match",
        "diff.sidebar.no_comparable": "No comparable PDF, text, or CSV attachments found.",

        "diff.mode.unified": "Unified",
        "diff.mode.side_by_side": "Side-by-Side",
        "diff.mode.table": "CSV Table",
        "diff.mode.table_unavailable_help": "CSV Table mode is available when both files are CSV or TSV.",

        "diff.kpi.similarity": "%lld%% similar",
        "diff.kpi.added": "+%lld",
        "diff.kpi.removed": "-%lld",
        "diff.kpi.modified": "~%lld",
        "diff.kpi.fallback_badge": "Fast window diff",
        "diff.kpi.truncated_badge": "Truncated",
        "diff.kpi.hunk_counter": "%1$lld / %2$lld",
        "diff.kpi.no_hunks": "0 / 0",

        "diff.toolbar.prev_change": "Previous change",
        "diff.toolbar.next_change": "Next change",
        "diff.toolbar.only_changes": "Changes only",
        "diff.toolbar.copy_markdown": "Copy MD",
        "diff.toolbar.export_markdown": "Export MD…",
        "diff.toolbar.open_older_email": "Older Email",
        "diff.toolbar.open_newer_email": "Newer Email",
        "diff.toolbar.open_email_help": "Open source email in inbox",

        "diff.body.loading": "Extracting attachment text…",
        "diff.body.load_failed": "Could not load text for comparison: %@",
        "diff.body.retry": "Retry",
        "diff.body.no_pair_title": "Select two attachments to compare",
        "diff.body.no_pair_subtitle": "Pick an auto-detected pair on the left or choose any two supported attachments manually.",
        "diff.body.identical_title": "No textual differences found",
        "diff.body.identical_subtitle": "Both versions have identical extracted content.",
        "diff.body.unchanged_collapsed": "⋯ %lld unchanged lines hidden ⋯",

        "diff.csv.col_row": "Row",
        "diff.csv.col_header": "Column",
        "diff.csv.col_status": "Change",
        "diff.csv.col_old": "Older Value",
        "diff.csv.col_new": "Newer Value",
        "diff.csv.status.added": "Added",
        "diff.csv.status.removed": "Removed",
        "diff.csv.status.modified": "Modified",
        "diff.csv.empty_title": "No cell differences found",
        "diff.csv.empty_subtitle": "All rows and cell values match between these two tables.",

        "diff.export.panel_title": "Export Attachment Version Diff Report",
        "diff.export.default_filename": "version-diff-report.md",
        "diff.feedback.copied_markdown": "Copied Markdown diff report to clipboard.",
        "diff.feedback.exported_markdown": "Exported diff report to %@.",
        "diff.feedback.export_failed": "Export failed: %@",

        "diff.markdown.title": "# Attachment Version Diff Report",
        "diff.markdown.pair_line": "- **Comparison:** `%1$@` → `%2$@`",
        "diff.markdown.similarity_line": "- **Similarity:** %lld%%",
        "diff.markdown.stats_line": "- **Line Changes:** +%1$lld added, -%2$lld removed, ~%3$lld modified (%4$lld unchanged)",
        "diff.markdown.older_source": "- **Older Email:** %1$@ (%2$@) — [Open Email](plume://message/%3$@)",
        "diff.markdown.newer_source": "- **Newer Email:** %1$@ (%2$@) — [Open Email](plume://message/%3$@)",
        "diff.markdown.csv_heading": "## CSV / TSV Cell Changes (%lld)",
        "diff.markdown.diff_heading": "## Line Diff Summary",
        "diff.markdown.no_changes": "_No differences detected between the two versions._",
    ]

    public static let zhHansTable: [String: String] = [
        "diff.hub.open_button": "版本对比",
        "diff.hub.open_help": "跨邮件智能配对并对比附件版本差异",

        "diff.sheet.title": "附件版本对比工坊",
        "diff.sheet.subtitle": "跨邮件自动配对修订版附件，支持 PDF、文本与 CSV 单元格语义差异高亮。",
        "diff.sheet.demo_badge": "演示模式",
        "diff.sheet.done": "完成",

        "diff.sidebar.detected_section": "自动配对版本",
        "diff.sidebar.detected_empty": "暂未自动识别出成对版本，可在下方手动选择任意两份附件。",
        "diff.sidebar.manual_section": "手动选择对比",
        "diff.sidebar.older_label": "旧版",
        "diff.sidebar.newer_label": "新版",
        "diff.sidebar.swap_button": "互换旧版与新版",
        "diff.sidebar.same_sender": "同一发件人",
        "diff.sidebar.confidence_pct": "匹配度 %lld%%",
        "diff.sidebar.no_comparable": "暂无可对比的 PDF、文本或 CSV 附件。",

        "diff.mode.unified": "统一视图",
        "diff.mode.side_by_side": "并排双栏",
        "diff.mode.table": "表格语义",
        "diff.mode.table_unavailable_help": "仅当两份文件均为 CSV 或 TSV 时启用单元格级语义对比。",

        "diff.kpi.similarity": "相似度 %lld%%",
        "diff.kpi.added": "+%lld",
        "diff.kpi.removed": "-%lld",
        "diff.kpi.modified": "~%lld",
        "diff.kpi.fallback_badge": "大文件快速匹配",
        "diff.kpi.truncated_badge": "已截断",
        "diff.kpi.hunk_counter": "%1$lld / %2$lld",
        "diff.kpi.no_hunks": "0 / 0",

        "diff.toolbar.prev_change": "上一处差异",
        "diff.toolbar.next_change": "下一处差异",
        "diff.toolbar.only_changes": "仅看变更",
        "diff.toolbar.copy_markdown": "复制 MD",
        "diff.toolbar.export_markdown": "导出 MD…",
        "diff.toolbar.open_older_email": "旧版原邮件",
        "diff.toolbar.open_newer_email": "新版原邮件",
        "diff.toolbar.open_email_help": "在收件箱中打开来源邮件",

        "diff.body.loading": "正在提取附件文本内容…",
        "diff.body.load_failed": "无法加载对比文本：%@",
        "diff.body.retry": "重试",
        "diff.body.no_pair_title": "请选择两份附件进行对比",
        "diff.body.no_pair_subtitle": "在左侧点击自动配对的版本组，或通过下拉菜单手动任选两份受支持附件。",
        "diff.body.identical_title": "两份附件文本内容完全一致",
        "diff.body.identical_subtitle": "未检测到任何增删或修改。",
        "diff.body.unchanged_collapsed": "⋯ 已折叠 %lld 行未变更内容 ⋯",

        "diff.csv.col_row": "行号",
        "diff.csv.col_header": "列名",
        "diff.csv.col_status": "变更类型",
        "diff.csv.col_old": "旧版值",
        "diff.csv.col_new": "新版值",
        "diff.csv.status.added": "新增",
        "diff.csv.status.removed": "删除",
        "diff.csv.status.modified": "修改",
        "diff.csv.empty_title": "两份表格单元格内容完全一致",
        "diff.csv.empty_subtitle": "未发现新增、删除或修改的单元格。",

        "diff.export.panel_title": "导出附件版本对比报告",
        "diff.export.default_filename": "version-diff-report.md",
        "diff.feedback.copied_markdown": "已复制 Markdown 对比报告到剪贴板。",
        "diff.feedback.exported_markdown": "已导出对比报告至 %@。",
        "diff.feedback.export_failed": "导出失败：%@",

        "diff.markdown.title": "# 附件版本差异对比报告",
        "diff.markdown.pair_line": "- **对比文件：** `%1$@` → `%2$@`",
        "diff.markdown.similarity_line": "- **内容相似度：** %lld%%",
        "diff.markdown.stats_line": "- **行级变更统计：** +%1$lld 新增，-%2$lld 删除，~%3$lld 修改（%4$lld 行未变）",
        "diff.markdown.older_source": "- **旧版来源邮件：** %1$@（%2$@）— [打开邮件](plume://message/%3$@)",
        "diff.markdown.newer_source": "- **新版来源邮件：** %1$@（%2$@）— [打开邮件](plume://message/%3$@)",
        "diff.markdown.csv_heading": "## CSV / TSV 单元格级变更（%lld 处）",
        "diff.markdown.diff_heading": "## 差异详情",
        "diff.markdown.no_changes": "_两份附件之间未检测到内容差异。_",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
