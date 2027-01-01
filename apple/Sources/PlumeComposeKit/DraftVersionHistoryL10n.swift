import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Compose Draft Version History & Word-Level Diff Studio.
public enum DraftVersionHistoryL10n: Sendable {
    public static let enTable: [String: String] = [
        "history.toolbar.help": "Draft version history & word-level diff",
        "history.toolbar.accessibility": "Draft Version History",

        "history.popover.title": "Draft History",
        "history.popover.count_fmt": "%lld saved",
        "history.popover.label_placeholder": "Optional checkpoint note…",
        "history.popover.save_checkpoint": "Save Checkpoint",
        "history.popover.saved_feedback": "Saved",

        "history.source.manual": "Manual",
        "history.source.auto": "Auto",
        "history.source.before_restore": "Pre-restore",

        "history.mode.diff": "Inline Diff",
        "history.mode.snapshot": "Snapshot",

        "history.diff.vs_current": "Comparing snapshot → current draft",
        "history.diff.no_changes": "Matches current draft",
        "history.diff.fallback_note": "Long draft: showing prefix/suffix diff",
        "history.diff.subject_changed": "Subject changed",
        "history.diff.empty_body": "(Empty body)",
        "history.diff.empty_subject": "(No subject)",

        "history.stats.added_fmt": "+%lld",
        "history.stats.removed_fmt": "-%lld",
        "history.stats.words_fmt": "%lld words",

        "history.empty.title": "No checkpoints yet",
        "history.empty.hint": "Save a manual checkpoint anytime, or keep editing to record automatic snapshots.",
        "history.empty.load_demo": "Load Demo Revisions",

        "history.action.restore": "Restore This Version",
        "history.action.restored_feedback": "Restored (backup saved)",
        "history.action.delete_help": "Delete this snapshot",
        "history.action.clear_all": "Clear",
    ]

    public static let zhHansTable: [String: String] = [
        "history.toolbar.help": "草稿版本快照与词级 Diff 对比",
        "history.toolbar.accessibility": "草稿版本历史",

        "history.popover.title": "草稿版本历史",
        "history.popover.count_fmt": "%lld 个快照",
        "history.popover.label_placeholder": "可选检查点备注…",
        "history.popover.save_checkpoint": "保存快照",
        "history.popover.saved_feedback": "已保存",

        "history.source.manual": "手动",
        "history.source.auto": "自动",
        "history.source.before_restore": "恢复前备份",

        "history.mode.diff": "行内对比",
        "history.mode.snapshot": "快照原文",

        "history.diff.vs_current": "对比：所选快照 → 当前草稿",
        "history.diff.no_changes": "与当前草稿一致",
        "history.diff.fallback_note": "长草稿已启用前后缀简化对比",
        "history.diff.subject_changed": "主题变更",
        "history.diff.empty_body": "（正文为空）",
        "history.diff.empty_subject": "（无主题）",

        "history.stats.added_fmt": "+%lld",
        "history.stats.removed_fmt": "-%lld",
        "history.stats.words_fmt": "%lld 词",

        "history.empty.title": "暂无草稿快照",
        "history.empty.hint": "可随时点击上方保存手动检查点，持续编辑也会自动记录快照。",
        "history.empty.load_demo": "载入演示修订",

        "history.action.restore": "恢复此版本",
        "history.action.restored_feedback": "已恢复（已备份当前版本）",
        "history.action.delete_help": "删除此快照",
        "history.action.clear_all": "清空",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
