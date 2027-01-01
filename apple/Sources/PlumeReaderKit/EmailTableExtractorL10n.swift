import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Email Table Extractor & Export Studio.
public enum EmailTableExtractorL10n: Sendable {
    public static let enTable: [String: String] = [
        "table_extractor.pill.singular": "1 table",
        "table_extractor.pill.plural": "%lld tables",
        "table_extractor.pill.help": "Inspect, sort, summarize, and export tables from this email",
        "table_extractor.pill.accessibility": "Email tables",

        "table_extractor.sheet.title": "Table Extractor & Export Studio",
        "table_extractor.sheet.subtitle_counts": "%lld rows × %lld columns",
        "table_extractor.sheet.subtitle_filtered": "%lld of %lld rows × %lld columns",
        "table_extractor.sheet.source_html": "HTML",
        "table_extractor.sheet.source_markdown": "Markdown",
        "table_extractor.sheet.done": "Done",

        "table_extractor.selector.table_label": "Table %lld",
        "table_extractor.selector.dimensions": "%lld×%lld",

        "table_extractor.search.placeholder": "Filter rows across all columns...",
        "table_extractor.search.clear": "Clear filter",
        "table_extractor.sort.tooltip": "Click column header to sort ascending, descending, or reset",
        "table_extractor.sort.reset": "Reset sort",

        "table_extractor.col_type.text": "Text",
        "table_extractor.col_type.number": "Number",
        "table_extractor.col_type.currency": "Currency",
        "table_extractor.col_type.percent": "Percent",
        "table_extractor.col_type.date": "Date",

        "table_extractor.stats.title": "Numeric Summary",
        "table_extractor.stats.sum": "Sum",
        "table_extractor.stats.avg": "Avg",
        "table_extractor.stats.min": "Min",
        "table_extractor.stats.max": "Max",
        "table_extractor.stats.count": "%lld values",
        "table_extractor.stats.none": "No numeric columns detected in this table",

        "table_extractor.safety.toggle": "Formula-safe CSV",
        "table_extractor.safety.help": "Prefix cells starting with =, +, -, @, tab, or CR with ' to prevent spreadsheet formula injection",

        "table_extractor.action.copy_csv": "Copy CSV",
        "table_extractor.action.copy_tsv": "Copy TSV",
        "table_extractor.action.copy_markdown": "Copy Markdown",
        "table_extractor.action.copy_json": "Copy JSON",
        "table_extractor.action.save_csv": "Save .csv",

        "table_extractor.feedback.copied_csv": "Copied CSV (%lld rows)",
        "table_extractor.feedback.copied_tsv": "Copied TSV (%lld rows)",
        "table_extractor.feedback.copied_markdown": "Copied Markdown (%lld rows)",
        "table_extractor.feedback.copied_json": "Copied JSON (%lld rows)",
        "table_extractor.feedback.saved_csv": "Saved %@",
        "table_extractor.feedback.save_failed": "Save failed: %@",
        "table_extractor.save_panel.title": "Export Table as CSV",

        "table_extractor.empty.no_tables_title": "No Tables Found",
        "table_extractor.empty.no_tables_subtitle": "This email does not contain structured HTML or Markdown tables.",
        "table_extractor.empty.no_matches_title": "No Matching Rows",
        "table_extractor.empty.no_matches_subtitle": "Try clearing or adjusting your search query.",
    ]

    public static let zhHansTable: [String: String] = [
        "table_extractor.pill.singular": "1 个表格",
        "table_extractor.pill.plural": "%lld 个表格",
        "table_extractor.pill.help": "查看、排序、汇总并导出邮件中的表格数据",
        "table_extractor.pill.accessibility": "邮件表格",

        "table_extractor.sheet.title": "邮件表格提取与导出工坊",
        "table_extractor.sheet.subtitle_counts": "%lld 行 × %lld 列",
        "table_extractor.sheet.subtitle_filtered": "筛选 %lld / %lld 行 × %lld 列",
        "table_extractor.sheet.source_html": "HTML",
        "table_extractor.sheet.source_markdown": "Markdown",
        "table_extractor.sheet.done": "完成",

        "table_extractor.selector.table_label": "表格 %lld",
        "table_extractor.selector.dimensions": "%lld×%lld",

        "table_extractor.search.placeholder": "按任意列搜索筛选行…",
        "table_extractor.search.clear": "清空筛选",
        "table_extractor.sort.tooltip": "点击列标题切换升序、降序或恢复原序",
        "table_extractor.sort.reset": "重置排序",

        "table_extractor.col_type.text": "文本",
        "table_extractor.col_type.number": "数值",
        "table_extractor.col_type.currency": "金额",
        "table_extractor.col_type.percent": "百分比",
        "table_extractor.col_type.date": "日期",

        "table_extractor.stats.title": "数值汇总",
        "table_extractor.stats.sum": "合计",
        "table_extractor.stats.avg": "均值",
        "table_extractor.stats.min": "最小",
        "table_extractor.stats.max": "最大",
        "table_extractor.stats.count": "%lld 项",
        "table_extractor.stats.none": "当前表格未检测到可汇总的数值列",

        "table_extractor.safety.toggle": "CSV 公式注入防护",
        "table_extractor.safety.help": "为以 =、+、-、@、Tab 或回车开头的单元格添加单引号 (') 前缀，防止表格软件执行恶意公式",

        "table_extractor.action.copy_csv": "复制 CSV",
        "table_extractor.action.copy_tsv": "复制 TSV",
        "table_extractor.action.copy_markdown": "复制 Markdown",
        "table_extractor.action.copy_json": "复制 JSON",
        "table_extractor.action.save_csv": "保存 .csv",

        "table_extractor.feedback.copied_csv": "已复制 CSV（%lld 行）",
        "table_extractor.feedback.copied_tsv": "已复制 TSV（%lld 行）",
        "table_extractor.feedback.copied_markdown": "已复制 Markdown（%lld 行）",
        "table_extractor.feedback.copied_json": "已复制 JSON（%lld 行）",
        "table_extractor.feedback.saved_csv": "已保存 %@",
        "table_extractor.feedback.save_failed": "保存失败：%@",
        "table_extractor.save_panel.title": "导出表格为 CSV",

        "table_extractor.empty.no_tables_title": "未检测到数据表格",
        "table_extractor.empty.no_tables_subtitle": "当前邮件不包含结构化 HTML 或 Markdown 数据表格。",
        "table_extractor.empty.no_matches_title": "没有匹配的数据行",
        "table_extractor.empty.no_matches_subtitle": "请尝试清空或调整搜索关键词。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }

    public static func pillLabel(tableCount: Int, localeCode: String) -> String {
        if tableCount == 1 {
            return string("table_extractor.pill.singular", localeCode: localeCode)
        }
        return format("table_extractor.pill.plural", localeCode: localeCode, Int64(tableCount))
    }

    public static func columnTypeLabel(_ type: EmailTableColumnType, localeCode: String) -> String {
        switch type {
        case .text: string("table_extractor.col_type.text", localeCode: localeCode)
        case .number: string("table_extractor.col_type.number", localeCode: localeCode)
        case .currency: string("table_extractor.col_type.currency", localeCode: localeCode)
        case .percent: string("table_extractor.col_type.percent", localeCode: localeCode)
        case .date: string("table_extractor.col_type.date", localeCode: localeCode)
        }
    }

    /// Formats numeric summary figures cleanly while preserving currency symbol or percent suffix.
    public static func formatStatValue(
        _ value: Double,
        stats: EmailTableNumericStats
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        let isWhole = abs(value.rounded() - value) < 1e-6 && stats.currencySymbol == nil
        formatter.minimumFractionDigits = stats.currencySymbol != nil ? 2 : 0
        formatter.maximumFractionDigits = isWhole ? 0 : 2
        let numberText = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        if let sym = stats.currencySymbol {
            if value < 0 && numberText.hasPrefix("-") {
                return "-\(sym)\(numberText.dropFirst())"
            }
            return "\(sym)\(numberText)"
        }
        if stats.isPercent {
            return "\(numberText)%"
        }
        return numberText
    }
}
