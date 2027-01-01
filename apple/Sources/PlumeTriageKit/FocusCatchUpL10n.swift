import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Focus Catch-Up & Batch Triage (tier filters, row quick actions, batch actions,
/// confirmation pills, and bilingual `--demo` fallback notifications).
public enum FocusCatchUpL10n: Sendable {
    public static let en: [String: String] = [
        "catchup.filter.all": "All",
        "catchup.filter.priority": "Priority",
        "catchup.filter.regular": "Regular",
        "catchup.summary.held_and_priority": "%lld held · %lld priority",
        "catchup.summary.held_only": "%lld held",
        "catchup.tier.priority": "Priority",
        "catchup.tier.regular": "Regular",
        "catchup.badge.vip": "VIP",
        "catchup.badge.needs_reply": "Reply",
        "catchup.badge.starred": "Starred",
        "catchup.action.mark_read": "Mark Read",
        "catchup.action.archive": "Archive",
        "catchup.action.snooze_1h": "Snooze 1h",
        "catchup.action.open": "Open",
        "catchup.batch.mark_all_read": "Mark All Read",
        "catchup.batch.archive_regular": "Archive Regular",
        "catchup.batch.archive_regular_help": "Archive regular held notifications while keeping priority items",
        "catchup.batch.clear": "Clear",
        "catchup.batch.clear_help": "Dismiss held notification list without modifying mailbox state",
        "catchup.empty.title": "No held notifications",
        "catchup.empty.hint": "Non-urgent mail held during Focus appears here.",
        "catchup.filtered_empty.priority": "No priority held notifications",
        "catchup.filtered_empty.regular": "No regular held notifications",
        "catchup.filtered_empty.show_all": "Show All",
        "catchup.feedback.marked_read": "Marked read",
        "catchup.feedback.marked_all_read": "Marked %lld read",
        "catchup.feedback.archived": "Archived",
        "catchup.feedback.archived_regular": "Archived %lld regular",
        "catchup.feedback.snoozed_1h": "Snoozed 1h",
        "catchup.feedback.cleared": "Cleared queue",
        "catchup.feedback.unavailable": "Message unavailable in current mailbox",
        "catchup.demo.vip_sender": "Sarah Lin",
        "catchup.demo.vip_subject": "Q4 Board Deck — Final Sign-off Needed",
        "catchup.demo.reply_sender": "David Kim",
        "catchup.demo.reply_subject": "Can you review the API contract before 4 PM?",
        "catchup.demo.update_sender": "Acme Billing",
        "catchup.demo.update_subject": "Your December invoice receipt is ready",
        "catchup.demo.digest_sender": "Product Weekly",
        "catchup.demo.digest_subject": "Issue #142: Design systems at scale",
    ]

    public static let zhHans: [String: String] = [
        "catchup.filter.all": "全部",
        "catchup.filter.priority": "优先",
        "catchup.filter.regular": "常规",
        "catchup.summary.held_and_priority": "暂存 %lld 条 · %lld 条优先",
        "catchup.summary.held_only": "暂存 %lld 条",
        "catchup.tier.priority": "优先",
        "catchup.tier.regular": "常规",
        "catchup.badge.vip": "VIP",
        "catchup.badge.needs_reply": "待回复",
        "catchup.badge.starred": "星标",
        "catchup.action.mark_read": "标为已读",
        "catchup.action.archive": "归档",
        "catchup.action.snooze_1h": "延后 1 小时",
        "catchup.action.open": "打开",
        "catchup.batch.mark_all_read": "全部已读",
        "catchup.batch.archive_regular": "归档常规",
        "catchup.batch.archive_regular_help": "归档常规暂存通知，并保留优先通知",
        "catchup.batch.clear": "清空",
        "catchup.batch.clear_help": "仅清空暂存列表，不更改邮箱邮件状态",
        "catchup.empty.title": "暂无已暂存通知",
        "catchup.empty.hint": "专注期间静默暂存的非紧急邮件通知会汇总在此。",
        "catchup.filtered_empty.priority": "暂无优先暂存通知",
        "catchup.filtered_empty.regular": "暂无常规暂存通知",
        "catchup.filtered_empty.show_all": "查看全部",
        "catchup.feedback.marked_read": "已标为已读",
        "catchup.feedback.marked_all_read": "已将 %lld 条标为已读",
        "catchup.feedback.archived": "已归档",
        "catchup.feedback.archived_regular": "已归档 %lld 条常规通知",
        "catchup.feedback.snoozed_1h": "已延后 1 小时",
        "catchup.feedback.cleared": "已清空暂存列表",
        "catchup.feedback.unavailable": "当前邮箱中未找到该邮件",
        "catchup.demo.vip_sender": "林莎",
        "catchup.demo.vip_subject": "Q4 董事会汇报材料 — 请最终确认",
        "catchup.demo.reply_sender": "金大卫",
        "catchup.demo.reply_subject": "下午 4 点前方便确认一下 API 契约吗？",
        "catchup.demo.update_sender": "Acme 账单中心",
        "catchup.demo.update_subject": "您的 12 月账单收据已生成",
        "catchup.demo.digest_sender": "产品周刊",
        "catchup.demo.digest_subject": "第 142 期：大规模设计系统演进",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        FocusModeL10n.resolvedLocaleCode(from: localeCode)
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
}
