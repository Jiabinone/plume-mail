import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Reader Code, JSON, Diff & Stack-Trace Inspector.
public enum CodeInspectorL10n: Sendable {
    public static let enTable: [String: String] = [
        "code_inspector.pill.singular": "1 code block",
        "code_inspector.pill.plural": "%lld code blocks",
        "code_inspector.pill.lines": "%lld lines",
        "code_inspector.pill.help": "Inspect extracted code, JSON, diffs, and stack traces",
        "code_inspector.pill.accessibility": "Code & log inspector",

        "code_inspector.kind.json": "JSON",
        "code_inspector.kind.diff": "Diff",
        "code_inspector.kind.stack_trace": "Stack Trace",
        "code_inspector.kind.sql": "SQL",
        "code_inspector.kind.yaml": "YAML",
        "code_inspector.kind.shell": "Shell",
        "code_inspector.kind.code": "Code",

        "code_inspector.sheet.title": "Code & Log Inspector",
        "code_inspector.sheet.done": "Done",
        "code_inspector.sheet.meta_lines": "%lld lines",
        "code_inspector.sheet.error_badge": "%lld error lines",
        "code_inspector.sheet.error_badge_singular": "1 error line",
        "code_inspector.sheet.invalid_json_badge": "Invalid JSON (raw)",

        "code_inspector.search.placeholder": "Search or filter lines...",
        "code_inspector.search.clear": "Clear search",
        "code_inspector.search.matches": "%lld matches",
        "code_inspector.search.match_singular": "1 match",
        "code_inspector.search.filter_only": "Matches only",
        "code_inspector.search.filter_only_help": "Show only lines matching the search query",

        "code_inspector.json.pretty": "Pretty-Print",
        "code_inspector.json.minify": "Minify",
        "code_inspector.json.toggle_help": "Toggle between formatted and minified JSON",

        "code_inspector.action.jump_error": "Next Error",
        "code_inspector.action.copy_clean": "Copy Clean",
        "code_inspector.action.save_file": "Save to File",
        "code_inspector.save_panel.title": "Export Code Block",

        "code_inspector.feedback.copied": "Copied %lld lines",
        "code_inspector.feedback.saved": "Saved %@",
        "code_inspector.feedback.save_failed": "Save failed: %@",

        "code_inspector.empty.no_blocks_title": "No Code or Log Blocks Found",
        "code_inspector.empty.no_blocks_subtitle": "This email does not contain fenced code, JSON payloads, unified diffs, or stack traces.",
        "code_inspector.empty.no_matches_title": "No Matching Lines",
        "code_inspector.empty.no_matches_subtitle": "Try clearing your search query or disabling Matches only.",
    ]

    public static let zhHansTable: [String: String] = [
        "code_inspector.pill.singular": "1 个代码块",
        "code_inspector.pill.plural": "%lld 个代码块",
        "code_inspector.pill.lines": "%lld 行",
        "code_inspector.pill.help": "透视并格式化邮件中的代码、JSON、Diff 与报错堆栈",
        "code_inspector.pill.accessibility": "代码与日志透视器",

        "code_inspector.kind.json": "JSON",
        "code_inspector.kind.diff": "Diff",
        "code_inspector.kind.stack_trace": "报错堆栈",
        "code_inspector.kind.sql": "SQL",
        "code_inspector.kind.yaml": "YAML",
        "code_inspector.kind.shell": "Shell",
        "code_inspector.kind.code": "代码",

        "code_inspector.sheet.title": "代码与日志智能透视工坊",
        "code_inspector.sheet.done": "完成",
        "code_inspector.sheet.meta_lines": "%lld 行",
        "code_inspector.sheet.error_badge": "%lld 处错误",
        "code_inspector.sheet.error_badge_singular": "1 处错误",
        "code_inspector.sheet.invalid_json_badge": "JSON 语法无效（原文）",

        "code_inspector.search.placeholder": "搜索或过滤行内容…",
        "code_inspector.search.clear": "清空搜索",
        "code_inspector.search.matches": "%lld 处匹配",
        "code_inspector.search.match_singular": "1 处匹配",
        "code_inspector.search.filter_only": "仅看匹配行",
        "code_inspector.search.filter_only_help": "仅显示包含搜索关键词的代码行",

        "code_inspector.json.pretty": "格式化",
        "code_inspector.json.minify": "压缩",
        "code_inspector.json.toggle_help": "在格式化与单行压缩 JSON 之间切换",

        "code_inspector.action.jump_error": "定位错误",
        "code_inspector.action.copy_clean": "复制净内容",
        "code_inspector.action.save_file": "导出文件",
        "code_inspector.save_panel.title": "导出代码块",

        "code_inspector.feedback.copied": "已复制 %lld 行",
        "code_inspector.feedback.saved": "已保存 %@",
        "code_inspector.feedback.save_failed": "保存失败：%@",

        "code_inspector.empty.no_blocks_title": "未检测到代码或日志块",
        "code_inspector.empty.no_blocks_subtitle": "当前邮件不包含代码块、JSON 载荷、Diff 补丁或报错堆栈。",
        "code_inspector.empty.no_matches_title": "没有匹配的代码行",
        "code_inspector.empty.no_matches_subtitle": "请尝试清空搜索词或关闭「仅看匹配行」。",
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

    public static func kindLabel(_ kind: CodeBlockKind, localeCode: String) -> String {
        string(kind.l10nKey, localeCode: localeCode)
    }

    public static func pillLabel(summary: CodeBlockSummary, localeCode: String) -> String {
        let countText = summary.totalCount == 1
            ? string("code_inspector.pill.singular", localeCode: localeCode)
            : format("code_inspector.pill.plural", localeCode: localeCode, Int64(summary.totalCount))
        let kindParts = summary.kinds.prefix(3).map { kindLabel($0, localeCode: localeCode) }
        if kindParts.isEmpty {
            return countText
        }
        return ([countText] + kindParts).joined(separator: " · ")
    }

    public static func formatByteSize(_ bytes: Int, localeCode: String) -> String {
        let safeBytes = max(0, bytes)
        if safeBytes < 1024 {
            return "\(safeBytes) B"
        }
        let kb = Double(safeBytes) / 1024.0
        if kb < 1024.0 {
            return String(format: "%.1f KB", locale: Locale(identifier: "en_US_POSIX"), kb)
        }
        let mb = kb / 1024.0
        return String(format: "%.2f MB", locale: Locale(identifier: "en_US_POSIX"), mb)
    }
}
