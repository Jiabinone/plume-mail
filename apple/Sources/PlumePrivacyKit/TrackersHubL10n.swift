import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Cross-Inbox Packages, Trips & Bills Hub (`TrackersHub`).
public enum TrackersHubL10n: Sendable {
    public static let enTable: [String: String] = [
        "trackers.sidebar.title": "Trackers",
        "trackers.sidebar.help": "Packages, Trips & Bills Hub",

        "trackers.sheet.title": "Trackers Hub",
        "trackers.sheet.subtitle": "Packages · Trips · Bills across every inbox",
        "trackers.sheet.refresh": "Refresh",
        "trackers.sheet.close": "Close",
        "trackers.sheet.demo_badge": "Demo Showcase",

        "trackers.category.all": "All",
        "trackers.category.parcel": "Packages",
        "trackers.category.travel": "Trips",
        "trackers.category.bill": "Bills",

        "trackers.kpi.total": "Active Items",
        "trackers.kpi.total_sub": "%lld hidden",
        "trackers.kpi.parcels": "In Transit",
        "trackers.kpi.parcels_sub": "%lld packages",
        "trackers.kpi.trips": "Upcoming Trips",
        "trackers.kpi.trips_sub": "Flights & Rail",
        "trackers.kpi.bills": "Due Bills",
        "trackers.kpi.bills_sub": "%lld bills",

        "trackers.search.placeholder": "Search carrier, tracking #, flight, route, merchant…",
        "trackers.search.clear": "Clear search",
        "trackers.toggle.show_hidden": "Show Hidden (%lld)",
        "trackers.toggle.show_hidden_none": "Show Hidden",
        "trackers.controls.clear_filters": "Clear Filters",
        "trackers.controls.active_filters": "%lld active",

        "trackers.action.copy": "Copy",
        "trackers.action.copied": "Copied",
        "trackers.action.open_email": "Open Email",
        "trackers.action.hide": "Hide",
        "trackers.action.restore": "Restore",

        "trackers.badge.hidden": "Hidden",
        "trackers.badge.sample": "Sample",

        "trackers.toast.copied": "Copied %@",
        "trackers.toast.hidden": "Hidden from Trackers Hub",
        "trackers.toast.restored": "Restored to Trackers Hub",
        "trackers.toast.sample_unavailable": "Sample showcase item has no local source email",

        "trackers.loading": "Scanning recent messages…",
        "trackers.empty.title": "No Tracked Packages, Trips, or Bills",
        "trackers.empty.subtitle": "Delivery notices, flight or rail tickets, and invoices from your inboxes will appear here automatically.",
        "trackers.empty.filtered.title": "No Matching Trackers",
        "trackers.empty.filtered.subtitle": "Try clearing your search query, switching tabs, or showing hidden items.",
        "trackers.empty.filtered.reset": "Reset Filters",

        "trackers.a11y.category_picker": "Tracker Category Filter",
        "trackers.a11y.close": "Close Trackers Hub",
    ]

    public static let zhHansTable: [String: String] = [
        "trackers.sidebar.title": "追踪中心",
        "trackers.sidebar.help": "跨收件箱物流、行程与账单聚合中心",

        "trackers.sheet.title": "追踪中心",
        "trackers.sheet.subtitle": "跨收件箱物流、行程与账单聚合",
        "trackers.sheet.refresh": "刷新",
        "trackers.sheet.close": "关闭",
        "trackers.sheet.demo_badge": "演示数据",

        "trackers.category.all": "全部",
        "trackers.category.parcel": "物流",
        "trackers.category.travel": "行程",
        "trackers.category.bill": "账单",

        "trackers.kpi.total": "活跃追踪",
        "trackers.kpi.total_sub": "已隐藏 %lld 项",
        "trackers.kpi.parcels": "在途包裹",
        "trackers.kpi.parcels_sub": "共 %lld 件包裹",
        "trackers.kpi.trips": "待出行行程",
        "trackers.kpi.trips_sub": "航班与高铁",
        "trackers.kpi.bills": "待付账单",
        "trackers.kpi.bills_sub": "共 %lld 笔账单",

        "trackers.search.placeholder": "搜索快递、单号、航班/车次、航线或商户…",
        "trackers.search.clear": "清除搜索",
        "trackers.toggle.show_hidden": "显示已隐藏 (%lld)",
        "trackers.toggle.show_hidden_none": "显示已隐藏",
        "trackers.controls.clear_filters": "重置条件",
        "trackers.controls.active_filters": "%lld 项筛选",

        "trackers.action.copy": "复制",
        "trackers.action.copied": "已复制",
        "trackers.action.open_email": "查看原邮件",
        "trackers.action.hide": "隐藏",
        "trackers.action.restore": "恢复",

        "trackers.badge.hidden": "已隐藏",
        "trackers.badge.sample": "示例",

        "trackers.toast.copied": "已复制 %@",
        "trackers.toast.hidden": "已从追踪中心隐藏",
        "trackers.toast.restored": "已恢复显示",
        "trackers.toast.sample_unavailable": "该示例条目暂无对应本地原邮件",

        "trackers.loading": "正在扫描近期邮件…",
        "trackers.empty.title": "暂无物流、行程或账单记录",
        "trackers.empty.subtitle": "来自各邮箱的快递通知、机票车次与账单发票会自动聚合在此处。",
        "trackers.empty.filtered.title": "没有匹配的追踪记录",
        "trackers.empty.filtered.subtitle": "可尝试清空搜索词、切换分类标签，或开启「显示已隐藏」。",
        "trackers.empty.filtered.reset": "重置筛选",

        "trackers.a11y.category_picker": "追踪分类筛选",
        "trackers.a11y.close": "关闭追踪中心",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
