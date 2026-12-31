import Foundation

public enum DeepLinkL10n: Sendable {
    public static let enTable: [String: String] = [
        "deeplink.menu.help": "Copy Message Link & Reference",
        "deeplink.menu.section_copy": "Copy Reference",
        "deeplink.action.copy_deep_link": "Copy Deep Link (plume://)",
        "deeplink.action.copy_markdown": "Copy Markdown Link",
        "deeplink.action.copy_task_snippet": "Copy Task Snippet",
        "deeplink.menu.copy_deep_link": "Copy Deep Link",
        "deeplink.menu.copy_markdown_link": "Copy Markdown Link",
        "deeplink.toast.copied_deep_link": "Copied deep link",
        "deeplink.toast.copied_markdown": "Copied Markdown link",
        "deeplink.toast.copied_task_snippet": "Copied task snippet",
        "deeplink.error.invalid_url": "Invalid Plume or mailto link: %@",
        "deeplink.error.message_not_found": "Could not open message: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "deeplink.menu.help": "复制邮件链接与引用",
        "deeplink.menu.section_copy": "复制引用格式",
        "deeplink.action.copy_deep_link": "复制深度链接 (plume://)",
        "deeplink.action.copy_markdown": "复制 Markdown 链接",
        "deeplink.action.copy_task_snippet": "复制任务清单条目",
        "deeplink.menu.copy_deep_link": "复制深度链接",
        "deeplink.menu.copy_markdown_link": "复制 Markdown 链接",
        "deeplink.toast.copied_deep_link": "已复制深度链接",
        "deeplink.toast.copied_markdown": "已复制 Markdown 链接",
        "deeplink.toast.copied_task_snippet": "已复制任务清单条目",
        "deeplink.error.invalid_url": "无效的 Plume 或 mailto 链接：%@",
        "deeplink.error.message_not_found": "无法打开邮件：%@",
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
