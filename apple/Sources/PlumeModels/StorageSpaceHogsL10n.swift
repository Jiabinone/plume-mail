import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Local Storage Space Hogs Analyzer & Selective Cache Eviction card.
public enum StorageSpaceHogsL10n: Sendable {
    public static let enTable: [String: String] = [
        "storage_hogs.title": "Space Hogs Analyzer",
        "storage_hogs.subtitle": "Find the largest locally cached emails and senders. Evicting cache frees local disk space without deleting messages from your mail server.",
        "storage_hogs.refresh": "Refresh",
        "storage_hogs.reclaim_top": "Reclaim Top Listed",
        "storage_hogs.reclaim_top.confirm_title": "Evict Local Cache for Top Listed Emails?",
        "storage_hogs.reclaim_top.confirm_message": "This clears locally cached bodies and downloaded attachment files for %lld emails (%@). Your emails stay safe on the server and re-download on demand.",
        "storage_hogs.reclaim_top.confirm_action": "Evict Local Cache",
        "storage_hogs.cancel": "Cancel",
        "storage_hogs.tab.largest_emails": "Largest Emails",
        "storage_hogs.tab.heaviest_senders": "Heaviest Senders",
        "storage_hogs.action.evict": "Evict Cache",
        "storage_hogs.action.evicting": "Evicting…",
        "storage_hogs.badge.attachments_one": "%lld attachment",
        "storage_hogs.badge.attachments_other": "%lld attachments",
        "storage_hogs.sender.meta_one": "%lld email",
        "storage_hogs.sender.meta_other": "%lld emails",
        "storage_hogs.loading": "Scanning local storage footprint…",
        "storage_hogs.empty": "No heavy cached emails found.",
        "storage_hogs.error.load_failed": "Could not analyze local space hogs.",
        "storage_hogs.error.retry": "Retry",
        "storage_hogs.feedback.evicted": "Reclaimed %@ from %lld email(s) locally. Server copies untouched.",
        "storage_hogs.feedback.nothing_evicted": "Selected email(s) had no local cache remaining to evict.",
        "storage_hogs.feedback.error": "Cache eviction failed: %@",
        "storage_hogs.no_subject": "(No Subject)",
    ]

    public static let zhHansTable: [String: String] = [
        "storage_hogs.title": "空间大户分析器",
        "storage_hogs.subtitle": "定位占用最多本地磁盘的邮件与发件人。释放本地缓存仅清除本机正文与附件缓存，不会删除服务器邮件。",
        "storage_hogs.refresh": "刷新",
        "storage_hogs.reclaim_top": "一键释放上榜缓存",
        "storage_hogs.reclaim_top.confirm_title": "确认释放上榜邮件的本地缓存？",
        "storage_hogs.reclaim_top.confirm_message": "将清除 %lld 封邮件（共 %@）的本地正文与已下载附件缓存。服务器上的原始邮件不受影响，随时可重新加载。",
        "storage_hogs.reclaim_top.confirm_action": "释放本地缓存",
        "storage_hogs.cancel": "取消",
        "storage_hogs.tab.largest_emails": "最大邮件",
        "storage_hogs.tab.heaviest_senders": "高占用发件人",
        "storage_hogs.action.evict": "释放本地缓存",
        "storage_hogs.action.evicting": "释放中…",
        "storage_hogs.badge.attachments_one": "%lld 个附件",
        "storage_hogs.badge.attachments_other": "%lld 个附件",
        "storage_hogs.sender.meta_one": "%lld 封邮件",
        "storage_hogs.sender.meta_other": "%lld 封邮件",
        "storage_hogs.loading": "正在扫描本地存储占用…",
        "storage_hogs.empty": "暂未发现高占用本地缓存邮件。",
        "storage_hogs.error.load_failed": "无法加载空间大户分析数据。",
        "storage_hogs.error.retry": "重试",
        "storage_hogs.feedback.evicted": "已释放 %2$lld 封邮件的本地缓存（共 %1$@），服务器邮件完好无损。",
        "storage_hogs.feedback.nothing_evicted": "所选邮件已无更多本地缓存可释放。",
        "storage_hogs.feedback.error": "释放本地缓存失败：%@",
        "storage_hogs.no_subject": "（无主题）",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    public static func attachmentBadge(count: UInt64, localeCode: String) -> String {
        let key = count == 1 ? "storage_hogs.badge.attachments_one" : "storage_hogs.badge.attachments_other"
        return format(key, localeCode: localeCode, Int64(min(count, UInt64(Int64.max))))
    }

    public static func senderMeta(messageCount: UInt64, attachmentCount: UInt64, localeCode: String) -> String {
        let msgKey = messageCount == 1 ? "storage_hogs.sender.meta_one" : "storage_hogs.sender.meta_other"
        let msgText = format(msgKey, localeCode: localeCode, Int64(min(messageCount, UInt64(Int64.max))))
        if attachmentCount > 0 {
            return "\(msgText) · \(attachmentBadge(count: attachmentCount, localeCode: localeCode))"
        }
        return msgText
    }
}
