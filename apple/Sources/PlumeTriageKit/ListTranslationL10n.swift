import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Inbox List Inline Translation UI.
public enum ListTranslationL10n: Sendable {
    public static let enTable: [String: String] = [
        "list_translation.button.title": "Translate",
        "list_translation.button.active_translated": "Translated",
        "list_translation.button.active_bilingual": "Bilingual",
        "list_translation.button.progress": "%lld/%lld",
        "list_translation.button.progress_help": "Translating visible list items (%lld/%lld)",
        "list_translation.button.help_off": "Translate foreign subjects & snippets in the message list",
        "list_translation.button.help_on": "Turn off list translation (Target: %@)",
        "list_translation.button.menu_help": "List translation options",
        "list_translation.menu.toggle_on": "Enable List Translation",
        "list_translation.menu.toggle_off": "Disable List Translation",
        "list_translation.menu.mode_section": "Display Mode",
        "list_translation.mode.translated": "Translated Only",
        "list_translation.mode.translated_desc": "Replace subjects and snippets with translations",
        "list_translation.mode.bilingual": "Bilingual",
        "list_translation.mode.bilingual_desc": "Translated title with compact original below",
        "list_translation.menu.target_section": "Target Language",
        "list_translation.menu.follow_app": "Follow App Language (%@)",
        "list_translation.menu.retranslate": "Retranslate Current List",
        "list_translation.menu.clear_memory": "Clear Session Translations",
        "list_translation.badge.short": "TR",
        "list_translation.badge.help": "Translated from %@",
        "list_translation.badge.help_generic": "Translated in list",
        "list_translation.status.translating": "Translating %lld/%lld…",
        "list_translation.status.done": "Translated %lld foreign emails",
        "list_translation.status.none_needed": "No foreign emails in current list",
        "list_translation.status.demo_mode": "Demo bilingual preview active",
        "list_translation.error.retry": "Retry",
        "list_translation.ai_setup.title": "AI Assistant Not Enabled",
        "list_translation.ai_setup.subtitle": "Enable and configure AI in Settings → AI to batch-translate list subjects and snippets.",
        "list_translation.ai_setup.action": "Open AI Settings",
        "list_translation.row.original_label": "Original: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "list_translation.button.title": "列表翻译",
        "list_translation.button.active_translated": "译文",
        "list_translation.button.active_bilingual": "双语",
        "list_translation.button.progress": "%lld/%lld",
        "list_translation.button.progress_help": "正在翻译可见列表（%lld/%lld）",
        "list_translation.button.help_off": "一键翻译列表中的外文邮件标题与摘要",
        "list_translation.button.help_on": "关闭列表翻译（目标语言：%@）",
        "list_translation.button.menu_help": "列表翻译选项",
        "list_translation.menu.toggle_on": "开启列表翻译",
        "list_translation.menu.toggle_off": "关闭列表翻译",
        "list_translation.menu.mode_section": "显示模式",
        "list_translation.mode.translated": "译文优先",
        "list_translation.mode.translated_desc": "直接显示译文标题与摘要",
        "list_translation.mode.bilingual": "双语对照",
        "list_translation.mode.bilingual_desc": "译文标题为主，下方附单行原文对照",
        "list_translation.menu.target_section": "目标语言",
        "list_translation.menu.follow_app": "跟随应用语言（%@）",
        "list_translation.menu.retranslate": "重新翻译当前列表",
        "list_translation.menu.clear_memory": "清除本次列表译文",
        "list_translation.badge.short": "译",
        "list_translation.badge.help": "已从 %@ 翻译",
        "list_translation.badge.help_generic": "已自动翻译列表",
        "list_translation.status.translating": "翻译中 %lld/%lld…",
        "list_translation.status.done": "已翻译 %lld 封外文邮件",
        "list_translation.status.none_needed": "当前列表无需要翻译的外文邮件",
        "list_translation.status.demo_mode": "演示模式内置双语预览",
        "list_translation.error.retry": "重试",
        "list_translation.ai_setup.title": "尚未启用 AI 助手",
        "list_translation.ai_setup.subtitle": "请先在「设置 → AI 助手」中启用并配置大模型接口，即可一键批量翻译列表标题与摘要。",
        "list_translation.ai_setup.action": "前往 AI 设置",
        "list_translation.row.original_label": "原文：%@",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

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
}
