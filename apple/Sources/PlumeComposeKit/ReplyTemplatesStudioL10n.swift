import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Reply Templates & Snippets Studio, categories, sort orders, variables, and import/export.
public enum ReplyTemplatesStudioL10n: Sendable {
    public static let enTable: [String: String] = [
        // Categories
        "category.general": "General",
        "category.follow_up": "Follow-up",
        "category.meeting": "Meeting",
        "category.support": "Support",
        "category.gratitude": "Gratitude",

        // Sort Orders
        "sort.usage": "Most Used",
        "sort.updated_at": "Recently Updated",
        "sort.title": "Title (A–Z)",
        "sort.shortcut": "Shortcut (/a–z)",

        // Variables
        "var.first_name": "First Name",
        "var.first_name.desc": "Recipient's first name (falls back to email prefix)",
        "var.name": "Full Name",
        "var.name.desc": "Recipient's display name",
        "var.email": "Email",
        "var.email.desc": "Recipient's email address",
        "var.date": "Date",
        "var.date.desc": "Current local date (yyyy-MM-dd)",
        "var.my_name": "My Name",
        "var.my_name.desc": "Your active sender display name",
        "var.subject": "Subject",
        "var.subject.desc": "Cleaned email subject without Re:/Fwd: prefixes",

        // Popover Entry
        "popover.manage": "Manage…",

        // Settings Card
        "card.section": "REPLY TEMPLATES & SNIPPETS STUDIO",
        "card.title": "Templates & /Slash Snippets",
        "card.subtitle": "Organize reusable replies by category, pin favorites, insert {{variables}}, and share JSON packs.",
        "card.footer": "Core templates sync with Compose & Quick Reply. Categories and favorites stay local; --demo runs in memory.",
        "card.open_studio": "Open Studio…",
        "card.count_badge": "%lld Templates",
        "card.fav_badge": "%lld Favorites",
        "card.demo_badge": "Demo Mode",
        "card.top_shortcuts": "Top Shortcuts",
        "card.no_shortcuts": "No /slash shortcuts yet — open the studio or install the starter pack.",

        // Studio Header & Toolbar
        "studio.title": "Reply Templates & Snippets Studio",
        "studio.subtitle": "Manage categories, favorites, /slash shortcuts, live {{variable}} previews, and JSON bundles.",
        "studio.done": "Done",
        "studio.new_template": "New",
        "studio.starter_pack": "Starter Pack",
        "studio.import_json": "Import…",
        "studio.export_json": "Export…",
        "studio.demo_banner": "Demo Mode — Starter templates and category tags stay isolated in memory without touching real data.",

        // Studio Sidebar
        "studio.stats.total": "%lld total",
        "studio.stats.favorites": "%lld starred",
        "studio.stats.uses": "%lld uses",
        "studio.search_placeholder": "Search title, /shortcut, tags…",
        "studio.sort_label": "Sort",
        "studio.filter.all": "All",
        "studio.filter.favorites": "Favorites",
        "studio.empty_list.title": "No templates match",
        "studio.empty_list.subtitle": "Adjust your filter, create a template, or install the 6-template starter pack.",
        "studio.empty_list.new": "New Template",
        "studio.empty_list.starter": "Install Starter Pack",
        "studio.row.uses": "%lld×",

        // Studio Editor & Preview
        "studio.editor.new_title": "New Template",
        "studio.editor.edit_title": "Edit Template",
        "studio.editor.title_label": "Title",
        "studio.editor.title_placeholder": "e.g. Proposal Follow-up",
        "studio.editor.shortcut_label": "/Slash Shortcut",
        "studio.editor.shortcut_placeholder": "e.g. followup",
        "studio.editor.shortcut_hint": "Lowercase slug only (a-z, 0-9, -, _). Type /%@ in Compose to expand.",
        "studio.editor.shortcut_conflict": "Conflicts with \"%@\"",
        "studio.editor.category_label": "Category",
        "studio.editor.favorite_on": "Starred",
        "studio.editor.favorite_off": "Star",
        "studio.editor.tags_label": "Tags",
        "studio.editor.tags_placeholder": "Comma-separated tags (optional)",
        "studio.editor.body_label": "Template Body",
        "studio.editor.body_placeholder": "Write your template… Click a variable chip below to insert {{first_name}} or {{subject}}.",
        "studio.editor.variables_label": "Insert Variable",
        "studio.editor.preview_label": "Live Preview",
        "studio.editor.preview_context_toggle": "Sample Context",
        "studio.editor.preview_name": "Recipient Name",
        "studio.editor.preview_email": "Recipient Email",
        "studio.editor.preview_subject": "Subject",
        "studio.editor.preview_my_name": "My Name",
        "studio.editor.preview_empty": "Start typing a template body to preview rendered output.",
        "studio.editor.save": "Save Template",
        "studio.editor.saving": "Saving…",
        "studio.editor.duplicate": "Duplicate",
        "studio.editor.delete": "Delete",
        "studio.editor.delete_confirm_title": "Delete \"%@\"?",
        "studio.editor.delete_confirm_message": "This removes the template and its /slash shortcut.",
        "studio.editor.delete_confirm_action": "Delete Template",
        "studio.editor.cancel": "Cancel",
        "studio.editor.empty_selection_title": "Select a template to inspect or edit",
        "studio.editor.empty_selection_subtitle": "Pick an item on the left, create a new snippet, or install the curated starter pack.",

        // Starter Pack & Import / Export
        "studio.starter.installed": "Installed %lld starter template(s) (%lld skipped to preserve existing shortcuts).",
        "studio.starter.all_present": "All 6 starter templates or matching /shortcuts are already present.",
        "studio.export.panel_title": "Export Reply Templates",
        "studio.export.default_name": "plume-reply-templates.json",
        "studio.export.ok": "Exported %lld template(s) to %@.",
        "studio.export.err": "Export failed: %@",
        "studio.import.panel_title": "Import Reply Templates JSON",
        "studio.import.preview_title": "Import Preview",
        "studio.import.preview_subtitle": "Review new templates and /shortcut collisions before importing.",
        "studio.import.summary_total": "%lld in file",
        "studio.import.summary_new": "%lld new",
        "studio.import.summary_conflicts": "%lld conflicts",
        "studio.import.summary_skip": "%lld skipped",
        "studio.import.summary_update": "%lld updated",
        "studio.import.policy_label": "When a /shortcut or title already exists:",
        "studio.import.policy_skip": "Skip Conflicts",
        "studio.import.policy_overwrite": "Overwrite Existing",
        "studio.import.conflict_shortcut": "Shortcut /%@ matches \"%@\"",
        "studio.import.conflict_title": "Title matches \"%@\"",
        "studio.import.confirm": "Import %lld Item(s)",
        "studio.import.nothing_to_apply": "No changes to apply under current conflict policy.",
        "studio.import.ok": "Imported %lld new and updated %lld existing template(s).",
        "studio.import.err": "Import failed: %@",

        // Import Errors
        "import_error.invalid_json": "Invalid JSON templates bundle.",
        "import_error.unsupported_version": "Unsupported bundle version (%lld).",
        "import_error.empty_bundle": "The selected bundle contains no templates.",

        // Status & Errors
        "studio.status.saved": "Saved \"%@\".",
        "studio.status.saved_demo": "Saved \"%@\" in Demo memory.",
        "studio.status.duplicated": "Created editable copy \"%@\".",
        "studio.status.deleted": "Deleted template.",
        "studio.status.deleted_demo": "Removed template in Demo memory.",
        "studio.error.save_failed": "Could not save template. Please check daemon connection.",
        "studio.error.delete_failed": "Could not delete template. Please check daemon connection.",

        // Fallback Copy Suffix
        "fallback.copy_suffix": "Copy",
    ]

    public static let zhHansTable: [String: String] = [
        // Categories
        "category.general": "通用",
        "category.follow_up": "跟进",
        "category.meeting": "会议",
        "category.support": "支持",
        "category.gratitude": "致谢",

        // Sort Orders
        "sort.usage": "按使用频率",
        "sort.updated_at": "按最近更新",
        "sort.title": "按标题排序",
        "sort.shortcut": "按 /快捷指令",

        // Variables
        "var.first_name": "名字",
        "var.first_name.desc": "收件人名字（无空格姓名保留全称，否则回退邮箱前缀）",
        "var.name": "全名",
        "var.name.desc": "收件人显示姓名",
        "var.email": "邮箱",
        "var.email.desc": "收件人邮箱地址",
        "var.date": "日期",
        "var.date.desc": "当前本地日期（yyyy-MM-dd）",
        "var.my_name": "我的署名",
        "var.my_name.desc": "当前发件账号显示名称",
        "var.subject": "主题",
        "var.subject.desc": "去除 Re:/Fwd:/回复：前缀后的邮件主题",

        // Popover Entry
        "popover.manage": "管理…",

        // Settings Card
        "card.section": "回复模板与快捷片段工坊",
        "card.title": "模板库与 /斜杠快捷片段",
        "card.subtitle": "按分类整理高频回复、收藏置顶、快捷插入 {{变量}} 并支持 JSON 团队分享。",
        "card.footer": "核心模板实时同步至写信与快捷回复栏；分类与收藏保存在本地，--demo 仅在内存运行。",
        "card.open_studio": "打开工坊…",
        "card.count_badge": "%lld 个模板",
        "card.fav_badge": "%lld 个收藏",
        "card.demo_badge": "演示模式",
        "card.top_shortcuts": "高频指令",
        "card.no_shortcuts": "暂无 /斜杠指令 — 打开工坊新建或一键安装新手精选包。",

        // Studio Header & Toolbar
        "studio.title": "回复模板与快捷片段管理工坊",
        "studio.subtitle": "管理分类标签、收藏置顶、/斜杠短语、实时 {{变量}} 预览及 JSON 导入导出。",
        "studio.done": "完成",
        "studio.new_template": "新建",
        "studio.starter_pack": "新手包",
        "studio.import_json": "导入…",
        "studio.export_json": "导出…",
        "studio.demo_banner": "演示模式 — 模板与分类元信息仅在内存中生效，不会修改真实环境数据。",

        // Studio Sidebar
        "studio.stats.total": "共 %lld 条",
        "studio.stats.favorites": "%lld 收藏",
        "studio.stats.uses": "累计 %lld 次",
        "studio.search_placeholder": "搜索标题、/指令、标签…",
        "studio.sort_label": "排序",
        "studio.filter.all": "全部",
        "studio.filter.favorites": "收藏",
        "studio.empty_list.title": "暂无匹配模板",
        "studio.empty_list.subtitle": "调整筛选条件、新建模板，或一键安装 6 条新手精选包。",
        "studio.empty_list.new": "新建模板",
        "studio.empty_list.starter": "安装新手精选包",
        "studio.row.uses": "%lld次",

        // Studio Editor & Preview
        "studio.editor.new_title": "新建模板",
        "studio.editor.edit_title": "编辑模板",
        "studio.editor.title_label": "模板标题",
        "studio.editor.title_placeholder": "例如：报价方案跟进",
        "studio.editor.shortcut_label": "/斜杠快捷指令",
        "studio.editor.shortcut_placeholder": "例如：followup",
        "studio.editor.shortcut_hint": "仅保留小写字母、数字、- 和 _；写信时输入 /%@ 即可展开。",
        "studio.editor.shortcut_conflict": "与「%@」指令重名冲突",
        "studio.editor.category_label": "所属分类",
        "studio.editor.favorite_on": "已收藏",
        "studio.editor.favorite_off": "收藏",
        "studio.editor.tags_label": "自定义标签",
        "studio.editor.tags_placeholder": "多个标签用逗号分隔（可选）",
        "studio.editor.body_label": "模板正文",
        "studio.editor.body_placeholder": "输入模板内容… 点击下方变量芯片即可插入 {{first_name}} 或 {{subject}}。",
        "studio.editor.variables_label": "一键插入变量",
        "studio.editor.preview_label": "实时插值预览",
        "studio.editor.preview_context_toggle": "示例上下文",
        "studio.editor.preview_name": "收件人姓名",
        "studio.editor.preview_email": "收件人邮箱",
        "studio.editor.preview_subject": "邮件主题",
        "studio.editor.preview_my_name": "我的署名",
        "studio.editor.preview_empty": "输入模板正文后将在此实时显示变量替换效果。",
        "studio.editor.save": "保存模板",
        "studio.editor.saving": "保存中…",
        "studio.editor.duplicate": "复制副本",
        "studio.editor.delete": "删除",
        "studio.editor.delete_confirm_title": "确认删除「%@」？",
        "studio.editor.delete_confirm_message": "删除后该模板及其 /斜杠快捷指令将一并移除。",
        "studio.editor.delete_confirm_action": "确认删除",
        "studio.editor.cancel": "取消",
        "studio.editor.empty_selection_title": "选择一个模板以查看或编辑",
        "studio.editor.empty_selection_subtitle": "在左侧列表点选模板、新建快捷片段，或安装内置新手精选包。",

        // Starter Pack & Import / Export
        "studio.starter.installed": "已安装 %lld 条新手模板（跳过 %lld 条以避免覆盖现有指令）。",
        "studio.starter.all_present": "6 条新手精选模板或对应 /指令均已存在，未做重复添加。",
        "studio.export.panel_title": "导出回复模板库",
        "studio.export.default_name": "plume-reply-templates.json",
        "studio.export.ok": "已导出 %lld 条模板至 %@。",
        "studio.export.err": "导出失败：%@",
        "studio.import.panel_title": "导入回复模板 JSON",
        "studio.import.preview_title": "导入预览与冲突检查",
        "studio.import.preview_subtitle": "确认新增数量与重名冲突策略后再执行导入。",
        "studio.import.summary_total": "文件共 %lld 条",
        "studio.import.summary_new": "新增 %lld 条",
        "studio.import.summary_conflicts": "冲突 %lld 条",
        "studio.import.summary_skip": "跳过 %lld 条",
        "studio.import.summary_update": "覆盖更新 %lld 条",
        "studio.import.policy_label": "当 /指令或标题已存在时：",
        "studio.import.policy_skip": "跳过冲突项",
        "studio.import.policy_overwrite": "覆盖更新已有项",
        "studio.import.conflict_shortcut": "指令 /%@ 与「%@」冲突",
        "studio.import.conflict_title": "标题与「%@」重名",
        "studio.import.confirm": "确认导入（%lld 项变更）",
        "studio.import.nothing_to_apply": "当前策略下无可应用的新增或更新项。",
        "studio.import.ok": "成功导入 %lld 条新模板，更新 %lld 条已有模板。",
        "studio.import.err": "导入失败：%@",

        // Import Errors
        "import_error.invalid_json": "无效的 JSON 模板文件。",
        "import_error.unsupported_version": "不支持的模板包版本（v%lld）。",
        "import_error.empty_bundle": "所选 JSON 文件不包含任何模板。",

        // Status & Errors
        "studio.status.saved": "已保存「%@」。",
        "studio.status.saved_demo": "已在演示内存中保存「%@」。",
        "studio.status.duplicated": "已创建可编辑副本「%@」。",
        "studio.status.deleted": "模板已删除。",
        "studio.status.deleted_demo": "已在演示内存中移除模板。",
        "studio.error.save_failed": "保存模板失败，请检查后台服务连接。",
        "studio.error.delete_failed": "删除模板失败，请检查后台服务连接。",

        // Fallback Copy Suffix
        "fallback.copy_suffix": "副本",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
