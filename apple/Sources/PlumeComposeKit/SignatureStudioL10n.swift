import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Signature Studio and per-account New vs. Reply/Forward defaults.
public enum SignatureStudioL10n: Sendable {
    public static let enTable: [String: String] = [
        "sig.settings.card_title": "Signature Studio",
        "sig.settings.card_subtitle": "Build reusable signatures with dynamic variables and set separate defaults for New Emails vs. Replies & Forwards.",
        "sig.settings.card_summary_one": "1 signature · %lld account configured",
        "sig.settings.card_summary_many": "%1$lld signatures · %2$lld accounts configured",
        "sig.settings.open_button": "Open Studio…",
        "sig.settings.pill.new": "New",
        "sig.settings.pill.reply": "Reply",
        "sig.settings.option.legacy_short": "Account Default",
        "sig.settings.option.none_short": "None",

        "sig.sheet.title": "Signature Studio",
        "sig.sheet.subtitle": "Design multiple signatures and configure New Email vs. Reply & Forward defaults per account.",
        "sig.sheet.done": "Done",

        "sig.sidebar.header": "Signatures",
        "sig.sidebar.new": "New",
        "sig.sidebar.templates": "Templates",
        "sig.sidebar.empty.title": "No signatures yet",
        "sig.sidebar.empty.subtitle": "Create a custom signature or start from a built-in template.",
        "sig.sidebar.untitled": "Untitled Signature",
        "sig.sidebar.compact_badge": "Compact",
        "sig.sidebar.empty_body": "Empty signature",

        "sig.template.minimal.title": "Minimal",
        "sig.template.minimal.body": "Best,\n{{name}}",
        "sig.template.executive.title": "Executive",
        "sig.template.executive.body": "Best regards,\n{{name}}\n{{email}} · Sent {{date}}",
        "sig.template.engineering.title": "Engineering",
        "sig.template.engineering.body": "Cheers,\n{{name}} · {{email}}",
        "sig.template.bilingual.title": "Bilingual EN/ZH",
        "sig.template.bilingual.body": "Best regards / 此致敬礼，\n{{name}}\n{{email}}",

        "sig.demo.executive.title": "Executive Full",
        "sig.demo.executive.body": "Best regards,\n{{name}}\n{{email}} · {{date}}",
        "sig.demo.engineering.title": "Engineering Concise",
        "sig.demo.engineering.body": "Cheers,\n{{name}} · {{email}}",
        "sig.demo.compact.title": "Quick Sign-off",
        "sig.demo.compact.body": "Best,\n{{name}}",
        "sig.demo.bilingual.title": "Bilingual EN/ZH",
        "sig.demo.bilingual.body": "Best regards / 祝好，\n{{name}}\n{{email}}",

        "sig.editor.title_placeholder": "Signature name (e.g. Executive, Quick Reply)",
        "sig.editor.body_placeholder": "Write your plain-text signature… Use {{name}}, {{email}}, or {{date}}.",
        "sig.editor.compact_toggle": "Compact",
        "sig.editor.duplicate": "Duplicate",
        "sig.editor.delete": "Delete signature",
        "sig.editor.variables_label": "Insert variable:",
        "sig.editor.select_prompt": "Select or create a signature on the left to start editing.",

        "sig.preview.title": "Live Preview",
        "sig.preview.account_label": "Preview as",
        "sig.preview.sample_body": "Thanks for the quick turnaround — let's sync tomorrow morning.",
        "sig.preview.empty_notice": "No signature content yet. Type above or insert a variable.",

        "sig.assign.title": "Account Defaults (New vs. Reply & Forward)",
        "sig.assign.subtitle": "Choose which signature is automatically appended when composing new emails versus replying or forwarding.",
        "sig.assign.new_label": "New Email",
        "sig.assign.reply_label": "Reply & Forward",
        "sig.assign.option.legacy": "Account Fallback (Legacy)",
        "sig.assign.option.none": "No Signature",
        "sig.assign.no_accounts": "Add an email account in Settings → Accounts to configure per-account defaults.",
    ]

    public static let zhHansTable: [String: String] = [
        "sig.settings.card_title": "多签名工作室",
        "sig.settings.card_subtitle": "创建带动态变量的多套签名模板，分别为「新邮件」与「回复/转发」设置默认签名。",
        "sig.settings.card_summary_one": "1 套签名 · 已配置 %lld 个账号",
        "sig.settings.card_summary_many": "%1$lld 套签名 · 已配置 %2$lld 个账号",
        "sig.settings.open_button": "打开工作室…",
        "sig.settings.pill.new": "新邮件",
        "sig.settings.pill.reply": "回复/转发",
        "sig.settings.option.legacy_short": "账号默认",
        "sig.settings.option.none_short": "无签名",

        "sig.sheet.title": "多签名工作室",
        "sig.sheet.subtitle": "管理多套签名，并为每个账号分别设置新邮件与回复/转发的默认落款。",
        "sig.sheet.done": "完成",

        "sig.sidebar.header": "签名库",
        "sig.sidebar.new": "新建",
        "sig.sidebar.templates": "模板",
        "sig.sidebar.empty.title": "暂无签名",
        "sig.sidebar.empty.subtitle": "新建空白签名，或一键从预设模板创建。",
        "sig.sidebar.untitled": "未命名签名",
        "sig.sidebar.compact_badge": "精简",
        "sig.sidebar.empty_body": "空白签名",

        "sig.template.minimal.title": "极简落款",
        "sig.template.minimal.body": "祝好，\n{{name}}",
        "sig.template.executive.title": "商务正式",
        "sig.template.executive.body": "此致敬礼，\n{{name}}\n{{email}} · {{date}}",
        "sig.template.engineering.title": "技术研发",
        "sig.template.engineering.body": "Cheers,\n{{name}} · {{email}}",
        "sig.template.bilingual.title": "中英双语",
        "sig.template.bilingual.body": "Best regards / 祝好，\n{{name}}\n{{email}}",

        "sig.demo.executive.title": "商务全称签名",
        "sig.demo.executive.body": "Best regards,\n{{name}}\n{{email}} · {{date}}",
        "sig.demo.engineering.title": "研发简洁签名",
        "sig.demo.engineering.body": "Cheers,\n{{name}} · {{email}}",
        "sig.demo.compact.title": "回复精简落款",
        "sig.demo.compact.body": "祝好，\n{{name}}",
        "sig.demo.bilingual.title": "中英双语签名",
        "sig.demo.bilingual.body": "Best regards / 祝好，\n{{name}}\n{{email}}",

        "sig.editor.title_placeholder": "签名名称（如：商务正式、快速回复）",
        "sig.editor.body_placeholder": "输入纯文本签名… 支持插入 {{name}}、{{email}}、{{date}} 变量。",
        "sig.editor.compact_toggle": "精简版",
        "sig.editor.duplicate": "创建副本",
        "sig.editor.delete": "删除签名",
        "sig.editor.variables_label": "插入变量：",
        "sig.editor.select_prompt": "请在左侧选择或新建一个签名以开始编辑。",

        "sig.preview.title": "实时预览",
        "sig.preview.account_label": "预览账号",
        "sig.preview.sample_body": "收到，感谢快速同步——我们明天上午对齐细节。",
        "sig.preview.empty_notice": "暂无签名内容，请在上方输入或插入变量。",

        "sig.assign.title": "账号默认策略（新邮件 vs 回复/转发）",
        "sig.assign.subtitle": "分别为新建邮件与回复/转发邮件指定自动附带的默认签名。",
        "sig.assign.new_label": "新邮件",
        "sig.assign.reply_label": "回复/转发",
        "sig.assign.option.legacy": "沿用账号旧版签名",
        "sig.assign.option.none": "不附带签名",
        "sig.assign.no_accounts": "请在「设置 → 账号」中添加邮箱账号以配置默认签名策略。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
