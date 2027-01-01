import Foundation
import PlumeModels

public enum ComposeMarkdownL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.markdown.mode.plain": "Plain",
        "compose.markdown.mode.markdown": "Markdown",
        "compose.markdown.mode.help": "Switch between Plain Text and Markdown formatting mode",

        "compose.markdown.layout.edit": "Edit",
        "compose.markdown.layout.split": "Split",
        "compose.markdown.layout.preview": "Preview",
        "compose.markdown.layout.help": "Choose Edit, Split, or Preview layout",

        "compose.markdown.action.bold": "Bold",
        "compose.markdown.action.bold_help": "Bold (**text**)",
        "compose.markdown.action.italic": "Italic",
        "compose.markdown.action.italic_help": "Italic (*text*)",
        "compose.markdown.action.code": "Code",
        "compose.markdown.action.code_help": "Inline Code (`code`)",
        "compose.markdown.action.link": "Link",
        "compose.markdown.action.link_help": "Insert Link ([text](url))",
        "compose.markdown.action.bullet_list": "List",
        "compose.markdown.action.bullet_list_help": "Bullet List (- item)",
        "compose.markdown.action.quote": "Quote",
        "compose.markdown.action.quote_help": "Blockquote (> quote)",
        "compose.markdown.action.heading": "Heading",
        "compose.markdown.action.heading_help": "Heading (## Heading)",

        "compose.markdown.preview.title": "Live Email Preview",
        "compose.markdown.preview.sandbox_badge": "Sandboxed",
        "compose.markdown.preview.empty": "Start writing Markdown to preview your formatted email.",
        "compose.markdown.demo_sample.button": "Sample",
        "compose.markdown.demo_sample.help": "Insert a Markdown demo email sample",
        "compose.markdown.multipart_hint": "Multipart text + HTML",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.markdown.mode.plain": "纯文本",
        "compose.markdown.mode.markdown": "Markdown",
        "compose.markdown.mode.help": "在纯文本与 Markdown 富文本格式间切换",

        "compose.markdown.layout.edit": "编辑",
        "compose.markdown.layout.split": "分栏",
        "compose.markdown.layout.preview": "预览",
        "compose.markdown.layout.help": "选择编辑、分栏或纯预览视图",

        "compose.markdown.action.bold": "粗体",
        "compose.markdown.action.bold_help": "粗体 (**文本**)",
        "compose.markdown.action.italic": "斜体",
        "compose.markdown.action.italic_help": "斜体 (*文本*)",
        "compose.markdown.action.code": "代码",
        "compose.markdown.action.code_help": "行内代码 (`代码`)",
        "compose.markdown.action.link": "链接",
        "compose.markdown.action.link_help": "插入链接 ([文本](url))",
        "compose.markdown.action.bullet_list": "列表",
        "compose.markdown.action.bullet_list_help": "无序列表 (- 项目)",
        "compose.markdown.action.quote": "引用",
        "compose.markdown.action.quote_help": "引用块 (> 引用)",
        "compose.markdown.action.heading": "标题",
        "compose.markdown.action.heading_help": "标题 (## 标题)",

        "compose.markdown.preview.title": "实时邮件预览",
        "compose.markdown.preview.sandbox_badge": "沙盒隔离",
        "compose.markdown.preview.empty": "开始输入 Markdown 即可查看实时邮件排版效果。",
        "compose.markdown.demo_sample.button": "示例",
        "compose.markdown.demo_sample.help": "填入 Markdown 排版演示内容",
        "compose.markdown.multipart_hint": "纯文本 + HTML 双格式发送",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
