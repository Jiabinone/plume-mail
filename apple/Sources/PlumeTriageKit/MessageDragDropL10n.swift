import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// native drag-and-drop message triage and sidebar drop targets.
public enum MessageDragDropL10n: Sendable {
    public static let en: [String: String] = [
        "drag.preview.no_subject": "(No Subject)",
        "drag.preview.single_format": "%@ · %@",
        "drag.preview.multi_count": "%lld messages",
        "drag.preview.empty": "No messages",
        "drag.toast.moved_single": "Moved to %@",
        "drag.toast.moved_multi": "Moved %lld messages to %@",
        "drag.toast.moved_partial": "Moved %lld messages to %@ (%lld skipped)",
        "drag.toast.archived_single": "Archived 1 message",
        "drag.toast.archived_multi": "Archived %lld messages",
        "drag.toast.archived_partial": "Archived %lld messages (%lld skipped)",
        "drag.toast.trashed_single": "Moved to Trash",
        "drag.toast.trashed_multi": "Moved %lld messages to Trash",
        "drag.toast.trashed_partial": "Moved %lld messages to Trash (%lld skipped)",
        "drag.toast.starred_single": "Starred 1 message",
        "drag.toast.starred_multi": "Starred %lld messages",
        "drag.toast.starred_partial": "Starred %lld messages (%lld skipped)",
        "drag.toast.needs_reply_single": "Marked 1 message as Needs Reply",
        "drag.toast.needs_reply_multi": "Marked %lld messages as Needs Reply",
        "drag.toast.needs_reply_partial": "Marked %lld messages as Needs Reply (%lld skipped)",
        "drag.toast.follow_up_single": "Set 2-day follow-up reminder",
        "drag.toast.follow_up_multi": "Set 2-day follow-up for %lld messages",
        "drag.toast.follow_up_partial": "Set 2-day follow-up for %lld messages (%lld skipped)",
        "drag.toast.labeled_single": "Added label “%@”",
        "drag.toast.labeled_multi": "Added label “%@” to %lld messages",
        "drag.toast.labeled_partial": "Added label “%@” to %lld messages (%lld skipped)",
        "drag.toast.rejected_unsupported": "Cannot drop messages onto “%@”",
        "drag.toast.rejected_cross_account": "Cannot move messages from another account into “%@”",
        "drag.toast.rejected_already_in_folder": "Selected messages are already in “%@”",
        "drag.toast.rejected_already_starred": "Selected messages are already starred",
        "drag.toast.rejected_already_needs_reply": "Selected messages are already marked Needs Reply",
        "drag.toast.rejected_already_labeled": "Selected messages already have label “%@”",
        "drag.toast.rejected_already_applied": "Action already applied to selected messages",
        "drag.toast.rejected_empty": "No messages available to move",
        "drag.toast.no_matching_messages": "Dragged messages are no longer in the current list",
        "drag.a11y.drop_target": "Drop messages here for %@",
    ]

    public static let zhHans: [String: String] = [
        "drag.preview.no_subject": "（无主题）",
        "drag.preview.single_format": "%@ · %@",
        "drag.preview.multi_count": "%lld 封邮件",
        "drag.preview.empty": "无邮件",
        "drag.toast.moved_single": "已移动至 %@",
        "drag.toast.moved_multi": "已将 %lld 封邮件移至 %@",
        "drag.toast.moved_partial": "已将 %lld 封邮件移至 %@（跳过 %lld 封）",
        "drag.toast.archived_single": "已归档 1 封邮件",
        "drag.toast.archived_multi": "已归档 %lld 封邮件",
        "drag.toast.archived_partial": "已归档 %lld 封邮件（跳过 %lld 封）",
        "drag.toast.trashed_single": "已移至废纸篓",
        "drag.toast.trashed_multi": "已将 %lld 封邮件移至废纸篓",
        "drag.toast.trashed_partial": "已将 %lld 封邮件移至废纸篓（跳过 %lld 封）",
        "drag.toast.starred_single": "已为 1 封邮件加星",
        "drag.toast.starred_multi": "已为 %lld 封邮件加星",
        "drag.toast.starred_partial": "已为 %lld 封邮件加星（跳过 %lld 封）",
        "drag.toast.needs_reply_single": "已将 1 封邮件标为待回复",
        "drag.toast.needs_reply_multi": "已将 %lld 封邮件标为待回复",
        "drag.toast.needs_reply_partial": "已将 %lld 封邮件标为待回复（跳过 %lld 封）",
        "drag.toast.follow_up_single": "已设置 2 天后跟进提醒",
        "drag.toast.follow_up_multi": "已为 %lld 封邮件设置 2 天后跟进",
        "drag.toast.follow_up_partial": "已为 %lld 封邮件设置 2 天后跟进（跳过 %lld 封）",
        "drag.toast.labeled_single": "已添加标签“%@”",
        "drag.toast.labeled_multi": "已将标签“%@”添加至 %lld 封邮件",
        "drag.toast.labeled_partial": "已将标签“%@”添加至 %lld 封邮件（跳过 %lld 封）",
        "drag.toast.rejected_unsupported": "无法将邮件拖放至“%@”",
        "drag.toast.rejected_cross_account": "无法将其他账户的邮件移入“%@”",
        "drag.toast.rejected_already_in_folder": "所选邮件已在“%@”中",
        "drag.toast.rejected_already_starred": "所选邮件已全部加星",
        "drag.toast.rejected_already_needs_reply": "所选邮件已全部标记为待回复",
        "drag.toast.rejected_already_labeled": "所选邮件已全部包含标签“%@”",
        "drag.toast.rejected_already_applied": "所选邮件已应用过该操作",
        "drag.toast.rejected_empty": "没有可移动的邮件",
        "drag.toast.no_matching_messages": "被拖动的邮件已不在当前列表中",
        "drag.a11y.drop_target": "将邮件拖放至此以应用“%@”",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: arguments)
    }
}
