import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Custom Labels Manager & Consolidation Studio.
public enum LabelManagerL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry points
        "labels.manager.open_button": "Manage Labels…",
        "labels.manager.card_title": "Custom Labels & Health Studio",
        "labels.manager.card_subtitle": "Audit unused or near-duplicate labels, reorder priority, merge duplicates atomically, or back up as JSON.",
        "labels.manager.card_summary": "%1$lld labels · %2$lld tagged · %3$lld empty · %4$lld duplicate groups",
        "labels.manager.card_manage_button": "Open Label Studio…",

        // Studio header
        "labels.studio.title": "Label Manager & Health Studio",
        "labels.studio.subtitle": "Organize custom color labels, merge duplicates safely, and maintain clean taxonomy.",
        "labels.studio.done": "Done",
        "labels.studio.new_label": "New Label",
        "labels.studio.import": "Import JSON…",
        "labels.studio.export": "Export JSON…",

        // Summary stats
        "labels.studio.stat.total": "Total Labels",
        "labels.studio.stat.tagged": "Total Tagged",
        "labels.studio.stat.empty": "Empty Labels",
        "labels.studio.stat.duplicates": "Duplicate Groups",

        // Health banner
        "labels.studio.health.empty_banner": "%lld unused label(s) have 0 messages.",
        "labels.studio.health.clean_empty": "Clean Empty",
        "labels.studio.health.dup_banner": "%lld near-duplicate label group(s) detected (case/separator conflict).",
        "labels.studio.health.review_merge": "Review Merge",
        "labels.studio.health.all_good": "All labels look healthy with no empty or near-duplicate conflicts.",

        // Controls
        "labels.studio.search_placeholder": "Filter labels…",
        "labels.studio.sort.label": "Sort",
        "labels.studio.sort.manual": "Manual",
        "labels.studio.sort.count": "Most Used",
        "labels.studio.sort.name": "Name A–Z",
        "labels.studio.create_placeholder": "Label name (max 48 chars)",
        "labels.studio.create_save": "Add",
        "labels.studio.cancel": "Cancel",

        // Row actions & empty state
        "labels.studio.row.count": "%lld msgs",
        "labels.studio.row.share": "%lld%%",
        "labels.studio.row.move_up": "Move up",
        "labels.studio.row.move_down": "Move down",
        "labels.studio.row.merge": "Merge into…",
        "labels.studio.row.rename": "Rename",
        "labels.studio.row.delete": "Delete",
        "labels.studio.row.color_help": "Change label color",
        "labels.studio.empty.title": "No Labels Yet",
        "labels.studio.empty.desc": "Create a custom label above or import a JSON label bundle to get started.",
        "labels.studio.empty.filtered": "No labels match your search filter.",

        // Merge sheet
        "labels.studio.merge.title": "Merge Labels",
        "labels.studio.merge.subtitle": "Combine selected source label(s) into a single target label inside one atomic transaction.",
        "labels.studio.merge.sources_label": "Source Labels",
        "labels.studio.merge.target_label": "Target Label",
        "labels.studio.merge.delete_sources": "Delete source labels after merging",
        "labels.studio.merge.confirm": "Merge Now",
        "labels.studio.merge.pick_source_hint": "Select at least one source label different from the target.",

        // Confirmations
        "labels.studio.delete_confirm.title": "Delete Label?",
        "labels.studio.delete_confirm.message": "Delete “%1$@” and detach it from %2$lld message(s)? Messages themselves will not be deleted.",
        "labels.studio.delete_confirm.action": "Delete Label",
        "labels.studio.cleanup_confirm.title": "Delete All Empty Labels?",
        "labels.studio.cleanup_confirm.message": "Remove all %lld labels with 0 messages?",
        "labels.studio.cleanup_confirm.action": "Remove Empty",

        // Import preview sheet
        "labels.studio.import_preview.title": "Import Labels Preview",
        "labels.studio.import_preview.subtitle": "Bundle schema v%lld · deduplicated against existing labels",
        "labels.studio.import_preview.stat_new": "New to Import",
        "labels.studio.import_preview.stat_duplicate": "Duplicates Skipped",
        "labels.studio.import_preview.stat_invalid": "Invalid Skipped",
        "labels.studio.import_preview.empty_title": "Nothing New to Import",
        "labels.studio.import_preview.empty_desc": "All labels in this file already exist or did not pass validation.",
        "labels.studio.import_preview.confirm": "Import %lld Label(s)",

        // Toasts / errors
        "labels.studio.toast.merged": "Merged %1$lld source label(s) (%2$lld link(s) migrated).",
        "labels.studio.toast.reordered": "Label order updated.",
        "labels.studio.toast.cleaned": "Removed %lld empty label(s).",
        "labels.studio.toast.exported": "Exported %1$lld label(s) to %2$@.",
        "labels.studio.toast.imported": "Imported %lld label(s).",
        "labels.studio.error.invalid_json": "Invalid label bundle JSON: %@",
        "labels.studio.error.export_empty": "There are no labels to export.",
        "labels.studio.error.save_failed": "Failed to save label changes: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry points
        "labels.manager.open_button": "管理标签…",
        "labels.manager.card_title": "自定义标签与整理工坊",
        "labels.manager.card_subtitle": "排查空标签与近似重复标签、调整排序权重、原子合并冲突标签，或导出 JSON 备份。",
        "labels.manager.card_summary": "%1$lld 个标签 · %2$lld 次标记 · %3$lld 个空标签 · %4$lld 组近似重复",
        "labels.manager.card_manage_button": "打开标签工坊…",

        // Studio header
        "labels.studio.title": "标签管理与整理工坊",
        "labels.studio.subtitle": "集中维护自定义颜色标签、安全合并重复项并保持分类体系整洁。",
        "labels.studio.done": "完成",
        "labels.studio.new_label": "新建标签",
        "labels.studio.import": "导入 JSON…",
        "labels.studio.export": "导出 JSON…",

        // Summary stats
        "labels.studio.stat.total": "标签总数",
        "labels.studio.stat.tagged": "总标记次数",
        "labels.studio.stat.empty": "空标签",
        "labels.studio.stat.duplicates": "近似重复组",

        // Health banner
        "labels.studio.health.empty_banner": "检测到 %lld 个 0 封邮件的空标签。",
        "labels.studio.health.clean_empty": "一键清理",
        "labels.studio.health.dup_banner": "检测到 %lld 组近似重复标签（大小写/分隔符冲突）。",
        "labels.studio.health.review_merge": "合并整理",
        "labels.studio.health.all_good": "标签体系健康，未发现空标签或近似重复冲突。",

        // Controls
        "labels.studio.search_placeholder": "筛选标签…",
        "labels.studio.sort.label": "排序",
        "labels.studio.sort.manual": "手动顺序",
        "labels.studio.sort.count": "最常用",
        "labels.studio.sort.name": "名称 A–Z",
        "labels.studio.create_placeholder": "标签名称（最多 48 个字符）",
        "labels.studio.create_save": "添加",
        "labels.studio.cancel": "取消",

        // Row actions & empty state
        "labels.studio.row.count": "%lld 封",
        "labels.studio.row.share": "%lld%%",
        "labels.studio.row.move_up": "上移",
        "labels.studio.row.move_down": "下移",
        "labels.studio.row.merge": "合并到…",
        "labels.studio.row.rename": "重命名",
        "labels.studio.row.delete": "删除",
        "labels.studio.row.color_help": "切换标签颜色",
        "labels.studio.empty.title": "暂无自定义标签",
        "labels.studio.empty.desc": "点击上方新建标签或导入 JSON 配置文件开始整理。",
        "labels.studio.empty.filtered": "没有匹配当前筛选条件的标签。",

        // Merge sheet
        "labels.studio.merge.title": "合并标签",
        "labels.studio.merge.subtitle": "在单一事务内将所选源标签的全部邮件关联迁移至目标标签。",
        "labels.studio.merge.sources_label": "源标签",
        "labels.studio.merge.target_label": "目标标签",
        "labels.studio.merge.delete_sources": "合并后删除源标签",
        "labels.studio.merge.confirm": "确认合并",
        "labels.studio.merge.pick_source_hint": "请至少选择一个不同于目标标签的源标签。",

        // Confirmations
        "labels.studio.delete_confirm.title": "删除标签？",
        "labels.studio.delete_confirm.message": "确认删除“%1$@”并从 %2$lld 封邮件上移除该标签？邮件本身不会被删除。",
        "labels.studio.delete_confirm.action": "删除标签",
        "labels.studio.cleanup_confirm.title": "清理所有空标签？",
        "labels.studio.cleanup_confirm.message": "确认删除全部 %lld 个 0 封邮件的空标签？",
        "labels.studio.cleanup_confirm.action": "清理空标签",

        // Import preview sheet
        "labels.studio.import_preview.title": "导入标签预览",
        "labels.studio.import_preview.subtitle": "配置版本 v%lld · 已自动与现有标签去重",
        "labels.studio.import_preview.stat_new": "待导入",
        "labels.studio.import_preview.stat_duplicate": "重复跳过",
        "labels.studio.import_preview.stat_invalid": "无效跳过",
        "labels.studio.import_preview.empty_title": "没有可导入的新标签",
        "labels.studio.import_preview.empty_desc": "文件中的所有标签均已存在或未通过格式校验。",
        "labels.studio.import_preview.confirm": "导入 %lld 个标签",

        // Toasts / errors
        "labels.studio.toast.merged": "已合并 %1$lld 个源标签（迁移 %2$lld 条关联）。",
        "labels.studio.toast.reordered": "标签顺序已更新。",
        "labels.studio.toast.cleaned": "已清理 %lld 个空标签。",
        "labels.studio.toast.exported": "已导出 %1$lld 个标签到 %2$@。",
        "labels.studio.toast.imported": "已导入 %lld 个标签。",
        "labels.studio.error.invalid_json": "无法解析标签配置 JSON：%@",
        "labels.studio.error.export_empty": "当前没有可导出的标签。",
        "labels.studio.error.save_failed": "保存标签变更失败：%@",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys).union(zhHansTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isChinese = localeCode.lowercased().hasPrefix("zh")
        if isChinese, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(format: string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
