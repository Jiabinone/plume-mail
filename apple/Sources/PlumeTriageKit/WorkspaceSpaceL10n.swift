import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for Workspace Spaces.
public enum WorkspaceSpaceL10n: Sendable {
    public static let enTable: [String: String] = [
        // Switcher (Sidebar)
        "spaces.switcher.all": "All",
        "spaces.switcher.all_tooltip": "All Spaces · %lld unread across %lld accounts",
        "spaces.switcher.all_tooltip_zero": "All Spaces · %lld accounts",
        "spaces.switcher.space_tooltip": "%@ · %lld accounts · %lld unread",
        "spaces.switcher.space_tooltip_quiet": "%@ · %lld accounts · %lld unread · Focus Quiet Hint",
        "spaces.switcher.space_tooltip_zero": "%@ · %lld accounts",
        "spaces.switcher.space_tooltip_quiet_zero": "%@ · %lld accounts · Focus Quiet Hint",
        "spaces.switcher.manage_help": "Manage Workspace Spaces…",
        "spaces.switcher.more_help": "More Workspace Spaces",
        "spaces.switcher.more_label": "Spaces %lld",
        "spaces.switcher.a11y_bar": "Workspace Spaces Switcher",
        "spaces.switcher.quiet_badge": "Quiet",

        // Settings Card (Settings -> Accounts)
        "spaces.settings.card_title": "Workspace Spaces",
        "spaces.settings.summary_empty": "No Workspace Spaces configured yet",
        "spaces.settings.summary_one": "1 Workspace Space configured",
        "spaces.settings.summary_many": "%lld Workspace Spaces configured",
        "spaces.settings.subtitle": "Group mail accounts into focused contexts like Work, Personal, or Ops & Receipts, and switch the sidebar view in one click.",
        "spaces.settings.active_prefix": "Active:",
        "spaces.settings.active_all": "All Spaces",
        "spaces.settings.open_button": "Manage Spaces…",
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
        "spaces.studio.title": "Workspace Spaces Studio",
        "spaces.studio.subtitle": "Organize accounts into isolated contexts with color tags, focus hints, and JSON portability",
        "spaces.studio.demo_badge": "Demo",
        "spaces.studio.done": "Done",
        "spaces.studio.new_space": "New Space",
        "spaces.studio.presets_label": "Quick Templates",
        "spaces.studio.list_empty": "Create a Space or pick a template below to isolate your accounts by context.",
        "spaces.studio.untitled": "Untitled Space",
        "spaces.studio.pinned_tag": "Pinned",
        "spaces.studio.unread_pill": "%lld unread",
        "spaces.studio.move_up": "Move Up",
        "spaces.studio.move_down": "Move Down",
        "spaces.studio.delete_button": "Delete Space",
        "spaces.studio.delete_confirm_title": "Delete Workspace Space?",
        "spaces.studio.delete_confirm_message": "Remove \"%@\"? Your mail accounts and messages will remain untouched.",
        "spaces.studio.delete_confirm_action": "Delete",
        "spaces.studio.cancel": "Cancel",

        // Studio Form Sections
        "spaces.studio.section_identity": "Identity & Appearance",
        "spaces.studio.field_name": "Space Name",
        "spaces.studio.field_name_placeholder": "e.g., Work, Personal, Client Studio",
        "spaces.studio.field_pinned": "Show in Sidebar Switcher",
        "spaces.studio.field_pinned_hint": "Keep this space pinned as a quick pill in the sidebar strip.",
        "spaces.studio.field_icon": "Symbol Icon",
        "spaces.studio.field_color": "Atelier Accent Color",

        "spaces.studio.section_members": "Member Accounts",
        "spaces.studio.members_empty": "Add at least one mail account in Settings to assign space members.",
        "spaces.studio.orphan_warning": "%lld removed account IDs are still referenced by this space.",
        "spaces.studio.orphan_cleanup": "Clean Up",
        "spaces.studio.members_selected_summary": "%lld of %lld accounts selected · %lld unread",

        "spaces.studio.section_hints": "Context & Focus Hints",
        "spaces.studio.field_quiet_hint": "Focus Quiet Hint",
        "spaces.studio.field_quiet_hint_desc": "Marks this space as low-interruption in the switcher and settings summary without overriding global Focus Mode.",
        "spaces.studio.field_sig_hint": "Default Signature Note",
        "spaces.studio.field_sig_hint_placeholder": "Optional reminder, e.g. Use @acme.io formal footer",
        "spaces.studio.field_sig_hint_desc": "Stored as context metadata for this workspace; existing per-account compose signatures stay unchanged.",

        // Studio Footer & Actions
        "spaces.studio.switch_to_space": "Switch to This Space",
        "spaces.studio.active_now": "Currently Active",
        "spaces.studio.switch_to_all": "Show All Accounts",
        "spaces.studio.reset_demo": "Reset Demo Spaces",
        "spaces.studio.export_json": "Export JSON",
        "spaces.studio.import_json": "Import JSON",
        "spaces.studio.export_panel_title": "Export Workspace Spaces (JSON)",
        "spaces.studio.export_filename": "plume-workspace-spaces.json",
        "spaces.studio.import_panel_title": "Import Workspace Spaces (JSON)",

        // Feedback & Errors
        "spaces.feedback.exported": "Exported %lld spaces to %@",
        "spaces.feedback.export_empty": "Create at least one space before exporting.",
        "spaces.feedback.export_failed": "Export failed: %@",
        "spaces.feedback.imported": "Imported %lld Workspace Spaces",
        "spaces.feedback.orphans_cleaned": "Removed %lld orphaned account references",
        "spaces.error.invalid_json": "The selected file is not a valid Workspace Spaces JSON bundle.",
        "spaces.error.unsupported_version": "Unsupported Workspace Spaces bundle version (%lld).",
        "spaces.error.empty_spaces": "The JSON bundle does not contain any Workspace Spaces.",
        "spaces.error.invalid_space": "Invalid Workspace Space entry: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Switcher (Sidebar)
        "spaces.switcher.all": "全部",
        "spaces.switcher.all_tooltip": "全部空间 · %lld 封未读 · 共 %lld 个账户",
        "spaces.switcher.all_tooltip_zero": "全部空间 · 共 %lld 个账户",
        "spaces.switcher.space_tooltip": "%@ · %lld 个账户 · %lld 封未读",
        "spaces.switcher.space_tooltip_quiet": "%@ · %lld 个账户 · %lld 封未读 · 专注静音提示",
        "spaces.switcher.space_tooltip_zero": "%@ · %lld 个账户",
        "spaces.switcher.space_tooltip_quiet_zero": "%@ · %lld 个账户 · 专注静音提示",
        "spaces.switcher.manage_help": "管理工作空间…",
        "spaces.switcher.more_help": "更多工作空间",
        "spaces.switcher.more_label": "空间 %lld",
        "spaces.switcher.a11y_bar": "工作空间切换器",
        "spaces.switcher.quiet_badge": "静音",

        // Settings Card (Settings -> Accounts)
        "spaces.settings.card_title": "工作空间情景隔离",
        "spaces.settings.summary_empty": "尚未配置工作空间",
        "spaces.settings.summary_one": "已配置 1 个工作空间",
        "spaces.settings.summary_many": "已配置 %lld 个工作空间",
        "spaces.settings.subtitle": "将不同用途的邮箱账户分组为工作、个人或账单运维等情景空间，在侧栏一键切换聚焦视图。",
        "spaces.settings.active_prefix": "当前：",
        "spaces.settings.active_all": "全部空间",
        "spaces.settings.open_button": "管理工作空间…",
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
        "spaces.studio.title": "工作空间情景工坊",
        "spaces.studio.subtitle": "按场景编组多邮箱账户，配置专属色标、专注静音提示与 JSON 导出导入",
        "spaces.studio.demo_badge": "演示",
        "spaces.studio.done": "完成",
        "spaces.studio.new_space": "新建空间",
        "spaces.studio.presets_label": "快速模板",
        "spaces.studio.list_empty": "新建一个工作空间或选择下方模板，按使用情景隔离账户视图。",
        "spaces.studio.untitled": "未命名空间",
        "spaces.studio.pinned_tag": "已固定",
        "spaces.studio.unread_pill": "%lld 未读",
        "spaces.studio.move_up": "上移",
        "spaces.studio.move_down": "下移",
        "spaces.studio.delete_button": "删除空间",
        "spaces.studio.delete_confirm_title": "删除工作空间？",
        "spaces.studio.delete_confirm_message": "确定移除“%@”吗？关联的邮箱账户与邮件数据不会被删除。",
        "spaces.studio.delete_confirm_action": "删除",
        "spaces.studio.cancel": "取消",

        // Studio Form Sections
        "spaces.studio.section_identity": "名称与视觉标识",
        "spaces.studio.field_name": "空间名称",
        "spaces.studio.field_name_placeholder": "例如：工作、个人、客户项目",
        "spaces.studio.field_pinned": "固定到侧栏切换器",
        "spaces.studio.field_pinned_hint": "在侧栏顶部的快速胶囊条中常驻显示此工作空间。",
        "spaces.studio.field_icon": "空间图标",
        "spaces.studio.field_color": "Atelier 主题色标",

        "spaces.studio.section_members": "成员账户",
        "spaces.studio.members_empty": "请先在账户设置中添加至少一个邮箱账户，再分配到工作空间。",
        "spaces.studio.orphan_warning": "检测到 %lld 个已移除账户的残留引用。",
        "spaces.studio.orphan_cleanup": "一键清理",
        "spaces.studio.members_selected_summary": "已选 %lld / %lld 个账户 · 未读 %lld",

        "spaces.studio.section_hints": "情景与专注提示",
        "spaces.studio.field_quiet_hint": "专注静音提示",
        "spaces.studio.field_quiet_hint_desc": "在切换器与设置卡片中标记为低打扰情景，不强行覆写系统全局专注模式。",
        "spaces.studio.field_sig_hint": "默认签名备注提示",
        "spaces.studio.field_sig_hint_placeholder": "可选备注，例如：优先使用公司英文落款",
        "spaces.studio.field_sig_hint_desc": "仅作为当前情景的元信息备注保存，不会强制修改账户既有发信签名。",

        // Studio Footer & Actions
        "spaces.studio.switch_to_space": "切换到此空间",
        "spaces.studio.active_now": "当前已激活",
        "spaces.studio.switch_to_all": "切回全部账户",
        "spaces.studio.reset_demo": "重置演示空间",
        "spaces.studio.export_json": "导出 JSON",
        "spaces.studio.import_json": "导入 JSON",
        "spaces.studio.export_panel_title": "导出工作空间配置 (JSON)",
        "spaces.studio.export_filename": "plume-workspace-spaces.json",
        "spaces.studio.import_panel_title": "导入工作空间配置 (JSON)",

        // Feedback & Errors
        "spaces.feedback.exported": "已导出 %lld 个工作空间至 %@",
        "spaces.feedback.export_empty": "请至少创建一个工作空间后再导出。",
        "spaces.feedback.export_failed": "导出失败：%@",
        "spaces.feedback.imported": "已成功导入 %lld 个工作空间",
        "spaces.feedback.orphans_cleaned": "已清理 %lld 个失效账户引用",
        "spaces.error.invalid_json": "所选文件不是有效的工作空间 JSON 配置文件。",
        "spaces.error.unsupported_version": "不支持的工作空间配置版本（v%lld）。",
        "spaces.error.empty_spaces": "JSON 文件中未包含任何工作空间配置。",
        "spaces.error.invalid_space": "工作空间条目无效：%@",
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
}
