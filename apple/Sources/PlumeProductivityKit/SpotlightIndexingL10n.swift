import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// macOS Spotlight Search integration and privacy settings.
public enum SpotlightIndexingL10n {
    public static let en: [String: String] = [
        "spotlight.settings.section": "Spotlight Search (⌘Space)",
        "spotlight.settings.footer": "Search Plume Mail messages from anywhere on your Mac with ⌘Space. Turning off Spotlight Search removes all Plume Mail items from the system index.",
        "spotlight.status.indexed": "%lld Indexed",
        "spotlight.status.disabled": "Disabled",
        "spotlight.status.indexing": "Indexing…",
        "spotlight.status.demo_badge": "Demo Mode (In-Memory)",
        "spotlight.toggle.enabled": "Enable macOS Spotlight Search",
        "spotlight.toggle.privacy_mode": "Index Subject & Sender Only",
        "spotlight.toggle.privacy_hint": "Keep message body snippets out of system Spotlight results",
        "spotlight.status.last_updated": "Last Indexed",
        "spotlight.status.never_updated": "Not indexed yet",
        "spotlight.status.demo_note": "Demo mode uses an isolated in-memory index and never modifies your Mac's Spotlight index.",
        "spotlight.action.reindex": "Reindex Now",
        "spotlight.action.clear": "Clear Index",
        "spotlight.toast.reindexed": "Rebuilt Spotlight index (%lld messages)",
        "spotlight.toast.cleared": "Spotlight index cleared",
        "spotlight.toast.disabled_cleared": "Spotlight search disabled and index cleared",
        "spotlight.error.open_failed": "Couldn't open message from Spotlight",
        "spotlight.error.remote_connection": "macOS Spotlight rejected the indexing connection (CSIndexError -1003). Re-sign Plume Mail with an Apple Development certificate and restart the app.",
        "spotlight.error.index_unavailable": "macOS Spotlight index is temporarily unavailable (CSIndexError -1000). Check System Settings › Spotlight and try again.",
        "spotlight.error.quota_exceeded": "Spotlight index quota was exceeded (CSIndexError -1004). Clear the index and rebuild.",
        "spotlight.error.indexing_unsupported": "Spotlight indexing is not supported on this volume (CSIndexError -1005).",
    ]

    public static let zhHans: [String: String] = [
        "spotlight.settings.section": "Spotlight 系统搜索 (⌘Space)",
        "spotlight.settings.footer": "无需切换应用，在系统任意位置按 ⌘Space 即可检索 Plume Mail 邮件并直达详情。停用后将自动清空系统 Spotlight 中的 Plume Mail 索引。",
        "spotlight.status.indexed": "已索引 %lld 封",
        "spotlight.status.disabled": "已停用",
        "spotlight.status.indexing": "索引中…",
        "spotlight.status.demo_badge": "演示模式（内存索引）",
        "spotlight.toggle.enabled": "启用 macOS Spotlight 搜索",
        "spotlight.toggle.privacy_mode": "仅索引主题与发件人",
        "spotlight.toggle.privacy_hint": "不向系统 Spotlight 写入邮件正文摘要，仅保留主题与发件人",
        "spotlight.status.last_updated": "最近更新",
        "spotlight.status.never_updated": "尚未建立索引",
        "spotlight.status.demo_note": "演示模式使用隔离的内存索引，绝不会改动您本机的真实 Spotlight 数据。",
        "spotlight.action.reindex": "立即重建",
        "spotlight.action.clear": "清空索引",
        "spotlight.toast.reindexed": "已重建 Spotlight 索引（%lld 封邮件）",
        "spotlight.toast.cleared": "已清空 Spotlight 索引",
        "spotlight.toast.disabled_cleared": "已停用 Spotlight 搜索并清空索引",
        "spotlight.error.open_failed": "无法从 Spotlight 打开该邮件",
        "spotlight.error.remote_connection": "macOS Spotlight 拒绝了索引连接（CSIndexError -1003）。请使用 Apple Development 证书重新签名安装并重启 Plume Mail。",
        "spotlight.error.index_unavailable": "macOS Spotlight 索引服务暂时不可用（CSIndexError -1000），请检查「系统设置 › 聚焦」后重试。",
        "spotlight.error.quota_exceeded": "Spotlight 索引配额已满（CSIndexError -1004），请先清空索引后再重建。",
        "spotlight.error.indexing_unsupported": "当前系统或磁盘不支持 Spotlight 索引（CSIndexError -1005）。",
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
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    public static func userFacingErrorMessage(
        domain: String,
        code: Int,
        fallbackDescription: String,
        localeCode: String
    ) -> String {
        if domain == "CSIndexErrorDomain" {
            switch code {
            case -1003:
                return string("spotlight.error.remote_connection", localeCode: localeCode)
            case -1000:
                return string("spotlight.error.index_unavailable", localeCode: localeCode)
            case -1004:
                return string("spotlight.error.quota_exceeded", localeCode: localeCode)
            case -1005:
                return string("spotlight.error.indexing_unsupported", localeCode: localeCode)
            default:
                break
            }
        }
        return fallbackDescription
    }

    public static func userFacingErrorMessage(for error: Error, localeCode: String) -> String {
        let nsError = error as NSError
        return userFacingErrorMessage(
            domain: nsError.domain,
            code: nsError.code,
            fallbackDescription: error.localizedDescription,
            localeCode: localeCode
        )
    }
}
