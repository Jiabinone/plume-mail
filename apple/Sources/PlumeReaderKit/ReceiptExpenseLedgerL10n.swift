import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Attachments Hub Receipt & Invoice Expense Ledger and Reimbursement Exporter.
public enum ReceiptExpenseLedgerL10n: Sendable {
    public static let enTable: [String: String] = [
        "ledger.hub.open_button": "Expense Ledger",
        "ledger.hub.open_help": "Open Receipt & Invoice Expense Ledger",

        "ledger.sheet.title": "Receipt & Invoice Expense Ledger",
        "ledger.sheet.subtitle": "Review detected receipts, verify amounts inline, and export CSV or standardized PDF bundles.",
        "ledger.sheet.done": "Done",
        "ledger.sheet.demo_badge": "Demo Mode (Isolated)",

        "ledger.period.all": "All",
        "ledger.period.this_month": "This Month",
        "ledger.period.last_month": "Last Month",
        "ledger.period.this_quarter": "This Quarter",
        "ledger.period.this_year": "This Year",

        "ledger.category.all": "All Categories",
        "ledger.category.cloud_saas": "Cloud & SaaS",
        "ledger.category.travel_transport": "Travel & Transport",
        "ledger.category.dining_office": "Dining & Office",
        "ledger.category.utilities_telecom": "Utilities & Telecom",
        "ledger.category.other": "Other",

        "ledger.summary.included": "%1$lld / %2$lld selected",
        "ledger.summary.parsed": "%1$lld / %2$lld amounts detected",
        "ledger.summary.no_amounts": "No amounts entered yet",
        "ledger.summary.totals_label": "Totals",

        "ledger.col.include": "Include",
        "ledger.col.date": "Date",
        "ledger.col.vendor": "Vendor",
        "ledger.col.category": "Category",
        "ledger.col.currency": "Currency",
        "ledger.col.amount": "Amount",
        "ledger.col.file": "File",

        "ledger.amount.placeholder": "Amount",
        "ledger.amount.unverified": "Unverified",
        "ledger.select_all": "Select All",
        "ledger.deselect_all": "Deselect All",
        "ledger.reset_overrides": "Reset Edits",
        "ledger.reset_overrides.help": "Clear manual amount, category, and selection edits",

        "ledger.action.copy_markdown": "Copy Markdown",
        "ledger.action.export_csv": "Export CSV…",
        "ledger.action.export_bundle": "Export Bundle…",
        "ledger.action.cancel_export": "Cancel",
        "ledger.action.reveal_finder": "Reveal in Finder",

        "ledger.export.csv_panel_title": "Export Expense Ledger CSV",
        "ledger.export.csv_default_name": "expense-ledger.csv",
        "ledger.export.bundle_panel_title": "Choose Folder for Reimbursement Bundle",
        "ledger.export.bundle_prompt": "Export Here",
        "ledger.export.progress": "Exporting %1$lld / %2$lld…",
        "ledger.export.cancelled": "Export cancelled.",
        "ledger.export.empty": "Select at least one receipt to export.",

        "ledger.feedback.copied_markdown": "Copied Markdown table (%lld items) to clipboard.",
        "ledger.feedback.exported_csv": "Exported CSV (%1$lld items) to %2$@.",
        "ledger.feedback.exported_bundle": "Exported %1$lld files + expense-ledger.csv to %2$@.",
        "ledger.feedback.exported_bundle_partial": "Exported %1$lld files (%2$lld failed) + expense-ledger.csv to %3$@.",
        "ledger.feedback.export_failed": "Export failed: %@",

        "ledger.markdown.total_summary": "**Total (%1$lld items):** %2$@",
        "ledger.markdown.no_items": "No receipts selected.",

        "ledger.empty.all.title": "No receipts or invoices detected",
        "ledger.empty.all.subtitle": "PDF receipts and invoice attachments from your emails appear here automatically.",
        "ledger.empty.filtered.title": "No receipts match this filter",
        "ledger.empty.filtered.subtitle": "Try switching the time period or category filter.",
    ]

    public static let zhHansTable: [String: String] = [
        "ledger.hub.open_button": "票据台账",
        "ledger.hub.open_help": "打开票据报销台账与标准化导出",

        "ledger.sheet.title": "票据报销台账",
        "ledger.sheet.subtitle": "自动汇总票据与账单附件，支持行内校对金额及导出标准报销包。",
        "ledger.sheet.done": "完成",
        "ledger.sheet.demo_badge": "演示模式（隔离存储）",

        "ledger.period.all": "全部",
        "ledger.period.this_month": "本月",
        "ledger.period.last_month": "上月",
        "ledger.period.this_quarter": "本季度",
        "ledger.period.this_year": "今年",

        "ledger.category.all": "全部分类",
        "ledger.category.cloud_saas": "云服务与 SaaS",
        "ledger.category.travel_transport": "差旅交通",
        "ledger.category.dining_office": "餐饮办公",
        "ledger.category.utilities_telecom": "水电通信",
        "ledger.category.other": "其他",

        "ledger.summary.included": "已选 %1$lld / %2$lld 项",
        "ledger.summary.parsed": "已识别 %1$lld / %2$lld 笔金额",
        "ledger.summary.no_amounts": "暂未录入金额",
        "ledger.summary.totals_label": "合计",

        "ledger.col.include": "纳入",
        "ledger.col.date": "日期",
        "ledger.col.vendor": "商户",
        "ledger.col.category": "分类",
        "ledger.col.currency": "币种",
        "ledger.col.amount": "金额",
        "ledger.col.file": "附件",

        "ledger.amount.placeholder": "填入金额",
        "ledger.amount.unverified": "待填金额",
        "ledger.select_all": "全选",
        "ledger.deselect_all": "全不选",
        "ledger.reset_overrides": "重置修改",
        "ledger.reset_overrides.help": "清除手动修改的金额、分类与勾选状态",

        "ledger.action.copy_markdown": "复制 Markdown",
        "ledger.action.export_csv": "导出 CSV…",
        "ledger.action.export_bundle": "导出报销包…",
        "ledger.action.cancel_export": "取消导出",
        "ledger.action.reveal_finder": "在访达中显示",

        "ledger.export.csv_panel_title": "导出票据报销台账 CSV",
        "ledger.export.csv_default_name": "expense-ledger.csv",
        "ledger.export.bundle_panel_title": "选择标准化报销包导出目录",
        "ledger.export.bundle_prompt": "导出到此目录",
        "ledger.export.progress": "正在导出 %1$lld / %2$lld…",
        "ledger.export.cancelled": "已取消导出。",
        "ledger.export.empty": "请至少勾选一条票据后再导出。",

        "ledger.feedback.copied_markdown": "已复制 Markdown 报销表（共 %lld 项）到剪贴板。",
        "ledger.feedback.exported_csv": "已导出 CSV（共 %1$lld 项）至 %2$@。",
        "ledger.feedback.exported_bundle": "已导出 %1$lld 份标准化附件与 expense-ledger.csv 至 %2$@。",
        "ledger.feedback.exported_bundle_partial": "已导出 %1$lld 份附件（%2$lld 份下载失败）及 expense-ledger.csv 至 %3$@。",
        "ledger.feedback.export_failed": "导出失败：%@",

        "ledger.markdown.total_summary": "**合计（%1$lld 项）：** %2$@",
        "ledger.markdown.no_items": "暂无已选票据。",

        "ledger.empty.all.title": "暂未检测到票据或账单附件",
        "ledger.empty.all.subtitle": "邮件中的 PDF 发票、收据与账单附件会自动汇总到此台账。",
        "ledger.empty.filtered.title": "当前筛选条件下无匹配票据",
        "ledger.empty.filtered.subtitle": "请尝试切换时间周期或报销分类筛选条件。",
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
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
