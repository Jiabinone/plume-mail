import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the First-Time Sender Screener banner and review sheet.
public enum ScreenerL10n: Sendable {
    public static let enTable: [String: String] = [
        "screener.banner.title_one": "1 new sender to screen",
        "screener.banner.title_many": "%lld new senders to screen",
        "screener.banner.review": "Screen",
        "screener.sheet.title": "Sender Screener",
        "screener.sheet.subtitle": "Decide once where first-time senders belong",
        "screener.sheet.close": "Done",
        "screener.tab.pending": "Pending",
        "screener.tab.reviewed": "Reviewed",
        "screener.action.primary": "Primary",
        "screener.action.feed": "Feed",
        "screener.action.screen_out": "Screen Out",
        "screener.action.reset": "Reset",
        "screener.decision.approved_primary": "Primary Inbox",
        "screener.decision.approved_feed": "Feed / Newsletters",
        "screener.decision.screened_out": "Screened Out",
        "screener.candidate.msg_one": "1 email",
        "screener.candidate.msg_many": "%lld emails",
        "screener.candidate.no_subject": "(No Subject)",
        "screener.empty.pending.title": "All caught up",
        "screener.empty.pending.subtitle": "No new first-time senders waiting for your approval.",
        "screener.empty.reviewed.title": "No reviewed senders yet",
        "screener.empty.reviewed.subtitle": "Senders you approve or screen out will appear here so you can change your mind anytime.",
        "screener.shortcuts.hint": "Shortcuts for top sender: Y Primary · F Feed · N Screen Out",
        "screener.feedback.primary": "Approved %@ for Primary Inbox",
        "screener.feedback.feed": "Routed %@ to Feed",
        "screener.feedback.screened_out": "Screened out %@ and archived inbox mail",
        "screener.feedback.reset": "Reset decision for %@",
    ]

    public static let zhHansTable: [String: String] = [
        "screener.banner.title_one": "1 位新发件人待筛选",
        "screener.banner.title_many": "%lld 位新发件人待筛选",
        "screener.banner.review": "去筛选",
        "screener.sheet.title": "新发件人筛选",
        "screener.sheet.subtitle": "一次性决定陌生发件人的去向，保持收件箱清净",
        "screener.sheet.close": "完成",
        "screener.tab.pending": "待筛选",
        "screener.tab.reviewed": "已处理",
        "screener.action.primary": "主要收件箱",
        "screener.action.feed": "订阅动态",
        "screener.action.screen_out": "拦截归档",
        "screener.action.reset": "重置",
        "screener.decision.approved_primary": "已放行 · 主要",
        "screener.decision.approved_feed": "已放行 · 订阅",
        "screener.decision.screened_out": "已拦截归档",
        "screener.candidate.msg_one": "1 封邮件",
        "screener.candidate.msg_many": "%lld 封邮件",
        "screener.candidate.no_subject": "（无主题）",
        "screener.empty.pending.title": "已全部筛选完毕",
        "screener.empty.pending.subtitle": "当前没有等待确认的新发件人。",
        "screener.empty.reviewed.title": "暂无已处理记录",
        "screener.empty.reviewed.subtitle": "你放行或拦截的发件人会显示在这里，随时可以重置更改。",
        "screener.shortcuts.hint": "快捷键（针对首位发件人）：Y 主要 · F 订阅 · N 拦截",
        "screener.feedback.primary": "已允许 %@ 进入主要收件箱",
        "screener.feedback.feed": "已将 %@ 归入订阅动态",
        "screener.feedback.screened_out": "已拦截 %@ 并归档其收件箱邮件",
        "screener.feedback.reset": "已重置 %@ 的筛选决定",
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
