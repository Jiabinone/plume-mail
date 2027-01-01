import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Quick Action Macros Studio and Batch Triage Runner.
public enum QuickActionMacroL10n: Sendable {
    public static let enTable: [String: String] = [
        // Step kinds
        "macro.step.mark_read": "Mark Read",
        "macro.step.mark_unread": "Mark Unread",
        "macro.step.archive": "Archive",
        "macro.step.move_to_inbox": "Move to Inbox",
        "macro.step.star": "Star",
        "macro.step.pin": "Pin",
        "macro.step.mute_thread": "Mute Thread",
        "macro.step.snooze_tomorrow_morning": "Snooze Tomorrow 09:00",
        "macro.step.snooze_hours": "Snooze %lldh",
        "macro.step.snooze_hours_base": "Snooze (Hours)",
        "macro.step.follow_up_days": "Follow-up +%lldd",
        "macro.step.follow_up_days_base": "Follow-up (Days)",
        "macro.step.apply_label": "Label \"%@\"",
        "macro.step.apply_label_base": "Apply Label",
        "macro.step.move_to_trash": "Move to Trash",

        // Built-in starter macros
        "macro.builtin.bill_filed": "Bill Filed",
        "macro.builtin.handle_tomorrow": "Handle Tomorrow",
        "macro.builtin.delegate_track": "Delegate & Track",
        "macro.builtin.silence_noise": "Silence Noise",
        "macro.builtin.copy_suffix": "Copy",

        // Accents
        "macro.accent.primary": "Cobalt",
        "macro.accent.success": "Emerald",
        "macro.accent.warning": "Amber",
        "macro.accent.ai": "Violet",
        "macro.accent.star": "Gold",
        "macro.accent.danger": "Crimson",

        // Conflicts & validation
        "macro.conflict.read_unread": "Cannot combine Mark Read and Mark Unread in one macro.",
        "macro.conflict.archive_trash": "Cannot combine Archive and Move to Trash in one macro.",
        "macro.conflict.archive_inbox": "Cannot combine Archive and Move to Inbox in one macro.",
        "macro.conflict.inbox_trash": "Cannot combine Move to Inbox and Move to Trash in one macro.",
        "macro.validation.empty_name": "Macro name cannot be empty.",
        "macro.validation.no_steps": "Add at least 1 step.",
        "macro.validation.too_many_steps": "Maximum %lld steps per macro.",
        "macro.validation.empty_label": "Label name cannot be empty.",
        "macro.validation.limit_reached": "Maximum %lld saved macros reached.",

        // Toolbar & Popover
        "macro.toolbar.help": "Quick Action Macros",
        "macro.popover.title": "Quick Action Macros",
        "macro.popover.target_none": "Select an email",
        "macro.popover.target_one": "1 email",
        "macro.popover.target_many": "%lld selected",
        "macro.popover.steps_count": "%lld steps",
        "macro.popover.destructive_confirm": "Confirm Trash",
        "macro.popover.destructive_cancel": "Cancel",
        "macro.popover.manage": "Manage Macros…",
        "macro.popover.empty": "No quick macros yet. Create one in Studio.",
        "macro.popover.destructive_badge": "Trash",

        // Studio Sheet
        "macro.studio.title": "Quick Action Macros Studio",
        "macro.studio.subtitle": "Chain multi-step triage actions into one-click macros",
        "macro.studio.close": "Close",
        "macro.studio.new": "New Macro",
        "macro.studio.duplicate": "Duplicate",
        "macro.studio.delete": "Delete",
        "macro.studio.reset": "Reset Defaults",
        "macro.studio.name_label": "Macro Name",
        "macro.studio.name_placeholder": "e.g. Receipt Filed",
        "macro.studio.icon_label": "Icon",
        "macro.studio.accent_label": "Accent",
        "macro.studio.steps_header": "Steps (%lld/%lld)",
        "macro.studio.add_step": "Add Step",
        "macro.studio.move_up": "Move up",
        "macro.studio.move_down": "Move down",
        "macro.studio.remove_step": "Remove step",
        "macro.studio.param.hours": "Hours",
        "macro.studio.param.days": "Days",
        "macro.studio.param.label_placeholder": "Label name (e.g. Finance)",
        "macro.studio.order_preview": "Safe Execution Order (Metadata First, Move Last)",
        "macro.studio.dry_run_selected": "Runs %lld steps on %lld selected emails",
        "macro.studio.dry_run_one": "Runs %lld steps on 1 selected email",
        "macro.studio.dry_run_unselected": "Runs %lld steps (select emails in list to run)",
        "macro.studio.save": "Save Macro",
        "macro.studio.save_and_run": "Save & Run",
        "macro.studio.builtin_tag": "Starter",
        "macro.studio.no_selection": "Select or create a macro",

        // Runner & Command Palette
        "macro.toast.no_target": "Select at least one email first.",
        "macro.toast.already_running": "A quick macro is already running.",
        "macro.toast.executed_one": "%@ · %lld steps on 1 email",
        "macro.toast.executed_many": "%@ · %lld steps on %lld emails",
        "macro.toast.skipped_labels": " (skipped missing label: %@)",
        "macro.toast.saved": "Macro \"%@\" saved",
        "macro.toast.reset": "Restored default quick macros",
        "macro.palette.subtitle": "Macro · %lld steps · %@",
        "macro.palette.destructive_hint": "Contains Trash",
    ]

    public static let zhHansTable: [String: String] = [
        // Step kinds
        "macro.step.mark_read": "标为已读",
        "macro.step.mark_unread": "标为未读",
        "macro.step.archive": "归档",
        "macro.step.move_to_inbox": "移回收件箱",
        "macro.step.star": "加星标",
        "macro.step.pin": "置顶",
        "macro.step.mute_thread": "静音会话",
        "macro.step.snooze_tomorrow_morning": "推迟至明早 09:00",
        "macro.step.snooze_hours": "推迟 %lld 小时",
        "macro.step.snooze_hours_base": "推迟（按小时）",
        "macro.step.follow_up_days": "跟进 +%lld 天",
        "macro.step.follow_up_days_base": "跟进提醒（按天）",
        "macro.step.apply_label": "标签“%@”",
        "macro.step.apply_label_base": "添加标签",
        "macro.step.move_to_trash": "移至废纸篓",

        // Built-in starter macros
        "macro.builtin.bill_filed": "账单归档",
        "macro.builtin.handle_tomorrow": "明日处理",
        "macro.builtin.delegate_track": "跟进待办",
        "macro.builtin.silence_noise": "静音清理",
        "macro.builtin.copy_suffix": "副本",

        // Accents
        "macro.accent.primary": "钴蓝",
        "macro.accent.success": "翠绿",
        "macro.accent.warning": "琥珀",
        "macro.accent.ai": "紫罗兰",
        "macro.accent.star": "星金",
        "macro.accent.danger": "绯红",

        // Conflicts & validation
        "macro.conflict.read_unread": "同一快捷宏中不能同时包含「标为已读」与「标为未读」。",
        "macro.conflict.archive_trash": "同一快捷宏中不能同时包含「归档」与「移至废纸篓」。",
        "macro.conflict.archive_inbox": "同一快捷宏中不能同时包含「归档」与「移回收件箱」。",
        "macro.conflict.inbox_trash": "同一快捷宏中不能同时包含「移回收件箱」与「移至废纸篓」。",
        "macro.validation.empty_name": "快捷宏名称不能为空。",
        "macro.validation.no_steps": "请至少添加 1 个动作步骤。",
        "macro.validation.too_many_steps": "每个快捷宏最多包含 %lld 个步骤。",
        "macro.validation.empty_label": "标签名称不能为空。",
        "macro.validation.limit_reached": "已达到最多 %lld 个快捷宏的上限。",

        // Toolbar & Popover
        "macro.toolbar.help": "分拣快捷宏",
        "macro.popover.title": "分拣快捷宏",
        "macro.popover.target_none": "请选择邮件",
        "macro.popover.target_one": "1 封邮件",
        "macro.popover.target_many": "已选 %lld 封",
        "macro.popover.steps_count": "%lld 步",
        "macro.popover.destructive_confirm": "确认移至废纸篓",
        "macro.popover.destructive_cancel": "取消",
        "macro.popover.manage": "管理快捷宏…",
        "macro.popover.empty": "暂无快捷宏，可在工坊中新建。",
        "macro.popover.destructive_badge": "含删除",

        // Studio Sheet
        "macro.studio.title": "分拣快捷宏工坊",
        "macro.studio.subtitle": "将多步邮件分拣动作编排为一键快捷宏",
        "macro.studio.close": "关闭",
        "macro.studio.new": "新建宏",
        "macro.studio.duplicate": "复制",
        "macro.studio.delete": "删除",
        "macro.studio.reset": "恢复默认",
        "macro.studio.name_label": "宏名称",
        "macro.studio.name_placeholder": "例如：发票归档",
        "macro.studio.icon_label": "图标",
        "macro.studio.accent_label": "色调",
        "macro.studio.steps_header": "动作步骤 (%lld/%lld)",
        "macro.studio.add_step": "添加步骤",
        "macro.studio.move_up": "上移",
        "macro.studio.move_down": "下移",
        "macro.studio.remove_step": "移除步骤",
        "macro.studio.param.hours": "小时",
        "macro.studio.param.days": "天数",
        "macro.studio.param.label_placeholder": "标签名称（如 Finance）",
        "macro.studio.order_preview": "安全执行顺序（先标记元数据，后移动/隐藏）",
        "macro.studio.dry_run_selected": "将依次执行 %lld 个步骤（作用于已选 %lld 封邮件）",
        "macro.studio.dry_run_one": "将依次执行 %lld 个步骤（作用于 1 封已选邮件）",
        "macro.studio.dry_run_unselected": "共 %lld 个步骤（在列表中选择邮件后可执行）",
        "macro.studio.save": "保存宏",
        "macro.studio.save_and_run": "保存并执行",
        "macro.studio.builtin_tag": "预设",
        "macro.studio.no_selection": "请选择或新建一个快捷宏",

        // Runner & Command Palette
        "macro.toast.no_target": "请先选择至少一封邮件。",
        "macro.toast.already_running": "快捷宏正在执行中，请稍候。",
        "macro.toast.executed_one": "%@ · 已执行 %lld 步（作用于 1 封邮件）",
        "macro.toast.executed_many": "%@ · 已执行 %lld 步（共 %lld 封邮件）",
        "macro.toast.skipped_labels": "（已跳过不存在的标签：%@）",
        "macro.toast.saved": "已保存快捷宏“%@”",
        "macro.toast.reset": "已恢复默认快捷宏",
        "macro.palette.subtitle": "快捷宏 · %lld 步 · %@",
        "macro.palette.destructive_hint": "含移至废纸篓",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
