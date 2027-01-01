import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Needs Reply SLA & Triage Bar, bucket pills, sort controls, and batch actions.
public enum NeedsReplySlaL10n: Sendable {
    public static let enTable: [String: String] = [
        "needs_reply.sla.bucket.all": "All",
        "needs_reply.sla.bucket.overdue_24h": ">24h",
        "needs_reply.sla.bucket.vip": "VIP",
        "needs_reply.sla.bucket.today": "Today",
        "needs_reply.sla.sort.longest_waiting": "Longest Wait",
        "needs_reply.sla.sort.newest_first": "Newest",
        "needs_reply.sla.sort.tooltip": "Switch reply SLA sort order",
        "needs_reply.sla.max_wait": "Max wait %@",
        "needs_reply.sla.action.dismiss": "Dismiss",
        "needs_reply.sla.action.dismiss_help": "Mark selected message as no reply needed",
        "needs_reply.sla.action.no_reply_needed": "Mark No Reply Needed",
        "needs_reply.sla.action.clear_stale": "Clear >7d",
        "needs_reply.sla.action.clear_stale_help": "Dismiss %lld messages waiting more than 7 days",
        "needs_reply.sla.filtered_empty.title": "No %@ replies pending",
        "needs_reply.sla.filtered_empty.subtitle": "Switch back to All to review your remaining pending replies.",
        "needs_reply.sla.filtered_empty.show_all": "Show All",
        "needs_reply.sla.age.days": "%lldd",
        "needs_reply.sla.age.hours": "%lldh",
        "needs_reply.sla.age.minutes": "%lldm",
    ]

    public static let zhHansTable: [String: String] = [
        "needs_reply.sla.bucket.all": "全部",
        "needs_reply.sla.bucket.overdue_24h": "超24h",
        "needs_reply.sla.bucket.vip": "VIP",
        "needs_reply.sla.bucket.today": "今日",
        "needs_reply.sla.sort.longest_waiting": "等待最久",
        "needs_reply.sla.sort.newest_first": "最新",
        "needs_reply.sla.sort.tooltip": "切换待回复排序方式",
        "needs_reply.sla.max_wait": "最长等待 %@",
        "needs_reply.sla.action.dismiss": "无需回复",
        "needs_reply.sla.action.dismiss_help": "将当前所选邮件标记为无需回复",
        "needs_reply.sla.action.no_reply_needed": "无需回复",
        "needs_reply.sla.action.clear_stale": "清理超7天",
        "needs_reply.sla.action.clear_stale_help": "将 %lld 封等待超过 7 天的邮件标记为无需回复",
        "needs_reply.sla.filtered_empty.title": "暂无「%@」待回复邮件",
        "needs_reply.sla.filtered_empty.subtitle": "可切换回「全部」查看其余待回复邮件。",
        "needs_reply.sla.filtered_empty.show_all": "查看全部",
        "needs_reply.sla.age.days": "%lld天",
        "needs_reply.sla.age.hours": "%lld小时",
        "needs_reply.sla.age.minutes": "%lld分钟",
    ]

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
