import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Compose `/` slash-command snippet bar, variable fill studio, and unresolved guard pill.
public enum ComposeSnippetL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.slash.header": "Slash Snippets",
        "compose.slash.empty": "No templates match \"/%@\"",
        "compose.slash.dismiss": "Dismiss",
        "compose.slash.dismiss_help": "Dismiss slash suggestions for now",
        "compose.slash.insert_help": "Insert template (auto-fills built-in variables)",
        "compose.slash.vars_badge": "%lld vars",
        "compose.slash.kbd_hint": "↑↓ Navigate · ↵ Insert · Esc Dismiss",

        "compose.vars.title": "Fill Template Variables",
        "compose.vars.subtitle": "Replace {{placeholders}} in your draft",
        "compose.vars.placeholder": "Enter %@...",
        "compose.vars.apply": "Apply",
        "compose.vars.apply_help": "Replace filled variables in the email body",
        "compose.vars.close": "Close",
        "compose.vars.close_help": "Collapse variable fill bar",

        "compose.vars.guard_single": "1 unfilled placeholder: {{%@}}",
        "compose.vars.guard_plural": "%lld unfilled placeholders",
        "compose.vars.fill_now": "Fill Placeholders",
        "compose.vars.fill_now_help": "Open interactive variable fields to fill remaining placeholders",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.slash.header": "斜杠短语模板",
        "compose.slash.empty": "没有匹配「/%@」的模板",
        "compose.slash.dismiss": "关闭",
        "compose.slash.dismiss_help": "暂时收起斜杠短语提示",
        "compose.slash.insert_help": "插入模板（自动填充内置变量）",
        "compose.slash.vars_badge": "%lld 个变量",
        "compose.slash.kbd_hint": "↑↓ 导航 · ↵ 插入 · Esc 收起",

        "compose.vars.title": "填充模板变量",
        "compose.vars.subtitle": "填写变量值以替换正文中的 {{占位符}}",
        "compose.vars.placeholder": "输入 %@...",
        "compose.vars.apply": "应用替换",
        "compose.vars.apply_help": "将已填写的变量替换到邮件正文中",
        "compose.vars.close": "收起",
        "compose.vars.close_help": "收起变量填充栏",

        "compose.vars.guard_single": "仍有 1 个未填充占位符：{{%@}}",
        "compose.vars.guard_plural": "仍有 %lld 个未填充占位符",
        "compose.vars.fill_now": "立即填充",
        "compose.vars.fill_now_help": "展开变量填充栏，一键补全剩余占位符",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
