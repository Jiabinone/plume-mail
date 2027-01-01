import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Custom Keyboard Shortcuts Studio, keymap presets, conflict warnings, and actions.
public enum KeyboardShortcutL10n: Sendable {
    public static let enTable: [String: String] = [
        // Presets
        "shortcuts.preset.plume_default": "Plume Default",
        "shortcuts.preset.plume_default.desc": "Balanced macOS chords & single-key triage",
        "shortcuts.preset.gmail_classic": "Gmail Classic",
        "shortcuts.preset.gmail_classic.desc": "Classic Gmail web single-key workflow",
        "shortcuts.preset.superhuman_flow": "Superhuman Flow",
        "shortcuts.preset.superhuman_flow.desc": "Speed-first triage with ⌘J AI draft",
        "shortcuts.preset.vim_minimal": "Vim Minimal",
        "shortcuts.preset.vim_minimal.desc": "Ctrl chords with Vim-style J/K/X/Z",

        // Categories
        "shortcuts.category.all": "All",
        "shortcuts.category.navigation": "Navigation & Views",
        "shortcuts.category.actions": "Message Actions",
        "shortcuts.category.reading": "Reading & Export",
        "shortcuts.category.ai_global": "AI & Global",

        // Actions
        "shortcuts.action.command_palette": "Command Palette",
        "shortcuts.action.next_message": "Next Message",
        "shortcuts.action.prev_message": "Previous Message",
        "shortcuts.action.cheat_sheet": "Keyboard Shortcuts Guide",
        "shortcuts.action.compose": "Compose New Message",
        "shortcuts.action.reply": "Reply",
        "shortcuts.action.reply_all": "Reply All",
        "shortcuts.action.forward": "Forward",
        "shortcuts.action.quick_send": "Send Message",
        "shortcuts.action.archive": "Archive",
        "shortcuts.action.delete": "Delete",
        "shortcuts.action.toggle_read": "Mark Read / Unread",
        "shortcuts.action.toggle_star": "Star / Unstar",
        "shortcuts.action.toggle_mute": "Mute Thread",
        "shortcuts.action.snooze": "Snooze Message",
        "shortcuts.action.zoom_in": "Zoom In",
        "shortcuts.action.zoom_out": "Zoom Out",
        "shortcuts.action.zoom_reset": "Reset Zoom",
        "shortcuts.action.print": "Print Message",
        "shortcuts.action.translate": "Translate Message",
        "shortcuts.action.ai_summary": "AI Summary & Todos",
        "shortcuts.action.ai_draft": "AI Draft Reply",
        "shortcuts.action.sync_all": "Sync All Accounts",
        "shortcuts.action.lock_app": "Lock Plume Mail",

        // System Reserved Reasons
        "shortcuts.reserved.quit": "System reserved: Quit App (⌘Q)",
        "shortcuts.reserved.close": "System reserved: Close Window (⌘W)",
        "shortcuts.reserved.hide": "System reserved: Hide App (⌘H)",
        "shortcuts.reserved.minimize": "System reserved: Minimize Window (⌘M)",
        "shortcuts.reserved.copy": "System reserved: Copy (⌘C)",
        "shortcuts.reserved.paste": "System reserved: Paste (⌘V)",
        "shortcuts.reserved.cut": "System reserved: Cut (⌘X)",
        "shortcuts.reserved.select_all": "System reserved: Select All (⌘A)",
        "shortcuts.reserved.settings": "System reserved: Settings (⌘,)",
        "shortcuts.reserved.undo": "System reserved: Undo (⌘Z)",
        "shortcuts.reserved.redo": "System reserved: Redo (⇧⌘Z)",
        "shortcuts.reserved.spotlight": "System reserved: Spotlight (⌘Space)",

        // Settings Card
        "shortcuts.card.section": "KEYBOARD SHORTCUTS STUDIO",
        "shortcuts.card.title": "Keymap Preset & Custom Bindings",
        "shortcuts.card.subtitle": "Switch between Plume, Gmail, Superhuman, or Vim presets and resolve conflicts.",
        "shortcuts.card.footer": "Custom bindings sync live with the ? cheat sheet. Demo Mode keeps edits in memory.",
        "shortcuts.card.configure": "Customize Shortcuts…",
        "shortcuts.card.pill_customized": "%lld Customized",
        "shortcuts.card.pill_default": "Preset Defaults",
        "shortcuts.card.pill_conflicts": "%lld Conflicts",
        "shortcuts.card.pill_no_conflicts": "No Conflicts",
        "shortcuts.card.pill_demo": "Demo Memory",

        // Studio Sheet
        "shortcuts.studio.title": "Keyboard Shortcuts Studio",
        "shortcuts.studio.subtitle": "Pick a preset, click any shortcut badge to record new keys, or import/export JSON.",
        "shortcuts.studio.done": "Done",
        "shortcuts.studio.search_placeholder": "Search actions or keys…",
        "shortcuts.studio.recording_prompt": "Press keys… (Esc cancel · ⌫ reset)",
        "shortcuts.studio.recording_pill": "Press keys…",
        "shortcuts.studio.customized_badge": "%lld Customized",
        "shortcuts.studio.default_badge": "Preset Default",
        "shortcuts.studio.conflict_banner": "%lld binding conflict(s) detected. Swap duplicates or reset reserved keys.",
        "shortcuts.studio.conflict_duplicate": "Conflicts with %@",
        "shortcuts.studio.swap": "Swap",
        "shortcuts.studio.reset_action": "Reset",
        "shortcuts.studio.reset_all": "Reset All",
        "shortcuts.studio.import_json": "Import JSON…",
        "shortcuts.studio.export_json": "Export JSON…",
        "shortcuts.studio.empty_search": "No shortcuts match your current filter.",
        "shortcuts.studio.modified_tag": "Modified",
        "shortcuts.studio.demo_banner": "Demo Mode — Changes sync live to the ? cheat sheet without writing UserDefaults.",
        "shortcuts.studio.export_panel_title": "Export Keyboard Shortcuts",
        "shortcuts.studio.export_default_name": "plume-shortcuts.json",
        "shortcuts.studio.import_panel_title": "Import Keyboard Shortcuts",
        "shortcuts.studio.export_ok": "Exported to %@",
        "shortcuts.studio.export_err": "Export failed: %@",
        "shortcuts.studio.import_ok": "Loaded %@ (%lld overrides)",
        "shortcuts.studio.import_err": "Import failed: %@",

        // Cheat Sheet Entry
        "shortcuts.cheatsheet.customize": "Customize…",

        // Import Errors
        "shortcuts.import_error.invalid_json": "Invalid JSON keymap file.",
        "shortcuts.import_error.unsupported_version": "Unsupported keymap schema version.",
        "shortcuts.import_error.invalid_combo": "Keymap contains an empty or invalid key binding.",
    ]

    public static let zhHansTable: [String: String] = [
        // Presets
        "shortcuts.preset.plume_default": "Plume 默认",
        "shortcuts.preset.plume_default.desc": "均衡的 macOS 组合键与单键快速分拣",
        "shortcuts.preset.gmail_classic": "Gmail 经典",
        "shortcuts.preset.gmail_classic.desc": "经典 Gmail 网页端单键操作习惯",
        "shortcuts.preset.superhuman_flow": "Superhuman 极速流",
        "shortcuts.preset.superhuman_flow.desc": "以分拣速度为核心，搭配 ⌘J AI 起草",
        "shortcuts.preset.vim_minimal": "Vim 极简",
        "shortcuts.preset.vim_minimal.desc": "Ctrl 组合键与 Vim 风格 J/K/X/Z",

        // Categories
        "shortcuts.category.all": "全部",
        "shortcuts.category.navigation": "导航与视图",
        "shortcuts.category.actions": "邮件操作",
        "shortcuts.category.reading": "阅读与导出",
        "shortcuts.category.ai_global": "AI 与全局",

        // Actions
        "shortcuts.action.command_palette": "命令面板",
        "shortcuts.action.next_message": "下一封邮件",
        "shortcuts.action.prev_message": "上一封邮件",
        "shortcuts.action.cheat_sheet": "快捷键速查表",
        "shortcuts.action.compose": "新建邮件",
        "shortcuts.action.reply": "回复",
        "shortcuts.action.reply_all": "回复全部",
        "shortcuts.action.forward": "转发",
        "shortcuts.action.quick_send": "发送邮件",
        "shortcuts.action.archive": "归档",
        "shortcuts.action.delete": "删除",
        "shortcuts.action.toggle_read": "标为已读 / 未读",
        "shortcuts.action.toggle_star": "星标 / 取消星标",
        "shortcuts.action.toggle_mute": "静音会话",
        "shortcuts.action.snooze": "稍后提醒",
        "shortcuts.action.zoom_in": "放大",
        "shortcuts.action.zoom_out": "缩小",
        "shortcuts.action.zoom_reset": "重置缩放",
        "shortcuts.action.print": "打印邮件",
        "shortcuts.action.translate": "翻译邮件",
        "shortcuts.action.ai_summary": "AI 摘要与待办",
        "shortcuts.action.ai_draft": "AI 起草回复",
        "shortcuts.action.sync_all": "同步全部账户",
        "shortcuts.action.lock_app": "锁定 Plume Mail",

        // System Reserved Reasons
        "shortcuts.reserved.quit": "系统保留：退出应用 (⌘Q)",
        "shortcuts.reserved.close": "系统保留：关闭窗口 (⌘W)",
        "shortcuts.reserved.hide": "系统保留：隐藏应用 (⌘H)",
        "shortcuts.reserved.minimize": "系统保留：最小化窗口 (⌘M)",
        "shortcuts.reserved.copy": "系统保留：复制 (⌘C)",
        "shortcuts.reserved.paste": "系统保留：粘贴 (⌘V)",
        "shortcuts.reserved.cut": "系统保留：剪切 (⌘X)",
        "shortcuts.reserved.select_all": "系统保留：全选 (⌘A)",
        "shortcuts.reserved.settings": "系统保留：打开设置 (⌘,)",
        "shortcuts.reserved.undo": "系统保留：撤销 (⌘Z)",
        "shortcuts.reserved.redo": "系统保留：重做 (⇧⌘Z)",
        "shortcuts.reserved.spotlight": "系统保留：聚焦搜索 (⌘Space)",

        // Settings Card
        "shortcuts.card.section": "快捷键工坊与预设",
        "shortcuts.card.title": "键位预设与自定义快捷键",
        "shortcuts.card.subtitle": "一键切换 Plume、Gmail、Superhuman 或 Vim 预设，自定义按键并实时排查冲突。",
        "shortcuts.card.footer": "自定义快捷键实时同步至 ? 速查面板；演示模式下所有更改仅保留在内存中。",
        "shortcuts.card.configure": "自定义快捷键…",
        "shortcuts.card.pill_customized": "已自定义 %lld 项",
        "shortcuts.card.pill_default": "预设默认",
        "shortcuts.card.pill_conflicts": "%lld 处冲突",
        "shortcuts.card.pill_no_conflicts": "无冲突",
        "shortcuts.card.pill_demo": "演示内存模式",

        // Studio Sheet
        "shortcuts.studio.title": "自定义快捷键工坊",
        "shortcuts.studio.subtitle": "选择键位预设、点击右侧按键徽章录制新快捷键，或导入导出 JSON 键位方案。",
        "shortcuts.studio.done": "完成",
        "shortcuts.studio.search_placeholder": "搜索动作或快捷键…",
        "shortcuts.studio.recording_prompt": "等待按键… (Esc 取消 · ⌫ 还原)",
        "shortcuts.studio.recording_pill": "等待按键…",
        "shortcuts.studio.customized_badge": "已自定义 %lld 项",
        "shortcuts.studio.default_badge": "默认预设",
        "shortcuts.studio.conflict_banner": "检测到 %lld 处键位冲突，建议互换重复绑定或还原系统保留键。",
        "shortcuts.studio.conflict_duplicate": "与「%@」重复",
        "shortcuts.studio.swap": "互换",
        "shortcuts.studio.reset_action": "还原",
        "shortcuts.studio.reset_all": "全部重置",
        "shortcuts.studio.import_json": "导入 JSON…",
        "shortcuts.studio.export_json": "导出 JSON…",
        "shortcuts.studio.empty_search": "当前筛选条件下没有匹配的快捷键。",
        "shortcuts.studio.modified_tag": "已改",
        "shortcuts.studio.demo_banner": "演示模式 — 更改将实时投影至 ? 速查面板，不会写入本地偏好。",
        "shortcuts.studio.export_panel_title": "导出快捷键配置",
        "shortcuts.studio.export_default_name": "plume-shortcuts.json",
        "shortcuts.studio.import_panel_title": "导入快捷键配置",
        "shortcuts.studio.export_ok": "已导出至 %@",
        "shortcuts.studio.export_err": "导出失败：%@",
        "shortcuts.studio.import_ok": "已导入「%@」（%lld 项自定义）",
        "shortcuts.studio.import_err": "导入失败：%@",

        // Cheat Sheet Entry
        "shortcuts.cheatsheet.customize": "自定义…",

        // Import Errors
        "shortcuts.import_error.invalid_json": "无效的 JSON 键位配置文件。",
        "shortcuts.import_error.unsupported_version": "不支持的键位配置版本。",
        "shortcuts.import_error.invalid_combo": "配置中包含空或非法的按键绑定。",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
