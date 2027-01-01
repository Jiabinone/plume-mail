import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Thread Timeline 2.0 (collapsed badges, filter bar, participant chips, empty states, and Markdown digest).
public enum ThreadTimelineInsightsL10n: Sendable {
    public static let enTable: [String: String] = [
        "thread.timeline.title": "Thread",
        "thread.timeline.badge.unread": "%lld unread",
        "thread.timeline.badge.unread_help": "%lld unread messages in this conversation",
        "thread.timeline.badge.attachments_help": "%lld messages with attachments",
        "thread.timeline.filter.all": "All",
        "thread.timeline.filter.all_with_count": "All (%lld)",
        "thread.timeline.filter.unread": "Unread",
        "thread.timeline.filter.unread_with_count": "Unread (%lld)",
        "thread.timeline.filter.attachments": "Attachments",
        "thread.timeline.filter.attachments_with_count": "Attachments (%lld)",
        "thread.timeline.filter.reset": "Reset Filters",
        "thread.timeline.filter.bar_a11y": "Thread timeline filters",
        "thread.timeline.search.placeholder": "Filter thread…",
        "thread.timeline.search.clear_help": "Clear thread filter",
        "thread.timeline.search.a11y": "Search within this thread",
        "thread.timeline.participant.chip_help": "Filter messages from %@ (%lld)",
        "thread.timeline.participant.clear_help": "Clear participant filter (%@)",
        "thread.timeline.digest.copy": "Copy Digest",
        "thread.timeline.digest.copied": "Copied",
        "thread.timeline.digest.copy_help": "Copy chronological Markdown digest to clipboard",
        "thread.timeline.empty.title": "No matching messages in this thread",
        "thread.timeline.empty.subtitle": "Try clearing the search query or switching filter pills.",
        "thread.timeline.filtered_count": "Showing %lld of %lld",
        "thread.timeline.digest.header_label": "Thread Digest",
        "thread.timeline.digest.messages_count": "%lld messages",
        "thread.timeline.digest.participants_count": "%lld participants",
        "thread.timeline.digest.attachment_marker": "[Attachment]",
        "thread.timeline.digest.untitled": "(No Subject)",
    ]

    public static let zhHansTable: [String: String] = [
        "thread.timeline.title": "会话",
        "thread.timeline.badge.unread": "%lld 未读",
        "thread.timeline.badge.unread_help": "此会话中有 %lld 封未读邮件",
        "thread.timeline.badge.attachments_help": "%lld 封包含附件的邮件",
        "thread.timeline.filter.all": "全部",
        "thread.timeline.filter.all_with_count": "全部 (%lld)",
        "thread.timeline.filter.unread": "未读",
        "thread.timeline.filter.unread_with_count": "未读 (%lld)",
        "thread.timeline.filter.attachments": "附件",
        "thread.timeline.filter.attachments_with_count": "附件 (%lld)",
        "thread.timeline.filter.reset": "重置筛选",
        "thread.timeline.filter.bar_a11y": "会话时间线筛选栏",
        "thread.timeline.search.placeholder": "检索会话…",
        "thread.timeline.search.clear_help": "清空会话检索",
        "thread.timeline.search.a11y": "在当前会话中搜索",
        "thread.timeline.participant.chip_help": "仅看 %@ 的邮件（%lld 封）",
        "thread.timeline.participant.clear_help": "取消按 %@ 筛选",
        "thread.timeline.digest.copy": "复制纪要",
        "thread.timeline.digest.copied": "已复制",
        "thread.timeline.digest.copy_help": "复制按时间排序的 Markdown 会话纪要",
        "thread.timeline.empty.title": "当前会话中无匹配邮件",
        "thread.timeline.empty.subtitle": "可尝试清空关键词或重置筛选条件。",
        "thread.timeline.filtered_count": "显示 %lld / %lld 封",
        "thread.timeline.digest.header_label": "会话纪要",
        "thread.timeline.digest.messages_count": "%lld 封邮件",
        "thread.timeline.digest.participants_count": "%lld 位参与者",
        "thread.timeline.digest.attachment_marker": "[附件]",
        "thread.timeline.digest.untitled": "(无主题)",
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
