import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Sender Screener 2.0 (domain-grouped batch screening, intent pills, filters, and search).
public enum ScreenerBatchL10n: Sendable {
    public static let enTable: [String: String] = [
        "screener2.view_mode.grouped": "By Domain",
        "screener2.view_mode.flat": "Flat List",
        "screener2.search.placeholder": "Search sender, domain, or subject…",
        "screener2.search.clear": "Clear search",
        "screener2.filter.all": "All",
        "screener2.filter.multi_sender": "Multi-sender Domains",
        "screener2.filter.bulk_automated": "Bulk / Automated",
        "screener2.filter.personal": "Personal",
        "screener2.intent.personal": "Personal",
        "screener2.intent.newsletter_bulk": "Newsletter / Bulk",
        "screener2.intent.automated_no_reply": "Automated",
        "screener2.intent.receipt_billing": "Receipt / Billing",
        "screener2.group.sender_one": "1 sender",
        "screener2.group.sender_many": "%lld senders",
        "screener2.group.consumer_badge": "Personal Domain",
        "screener2.group.batch.primary": "Allow Domain",
        "screener2.group.batch.feed": "Feed Domain",
        "screener2.group.batch.screen_out": "Block Domain",
        "screener2.bulk_feed.button": "Feed All Bulk (%lld)",
        "screener2.bulk_feed.scope": "Bulk & Automated",
        "screener2.empty_filter.title": "No matching senders",
        "screener2.empty_filter.subtitle": "Try another keyword or switch filter chips.",
        "screener2.empty_filter.reset": "Clear Filters",
        "screener2.batch.feedback.primary": "Approved %lld sender(s) in %@ for Primary Inbox",
        "screener2.batch.feedback.feed": "Routed %lld sender(s) in %@ to Feed",
        "screener2.batch.feedback.screened_out": "Screened out %lld sender(s) in %@ and archived inbox mail",
        "screener2.batch.feedback.partial": "Updated %lld sender(s), %lld failed in %@",
    ]

    public static let zhHansTable: [String: String] = [
        "screener2.view_mode.grouped": "按域名分组",
        "screener2.view_mode.flat": "平铺列表",
        "screener2.search.placeholder": "搜索发件人、域名或主题…",
        "screener2.search.clear": "清空搜索",
        "screener2.filter.all": "全部",
        "screener2.filter.multi_sender": "多发件人域名",
        "screener2.filter.bulk_automated": "批量 / 自动",
        "screener2.filter.personal": "个人联系",
        "screener2.intent.personal": "个人",
        "screener2.intent.newsletter_bulk": "订阅 / 批量",
        "screener2.intent.automated_no_reply": "自动通知",
        "screener2.intent.receipt_billing": "账单 / 回执",
        "screener2.group.sender_one": "1 位发件人",
        "screener2.group.sender_many": "%lld 位发件人",
        "screener2.group.consumer_badge": "个人邮箱域名",
        "screener2.group.batch.primary": "放行整域",
        "screener2.group.batch.feed": "归流整域",
        "screener2.group.batch.screen_out": "拦截整域",
        "screener2.bulk_feed.button": "批量归流订阅 (%lld)",
        "screener2.bulk_feed.scope": "批量与自动邮件",
        "screener2.empty_filter.title": "没有匹配的发件人",
        "screener2.empty_filter.subtitle": "尝试更换搜索关键词或切换筛选标签。",
        "screener2.empty_filter.reset": "清除筛选",
        "screener2.batch.feedback.primary": "已放行 %lld 位发件人（%@）进入主要收件箱",
        "screener2.batch.feedback.feed": "已将 %lld 位发件人（%@）归入订阅动态",
        "screener2.batch.feedback.screened_out": "已拦截 %lld 位发件人（%@）并归档收件箱邮件",
        "screener2.batch.feedback.partial": "已处理 %lld 位发件人，%lld 位失败（%@）",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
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
