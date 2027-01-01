import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Subscription Hub Search, Noise Sort & Bulk Cleanup.
public enum SubscriptionBulkCleanupL10n: Sendable {
    public static let enTable: [String: String] = [
        "subs_bulk.sort.recent": "Recent",
        "subs_bulk.sort.volume_desc": "Most Frequent (30d)",
        "subs_bulk.sort.lowest_read_rate": "Lowest Read Rate",
        "subs_bulk.sort.unread_desc": "Most Unread",
        "subs_bulk.sort.name_asc": "Name A–Z",
        "subs_bulk.tier.unsubscribed": "Unsubscribed",
        "subs_bulk.tier.noisy": "High Noise",
        "subs_bulk.tier.moderate": "Moderate",
        "subs_bulk.tier.engaged": "Engaged",
        "subs_bulk.search.placeholder": "Search senders, domains, or subjects…",
        "subs_bulk.search.clear": "Clear search",
        "subs_bulk.sort.label": "Sort",
        "subs_bulk.select.enter": "Select",
        "subs_bulk.select.done": "Done",
        "subs_bulk.select.all_inactive": "Select Inactive",
        "subs_bulk.select.all_visible": "Select All",
        "subs_bulk.select.clear": "Clear",
        "subs_bulk.bulk.selected_summary": "%lld selected · %lld msgs",
        "subs_bulk.bulk.selected_none": "Select senders to clean up",
        "subs_bulk.bulk.archive": "Archive",
        "subs_bulk.bulk.unsubscribe_archive": "Unsubscribe & Archive",
        "subs_bulk.bulk.working": "Processing…",
        "subs_bulk.review.title": "Selected Senders",
        "subs_bulk.review.empty": "No senders selected",
        "subs_bulk.review.visible": "Visible in the list",
        "subs_bulk.review.hidden": "Hidden by search or filters",
        "subs_bulk.review.message_count.one": "%llu message",
        "subs_bulk.review.message_count": "%llu messages",
        "subs_bulk.confirm.title": "Unsubscribe & archive %lld senders?",
        "subs_bulk.confirm.message": "Silent one-click or local unsubscribe will run for %lld senders and archive %lld messages without opening external browser tabs.",
        "subs_bulk.confirm.confirm_btn": "Unsubscribe & Archive",
        "subs_bulk.confirm.cancel_btn": "Cancel",
        "subs_bulk.empty_search.title": "No matching subscriptions",
        "subs_bulk.filter.show_all": "Show all",
        "subs_bulk.row.unread_count": "%lld unread",
        "subs_bulk.row.select_toggle": "Toggle selection for %@",
        "subs_bulk.toast.batch_archived": "Archived %lld messages across %lld senders",
        "subs_bulk.toast.batch_archived_none": "Processed %lld senders · Inbox already clean",
        "subs_bulk.toast.batch_unsubscribed": "Unsubscribed %lld senders · Archived %lld messages",
        "subs_bulk.toast.batch_unsubscribed_with_manual": "Processed %lld senders (%lld need manual web opt-out) · Archived %lld messages",
        "subs_bulk.toast.batch_partial_failed": "Completed %lld senders (%lld failed)",
        "subs_bulk.detail.manage": "Manage Sender",
        "subs_bulk.detail.no_latest": "No recent email available",
        "subs_bulk.rule.button": "Create Auto-Archive Rule",
        "subs_bulk.rule.creating": "Creating Rule…",
        "subs_bulk.rule.exists_badge": "Auto-Archive Rule Active",
        "subs_bulk.rule.name_format": "Auto-archive: %@",
        "subs_bulk.toast.rule_created": "Created auto-archive rule for %@",
        "subs_bulk.toast.rule_already_exists": "Auto-archive rule already exists for %@",
    ]

    public static let zhHansTable: [String: String] = [
        "subs_bulk.sort.recent": "最近收到",
        "subs_bulk.sort.volume_desc": "近 30 天频次最高",
        "subs_bulk.sort.lowest_read_rate": "阅读率最低",
        "subs_bulk.sort.unread_desc": "未读最多",
        "subs_bulk.sort.name_asc": "名称 A–Z",
        "subs_bulk.tier.unsubscribed": "已退订",
        "subs_bulk.tier.noisy": "高噪音",
        "subs_bulk.tier.moderate": "一般活跃",
        "subs_bulk.tier.engaged": "高频阅读",
        "subs_bulk.search.placeholder": "搜索发件人、域名或主题…",
        "subs_bulk.search.clear": "清除搜索",
        "subs_bulk.sort.label": "排序",
        "subs_bulk.select.enter": "多选",
        "subs_bulk.select.done": "完成",
        "subs_bulk.select.all_inactive": "全选不活跃",
        "subs_bulk.select.all_visible": "全选当前",
        "subs_bulk.select.clear": "清空",
        "subs_bulk.bulk.selected_summary": "已选 %lld 项 · %lld 封",
        "subs_bulk.bulk.selected_none": "勾选发件人以批量清理",
        "subs_bulk.bulk.archive": "批量归档",
        "subs_bulk.bulk.unsubscribe_archive": "批量退订并归档",
        "subs_bulk.bulk.working": "处理中…",
        "subs_bulk.review.title": "已选发件人",
        "subs_bulk.review.empty": "尚未选择发件人",
        "subs_bulk.review.visible": "列表中可见",
        "subs_bulk.review.hidden": "因搜索或筛选而隐藏",
        "subs_bulk.review.message_count.one": "%llu 封邮件",
        "subs_bulk.review.message_count": "%llu 封邮件",
        "subs_bulk.confirm.title": "确认退订并归档 %lld 个发件人？",
        "subs_bulk.confirm.message": "将对 %lld 个发件人执行静默退订或本地退订，并归档 %lld 封邮件（不会批量弹出外部浏览器窗口）。",
        "subs_bulk.confirm.confirm_btn": "确认退订并归档",
        "subs_bulk.confirm.cancel_btn": "取消",
        "subs_bulk.empty_search.title": "未找到匹配的订阅",
        "subs_bulk.filter.show_all": "查看全部",
        "subs_bulk.row.unread_count": "%lld 未读",
        "subs_bulk.row.select_toggle": "切换选中 %@",
        "subs_bulk.toast.batch_archived": "已归档 %lld 封邮件（共 %lld 个发件人）",
        "subs_bulk.toast.batch_archived_none": "已处理 %lld 个发件人 · 收件箱暂无可归档邮件",
        "subs_bulk.toast.batch_unsubscribed": "已退订 %lld 个发件人 · 归档 %lld 封邮件",
        "subs_bulk.toast.batch_unsubscribed_with_manual": "已处理 %lld 个发件人（%lld 个需在浏览器手动确认）· 归档 %lld 封",
        "subs_bulk.toast.batch_partial_failed": "已处理 %lld 个发件人（%lld 个失败）",
        "subs_bulk.detail.manage": "管理发件人",
        "subs_bulk.detail.no_latest": "暂无近期邮件",
        "subs_bulk.rule.button": "创建自动归档规则",
        "subs_bulk.rule.creating": "创建规则中…",
        "subs_bulk.rule.exists_badge": "已设自动归档规则",
        "subs_bulk.rule.name_format": "自动归档：%@",
        "subs_bulk.toast.rule_created": "已为 %@ 创建自动归档规则",
        "subs_bulk.toast.rule_already_exists": "%@ 已存在自动归档规则",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
