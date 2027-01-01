import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for Workspace Spaces.
public enum WorkspaceSpaceL10n: Sendable {
    public static let enTable: [String: String] = [
        // Switcher (Sidebar)
        "spaces.switcher.all": "All",
        "spaces.switcher.all_tooltip": "All Spaces · %lld unread across %lld accounts",
        "spaces.switcher.all_tooltip_zero": "All Spaces · %lld accounts",
        "spaces.switcher.space_tooltip": "%@ · %@ · %lld unread",
        "spaces.switcher.space_tooltip_quiet": "%@ · %@ · %lld unread · Focus Quiet Hint",
        "spaces.switcher.space_tooltip_zero": "%@ · %@",
        "spaces.switcher.space_tooltip_quiet_zero": "%@ · %@ · Focus Quiet Hint",
        "spaces.switcher.manage_help": "Manage Spaces…",
        "spaces.switcher.more_label": "Spaces %lld",
        "spaces.switcher.a11y_bar": "Spaces Switcher",
        "spaces.switcher.quiet_badge": "Quiet",

        // Settings Card (Settings -> Accounts)
        "spaces.settings.card_title": "Spaces",
        "spaces.settings.summary_empty": "No spaces",
        "spaces.settings.summary_one": "1 space",
        "spaces.settings.summary_many": "%lld spaces",
        "spaces.settings.subtitle": "Group accounts for quick switching.",
        "spaces.settings.active_prefix": "Active:",
        "spaces.settings.active_all": "All Spaces",
        "spaces.settings.open_button": "Manage Spaces…",
        "spaces.settings.member_count_one": "%lld account",
        "spaces.settings.member_count": "%lld accounts",

        // Presets
        "spaces.preset.work.name": "Work",
        "spaces.preset.work.sig_hint": "Use formal company signature and work reply hours.",
        "spaces.preset.personal.name": "Personal",
        "spaces.preset.personal.sig_hint": "Keep sign-off casual and hide work threads.",
        "spaces.preset.ops_receipts.name": "Ops & Receipts",
        "spaces.preset.ops_receipts.sig_hint": "Billing, alerts, and automated service notifications.",
        "spaces.preset.side_project.name": "Side Project",
        "spaces.preset.side_project.sig_hint": "Indie product support and domain aliases.",

        // Atelier Colors
        "spaces.color.cobalt": "Cobalt",
        "spaces.color.indigo": "Indigo",
        "spaces.color.jade": "Jade Teal",
        "spaces.color.mint": "Forest Mint",
        "spaces.color.amber": "Warm Amber",
        "spaces.color.terracotta": "Terracotta",
        "spaces.color.rose": "Rose Berry",
        "spaces.color.slate": "Slate Steel",

        // Studio Sheet
        "spaces.studio.title": "Manage Spaces",
        "spaces.studio.subtitle": "Choose the accounts in each space.",
        "spaces.studio.demo_badge": "Demo",
        "spaces.studio.done": "Done",
        "spaces.studio.new_space": "New",
        "spaces.studio.presets_label": "Quick Templates",
        "spaces.studio.list_empty": "Create a space or choose a template.",
        "spaces.studio.untitled": "Untitled Space",
        "spaces.studio.pinned_tag": "Pinned",
        "spaces.studio.unread_pill": "%lld unread",
        "spaces.studio.move_up": "Move Up",
        "spaces.studio.move_down": "Move Down",
        "spaces.studio.delete_button": "Delete",
        "spaces.studio.delete_confirm_title": "Delete Space?",
        "spaces.studio.delete_confirm_message": "Remove \"%@\"? Your mail accounts and messages will remain untouched.",
        "spaces.studio.delete_confirm_action": "Delete",
        "spaces.studio.cancel": "Cancel",

        // Studio Form Sections
        "spaces.studio.section_identity": "Identity & Appearance",
        "spaces.studio.field_name": "Space Name",
        "spaces.studio.field_name_placeholder": "e.g., Work, Personal, Client Studio",
        "spaces.studio.field_pinned": "Show in Sidebar Switcher",
        "spaces.studio.field_pinned_hint": "Keep this space handy in the sidebar.",
        "spaces.studio.field_icon": "Symbol Icon",
        "spaces.studio.field_color": "Accent Color",

        "spaces.studio.section_members": "Member Accounts",
        "spaces.studio.members_empty": "Add an account to assign members.",
        "spaces.studio.orphan_warning": "%lld removed account IDs are still referenced by this space.",
        "spaces.studio.orphan_cleanup": "Clean Up",
        "spaces.studio.members_selected_summary": "%lld of %lld accounts selected · %lld unread",

        "spaces.studio.section_hints": "Context & Focus Hints",
        "spaces.studio.field_quiet_hint": "Focus Quiet Hint",
        "spaces.studio.field_quiet_hint_desc": "Label only. Focus settings stay unchanged.",
        "spaces.studio.field_sig_hint": "Default Signature Note",
        "spaces.studio.field_sig_hint_placeholder": "Optional reminder, e.g. Use @acme.io formal footer",
        "spaces.studio.field_sig_hint_desc": "A reminder only. Account signatures stay the same.",

        // Studio Footer & Actions
        "spaces.studio.switch_to_space": "Switch",
        "spaces.studio.active_now": "Currently Active",
        "spaces.studio.switch_to_all": "All Spaces",
        "spaces.studio.reset_demo": "Reset Demo",
        "spaces.studio.export_json": "Export JSON",
        "spaces.studio.import_json": "Import JSON",
        "spaces.studio.export_panel_title": "Export Spaces (JSON)",
        "spaces.studio.export_filename": "plume-workspace-spaces.json",
        "spaces.studio.import_panel_title": "Import Spaces (JSON)",

        // Feedback & Errors
        "spaces.feedback.exported": "Exported %lld spaces to %@",
        "spaces.feedback.export_empty": "Create at least one space before exporting.",
        "spaces.feedback.export_failed": "Export failed: %@",
        "spaces.feedback.imported": "Imported %lld spaces",
        "spaces.feedback.orphans_cleaned": "Removed %lld orphaned account references",
        "spaces.error.invalid_json": "The selected file is not a valid Spaces JSON bundle.",
        "spaces.error.unsupported_version": "Unsupported Spaces bundle version (%lld).",
        "spaces.error.empty_spaces": "The JSON bundle does not contain any spaces.",
        "spaces.error.invalid_space": "Invalid space entry: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Switcher (Sidebar)
        "spaces.switcher.all": "全部",
        "spaces.switcher.all_tooltip": "全部空间 · %lld 封未读 · 共 %lld 个账户",
        "spaces.switcher.all_tooltip_zero": "全部空间 · 共 %lld 个账户",
        "spaces.switcher.space_tooltip": "%@ · %@ · %lld 封未读",
        "spaces.switcher.space_tooltip_quiet": "%@ · %@ · %lld 封未读 · 专注静音提示",
        "spaces.switcher.space_tooltip_zero": "%@ · %@",
        "spaces.switcher.space_tooltip_quiet_zero": "%@ · %@ · 专注静音提示",
        "spaces.switcher.manage_help": "管理空间…",
        "spaces.switcher.more_label": "空间 %lld",
        "spaces.switcher.a11y_bar": "空间切换器",
        "spaces.switcher.quiet_badge": "静音",

        // Settings Card (Settings -> Accounts)
        "spaces.settings.card_title": "空间",
        "spaces.settings.summary_empty": "暂无空间",
        "spaces.settings.summary_one": "1 个空间",
        "spaces.settings.summary_many": "%lld 个空间",
        "spaces.settings.subtitle": "按场景分组账户",
        "spaces.settings.active_prefix": "当前：",
        "spaces.settings.active_all": "全部空间",
        "spaces.settings.open_button": "管理空间…",
        "spaces.settings.member_count_one": "%lld 个账户",
        "spaces.settings.member_count": "%lld 个账户",

        // Presets
        "spaces.preset.work.name": "工作",
        "spaces.preset.work.sig_hint": "推荐使用公司正式签名与工作时段回复语气。",
        "spaces.preset.personal.name": "个人",
        "spaces.preset.personal.sig_hint": "保持轻松个人落款，隔离工作通知打扰。",
        "spaces.preset.ops_receipts.name": "运维与账单",
        "spaces.preset.ops_receipts.sig_hint": "集中查看账单发票、服务告警与自动通知。",
        "spaces.preset.side_project.name": "副业项目",
        "spaces.preset.side_project.sig_hint": "独立产品客服与自定义域名别名收发。",

        // Atelier Colors
        "spaces.color.cobalt": "钴蓝",
        "spaces.color.indigo": "靛青",
        "spaces.color.jade": "玉青",
        "spaces.color.mint": "松绿",
        "spaces.color.amber": "琥珀",
        "spaces.color.terracotta": "陶土橙",
        "spaces.color.rose": "莓红",
        "spaces.color.slate": "岩灰",

        // Studio Sheet
        "spaces.studio.title": "空间管理",
        "spaces.studio.subtitle": "管理空间与成员",
        "spaces.studio.demo_badge": "演示",
        "spaces.studio.done": "完成",
        "spaces.studio.new_space": "新建",
        "spaces.studio.presets_label": "模板",
        "spaces.studio.list_empty": "新建空间或选模板",
        "spaces.studio.untitled": "未命名空间",
        "spaces.studio.pinned_tag": "已固定",
        "spaces.studio.unread_pill": "%lld 未读",
        "spaces.studio.move_up": "上移",
        "spaces.studio.move_down": "下移",
        "spaces.studio.delete_button": "删除",
        "spaces.studio.delete_confirm_title": "删除空间？",
        "spaces.studio.delete_confirm_message": "确定移除“%@”吗？关联的邮箱账户与邮件数据不会被删除。",
        "spaces.studio.delete_confirm_action": "删除",
        "spaces.studio.cancel": "取消",

        // Studio Form Sections
        "spaces.studio.section_identity": "名称与视觉标识",
        "spaces.studio.field_name": "空间名称",
        "spaces.studio.field_name_placeholder": "例如：工作、个人、客户项目",
        "spaces.studio.field_pinned": "固定到侧栏",
        "spaces.studio.field_pinned_hint": "在侧栏快速切换空间",
        "spaces.studio.field_icon": "空间图标",
        "spaces.studio.field_color": "强调色",

        "spaces.studio.section_members": "成员账户",
        "spaces.studio.members_empty": "请先添加邮箱账户",
        "spaces.studio.orphan_warning": "检测到 %lld 个已移除账户的残留引用。",
        "spaces.studio.orphan_cleanup": "一键清理",
        "spaces.studio.members_selected_summary": "已选 %lld / %lld 个账户 · 未读 %lld",

        "spaces.studio.section_hints": "情景与专注提示",
        "spaces.studio.field_quiet_hint": "专注静音提示",
        "spaces.studio.field_quiet_hint_desc": "仅作标记，不更改专注设置",
        "spaces.studio.field_sig_hint": "签名备注",
        "spaces.studio.field_sig_hint_placeholder": "可选备注，例如：优先使用公司英文落款",
        "spaces.studio.field_sig_hint_desc": "仅作备注，不改变账户签名",

        // Studio Footer & Actions
        "spaces.studio.switch_to_space": "切换",
        "spaces.studio.active_now": "使用中",
        "spaces.studio.switch_to_all": "全部空间",
        "spaces.studio.reset_demo": "重置示例",
        "spaces.studio.export_json": "导出",
        "spaces.studio.import_json": "导入",
        "spaces.studio.export_panel_title": "导出空间 (JSON)",
        "spaces.studio.export_filename": "plume-workspace-spaces.json",
        "spaces.studio.import_panel_title": "导入空间配置 (JSON)",

        // Feedback & Errors
        "spaces.feedback.exported": "已导出 %lld 个空间至 %@",
        "spaces.feedback.export_empty": "请先创建空间再导出。",
        "spaces.feedback.export_failed": "导出失败：%@",
        "spaces.feedback.imported": "已导入 %lld 个空间",
        "spaces.feedback.orphans_cleaned": "已清理 %lld 个失效账户引用",
        "spaces.error.invalid_json": "文件不是有效的空间 JSON 配置。",
        "spaces.error.unsupported_version": "不支持的空间配置版本（v%lld）。",
        "spaces.error.empty_spaces": "JSON 文件中没有空间配置。",
        "spaces.error.invalid_space": "空间条目无效：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func spaceCount(_ count: Int, localeCode: String) -> String {
        switch count {
        case 0: return string("spaces.settings.summary_empty", localeCode: localeCode)
        case 1: return string("spaces.settings.summary_one", localeCode: localeCode)
        default: return format("spaces.settings.summary_many", localeCode: localeCode, Int64(count))
        }
    }

    public static func memberCount(_ count: Int, localeCode: String) -> String {
        let key = count == 1
            ? "spaces.settings.member_count_one"
            : "spaces.settings.member_count"
        return format(key, localeCode: localeCode, Int64(count))
    }
}
