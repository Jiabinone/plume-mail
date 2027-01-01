import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Subscription Hub Newsletter Reading Feed.
public enum SubscriptionFeedL10n: Sendable {
    public static let enTable: [String: String] = [
        "subs_feed.mode.manage": "Manage",
        "subs_feed.mode.feed": "Feed",
        "subs_feed.header.title": "Reading Feed",
        "subs_feed.progress.summary": "%lld of %lld read",
        "subs_feed.filter.unread_only": "Unread Only",
        "subs_feed.filter.all_senders": "All Newsletters",
        "subs_feed.count.unread": "%lld unread",
        "subs_feed.count.total": "%lld total",
        "subs_feed.a11y.source_counts": "%lld unread, %lld total",
        "subs_feed.sort.newest": "Newest",
        "subs_feed.sort.sender": "By Sender",
        "subs_feed.action.refresh": "Refresh",
        "subs_feed.action.mark_all_read": "Mark %lld as Read",
        "subs_feed.action.no_unread": "No Unread Issues",
        "subs_feed.action.issue_target": "%@: %@, %@",
        "subs_feed.action.source_target": "%@: %@",
        "subs_feed.source.identity": "%@ (%@)",
        "subs_feed.action.marking_all_read": "Marking…",
        "subs_feed.reading_time.minutes": "%lld min read",
        "subs_feed.badge.unread": "Unread",
        "subs_feed.badge.starred": "Starred",
        "subs_feed.badge.unsubscribed": "Unsubscribed",
        "subs_feed.card.expand": "Read Full Text",
        "subs_feed.card.collapse": "Collapse",
        "subs_feed.card.loading_body": "Loading full issue…",
        "subs_feed.body_mode.clean": "Clean Text",
        "subs_feed.body_mode.rich_html": "Rich HTML",
        "subs_feed.body_mode.picker_a11y": "Newsletter body display mode",
        "subs_feed.card.mark_read": "Mark Read",
        "subs_feed.card.mark_unread": "Mark Unread",
        "subs_feed.card.star": "Star",
        "subs_feed.card.unstar": "Unstar",
        "subs_feed.card.open_reader": "Open in Reader",
        "subs_feed.card.unsubscribe": "Unsubscribe",
        "subs_feed.card.unsubscribing": "Unsubscribing…",
        "subs_feed.empty.loading": "Loading your reading feed…",
        "subs_feed.empty.all_read.title": "All Newsletters Read",
        "subs_feed.empty.source_all_read.title": "You're caught up on %@",
        "subs_feed.empty.source_no_issues.title": "No Issues from This Source",
        "subs_feed.empty.all_read.subtitle": "Show all issues to revisit earlier editions.",
        "subs_feed.empty.all_read.show_all": "Show All Issues",
        "subs_feed.empty.no_issues.title": "No Newsletter Issues Yet",
        "subs_feed.empty.no_issues.subtitle": "Issues from your active newsletter subscriptions will flow here automatically.",
        "subs_feed.toast.marked_all_read": "Marked %lld newsletter issues as read",
        "subs_feed.toast.marked_read": "Marked as read",
        "subs_feed.toast.marked_unread": "Marked as unread",
        "subs_feed.a11y.mode_picker": "Subscription Hub View Mode",
        "subs_feed.a11y.progress": "%lld of %lld read",
        "subs_feed.sidebar.active_banner": "Reading Feed · %lld active sources",
        "subs_feed.sidebar.clear_sender_filter": "All Sources",
        "subs_feed.sidebar.back_to_manage": "Back to Manage",
    ]

    public static let zhHansTable: [String: String] = [
        "subs_feed.mode.manage": "管理",
        "subs_feed.mode.feed": "阅读流",
        "subs_feed.header.title": "订阅阅读流",
        "subs_feed.progress.summary": "已读 %lld / %lld 篇",
        "subs_feed.filter.unread_only": "仅看未读",
        "subs_feed.filter.all_senders": "全部订阅源",
        "subs_feed.count.unread": "%lld 篇未读",
        "subs_feed.count.total": "共 %lld 篇",
        "subs_feed.a11y.source_counts": "%lld 篇未读，共 %lld 篇",
        "subs_feed.sort.newest": "最新发布",
        "subs_feed.sort.sender": "按订阅源",
        "subs_feed.action.refresh": "刷新",
        "subs_feed.action.mark_all_read": "标为已读 (%lld)",
        "subs_feed.action.no_unread": "暂无未读",
        "subs_feed.action.issue_target": "%@：%@，%@",
        "subs_feed.action.source_target": "%@：%@",
        "subs_feed.source.identity": "%@（%@）",
        "subs_feed.action.marking_all_read": "标记中…",
        "subs_feed.reading_time.minutes": "约 %lld 分钟",
        "subs_feed.badge.unread": "未读",
        "subs_feed.badge.starred": "已星标",
        "subs_feed.badge.unsubscribed": "已退订",
        "subs_feed.card.expand": "展开正文",
        "subs_feed.card.collapse": "收起正文",
        "subs_feed.card.loading_body": "正在加载完整内容…",
        "subs_feed.body_mode.clean": "纯文本",
        "subs_feed.body_mode.rich_html": "原版排版",
        "subs_feed.body_mode.picker_a11y": "订阅正文显示模式",
        "subs_feed.card.mark_read": "标为已读",
        "subs_feed.card.mark_unread": "标为未读",
        "subs_feed.card.star": "星标",
        "subs_feed.card.unstar": "取消星标",
        "subs_feed.card.open_reader": "在阅读器打开",
        "subs_feed.card.unsubscribe": "退订",
        "subs_feed.card.unsubscribing": "退订中…",
        "subs_feed.empty.loading": "正在整理订阅阅读流…",
        "subs_feed.empty.all_read.title": "全部订阅文章已读",
        "subs_feed.empty.source_all_read.title": "已读完 %@ 的文章",
        "subs_feed.empty.source_no_issues.title": "此来源暂无文章",
        "subs_feed.empty.all_read.subtitle": "查看全部文章即可回看往期内容。",
        "subs_feed.empty.all_read.show_all": "查看全部文章",
        "subs_feed.empty.no_issues.title": "暂无订阅文章",
        "subs_feed.empty.no_issues.subtitle": "来自活跃订阅源的新期通讯会自动汇聚于此，方便您集中阅读。",
        "subs_feed.toast.marked_all_read": "已将 %lld 篇订阅文章标为已读",
        "subs_feed.toast.marked_read": "已标为已读",
        "subs_feed.toast.marked_unread": "已标为未读",
        "subs_feed.a11y.mode_picker": "订阅中心视图模式",
        "subs_feed.a11y.progress": "阅读进度：已读 %lld / %lld 篇",
        "subs_feed.sidebar.active_banner": "订阅阅读流 · 共 %lld 个活跃源",
        "subs_feed.sidebar.clear_sender_filter": "查看全部",
        "subs_feed.sidebar.back_to_manage": "返回管理视图",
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
