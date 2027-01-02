import Foundation
import PlumeModels

/// Self-contained EN / ZH-Hans localization table for `⌘K` Command Palette Live Jump.
public enum CommandPaletteJumpL10n: Sendable {
    public static let enTable: [String: String] = [
        "palette.section.recent": "Recent",
        "palette.section.labels_views": "Labels & Saved Views",
        "palette.section.messages": "Messages",
        "palette.scope.all": "All",
        "palette.scope.commands": "> Commands",
        "palette.scope.labels": "# Labels & Views",
        "palette.scope.messages": "@ Messages",
        "palette.scope.ai_translate": "tr: AI Translate",
        "palette.live.searching": "Searching mail…",
        "palette.live.hint": "> Commands · # Labels/Views · @ Messages · tr: AI Translate",
        "palette.label.subtitle": "Custom Label",
        "palette.label.subtitle_count": "Custom Label · %lld",
        "palette.empty.commands": "No matching commands",
        "palette.empty.labels_views": "No matching labels or saved views",
        "palette.empty.messages": "No matching messages",
        "palette.empty.messages_short": "Type 2+ characters to search messages",
        "palette.empty.ai_translate": "Type text after tr: to translate instantly",
    ]

    public static let zhHansTable: [String: String] = [
        "palette.section.recent": "最近使用",
        "palette.section.labels_views": "标签与保存视图",
        "palette.section.messages": "匹配邮件",
        "palette.scope.all": "全部",
        "palette.scope.commands": "> 命令",
        "palette.scope.labels": "# 标签与视图",
        "palette.scope.messages": "@ 邮件",
        "palette.scope.ai_translate": "tr: AI 翻译",
        "palette.live.searching": "正在检索邮件…",
        "palette.live.hint": "> 命令 · # 标签/视图 · @ 邮件 · tr: AI 翻译",
        "palette.label.subtitle": "自定义标签",
        "palette.label.subtitle_count": "自定义标签 · %lld 封",
        "palette.empty.commands": "没有匹配的命令",
        "palette.empty.labels_views": "没有匹配的标签或保存视图",
        "palette.empty.messages": "没有匹配的邮件",
        "palette.empty.messages_short": "请输入至少 2 个字符以搜索邮件",
        "palette.empty.ai_translate": "在 tr: 后输入文本即可即时翻译",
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

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en_US")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
