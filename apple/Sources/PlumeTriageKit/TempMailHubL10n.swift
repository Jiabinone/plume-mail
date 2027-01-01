import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// TempMail Hub 2.0 (auto-copy, lifecycle filtering, countdowns, purge, and OTP Hero banner).
public enum TempMailHubL10n: Sendable {
    public static let enTable: [String: String] = [
        "tempmail.hub.auto_copy.toggle": "Auto-copy",
        "tempmail.hub.auto_copy.help": "Automatically copy newly generated alias address to clipboard",
        "tempmail.hub.auto_copy.enabled": "On",
        "tempmail.hub.auto_copy.disabled": "Off",
        "tempmail.hub.auto_copy.copied_pill": "Copied to clipboard",
        "tempmail.hub.search.placeholder": "Search alias or note...",
        "tempmail.hub.search.clear": "Clear search",
        "tempmail.hub.filter.all": "All",
        "tempmail.hub.filter.active": "Active",
        "tempmail.hub.filter.expiring": "Expiring",
        "tempmail.hub.filter.expired": "Expired",
        "tempmail.hub.purge_expired": "Purge Expired (%lld)",
        "tempmail.hub.purge_expired.help": "Delete all expired temporary aliases",
        "tempmail.hub.purge_expired.toast_one": "Purged 1 expired alias",
        "tempmail.hub.purge_expired.toast": "Purged %lld expired aliases",
        "tempmail.hub.empty_addresses.title": "No Temporary Addresses",
        "tempmail.hub.empty_addresses.subtitle": "Generate an address using the button above.",
        "tempmail.hub.detail.inbox": "Temporary Inbox",
        "tempmail.hub.detail.awaiting_mail": "Incoming messages appear here.",
        "tempmail.hub.detail.show_matching": "Messages will appear when you open a matching address.",
        "tempmail.hub.detail.select_alias": "Select an Address",
        "tempmail.hub.detail.with_mail.none": "No mail for these addresses yet.",
        "tempmail.hub.detail.with_mail.one": "1 address has mail.",
        "tempmail.hub.detail.with_mail.other": "%lld addresses have mail.",
        "tempmail.hub.detail.no_messages": "No Messages Yet",
        "tempmail.hub.empty_filtered.title": "No Matching Addresses",
        "tempmail.hub.empty_filtered.subtitle": "Try another search or filter.",
        "tempmail.hub.empty_filtered.reset": "Reset Filters",
        "tempmail.hub.countdown.expired": "Expired",
        "tempmail.hub.countdown.under_minute": "<1m left",
        "tempmail.hub.countdown.minutes_left": "%lldm left",
        "tempmail.hub.countdown.hours_left": "%lldh left",
        "tempmail.hub.countdown.hours_minutes_left": "%lldh %lldm left",
        "tempmail.hub.countdown.days_left": "%lldd left",
        "tempmail.hub.countdown.days_hours_left": "%lldd %lldh left",
        "tempmail.hub.otp_hero.title": "Latest Verification Code",
        "tempmail.hub.otp_hero.from_subject": "%@ · %@",
        "tempmail.hub.otp_hero.copy": "Copy Code",
        "tempmail.hub.otp_hero.copied": "Copied",
    ]

    public static let zhHansTable: [String: String] = [
        "tempmail.hub.auto_copy.toggle": "生成即复制",
        "tempmail.hub.auto_copy.help": "生成新临时邮箱后自动复制地址到剪贴板",
        "tempmail.hub.auto_copy.enabled": "已开启",
        "tempmail.hub.auto_copy.disabled": "已关闭",
        "tempmail.hub.auto_copy.copied_pill": "已复制到剪贴板",
        "tempmail.hub.search.placeholder": "搜索地址或备注...",
        "tempmail.hub.search.clear": "清除搜索",
        "tempmail.hub.filter.all": "全部",
        "tempmail.hub.filter.active": "有效",
        "tempmail.hub.filter.expiring": "即将过期",
        "tempmail.hub.filter.expired": "已过期",
        "tempmail.hub.purge_expired": "清理已过期 (%lld)",
        "tempmail.hub.purge_expired.help": "一键删除所有已过期的临时邮箱",
        "tempmail.hub.purge_expired.toast_one": "已清理 1 个过期临时邮箱",
        "tempmail.hub.purge_expired.toast": "已清理 %lld 个过期临时邮箱",
        "tempmail.hub.empty_addresses.title": "还没有临时邮箱",
        "tempmail.hub.empty_addresses.subtitle": "用上方按钮生成地址。",
        "tempmail.hub.detail.inbox": "临时收件箱",
        "tempmail.hub.detail.awaiting_mail": "收到的邮件会显示在这里。",
        "tempmail.hub.detail.show_matching": "打开匹配地址后可查看邮件。",
        "tempmail.hub.detail.select_alias": "选择一个地址",
        "tempmail.hub.detail.with_mail.none": "暂无来信。",
        "tempmail.hub.detail.with_mail.one": "1 个地址有来信。",
        "tempmail.hub.detail.with_mail.other": "%lld 个地址有来信。",
        "tempmail.hub.detail.no_messages": "还没有邮件",
        "tempmail.hub.empty_filtered.title": "没有匹配的地址",
        "tempmail.hub.empty_filtered.subtitle": "试试其他搜索词或筛选。",
        "tempmail.hub.empty_filtered.reset": "重置筛选",
        "tempmail.hub.countdown.expired": "已过期",
        "tempmail.hub.countdown.under_minute": "不足 1 分钟",
        "tempmail.hub.countdown.minutes_left": "剩 %lld 分钟",
        "tempmail.hub.countdown.hours_left": "剩 %lld 小时",
        "tempmail.hub.countdown.hours_minutes_left": "剩 %lld 小时 %lld 分钟",
        "tempmail.hub.countdown.days_left": "剩 %lld 天",
        "tempmail.hub.countdown.days_hours_left": "剩 %lld 天 %lld 小时",
        "tempmail.hub.otp_hero.title": "最新验证码",
        "tempmail.hub.otp_hero.from_subject": "%@ · %@",
        "tempmail.hub.otp_hero.copy": "复制验证码",
        "tempmail.hub.otp_hero.copied": "已复制",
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
