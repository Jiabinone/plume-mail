import Foundation
import PlumeModels

public enum ComposeTableStudioL10n: Sendable {
    public static let enTable: [String: String] = [
        "table_studio.toolbar.button": "Table",
        "table_studio.toolbar.help": "Open Compose Table Studio to paste or build a table",

        "table_studio.title": "Table Studio",
        "table_studio.subtitle": "Paste from Excel, Sheets, CSV, or build a clean email table",
        "table_studio.dimensions_fmt": "%lld × %lld",

        "table_studio.action.templates": "Templates",
        "table_studio.action.demo_sample": "Demo Sample",
        "table_studio.action.paste_box": "Paste Data",
        "table_studio.action.reset": "Reset",
        "table_studio.action.paste_clipboard": "Paste Clipboard",
        "table_studio.action.apply_paste": "Apply to Grid",
        "table_studio.action.add_row": "Add Row",
        "table_studio.action.add_column": "Add Column",
        "table_studio.action.auto_align": "Auto-Align Numbers",
        "table_studio.action.copy_markdown": "Copy Markdown",
        "table_studio.action.copy_html": "Copy HTML",
        "table_studio.action.copied": "Copied",
        "table_studio.action.cancel": "Cancel",
        "table_studio.action.insert": "Insert into Compose",

        "table_studio.toggle.header_row": "Header Row",
        "table_studio.toggle.totals_row": "Totals Row",

        "table_studio.template.project_status": "Project Status",
        "table_studio.template.budget_pricing": "Budget & Pricing",
        "table_studio.template.meeting_agenda": "Meeting Agenda",
        "table_studio.template.schedule": "Schedule",

        "table_studio.format.auto": "Auto",
        "table_studio.format.tsv": "TSV",
        "table_studio.format.csv": "CSV",
        "table_studio.format.markdown": "Markdown",
        "table_studio.paste.prompt": "Paste rows copied from Excel, Numbers, Google Sheets, CSV, or Markdown",
        "table_studio.paste.detected_fmt": "Detected: %@",
        "table_studio.paste.placeholder": "Item\tQty\tUnit Price\nDesign Review\t4\t$250.00",

        "table_studio.grid.column_placeholder_fmt": "Column %lld",
        "table_studio.grid.cell_placeholder": "—",
        "table_studio.grid.align_help": "Cycle column alignment (Left / Center / Right)",
        "table_studio.grid.sort_asc_help": "Sort column ascending",
        "table_studio.grid.sort_desc_help": "Sort column descending",
        "table_studio.grid.delete_col_help": "Remove column",
        "table_studio.grid.delete_row_help": "Remove row",
        "table_studio.grid.totals_label": "Total",

        "table_studio.alignment.left": "Left",
        "table_studio.alignment.center": "Center",
        "table_studio.alignment.right": "Right",

        "table_studio.preview.title": "Live Output",
        "table_studio.preview.rendered": "Rendered",
        "table_studio.preview.markdown": "Markdown",
        "table_studio.preview.html": "HTML",
        "table_studio.preview.theme_light": "Light Preview",
        "table_studio.preview.theme_dark": "Dark Preview",
        "table_studio.preview.empty": "Add a column or paste spreadsheet rows to preview your table.",
    ]

    public static let zhHansTable: [String: String] = [
        "table_studio.toolbar.button": "表格",
        "table_studio.toolbar.help": "打开写信表格工坊，粘贴电子表格或创建结构化表格",

        "table_studio.title": "写信表格工坊",
        "table_studio.subtitle": "支持从 Excel、Numbers、Google Sheets、CSV 或 Markdown 粘贴转换",
        "table_studio.dimensions_fmt": "%lld × %lld",

        "table_studio.action.templates": "模板",
        "table_studio.action.demo_sample": "演示数据",
        "table_studio.action.paste_box": "粘贴数据",
        "table_studio.action.reset": "重置",
        "table_studio.action.paste_clipboard": "读取剪贴板",
        "table_studio.action.apply_paste": "应用到表格",
        "table_studio.action.add_row": "添加行",
        "table_studio.action.add_column": "添加列",
        "table_studio.action.auto_align": "数字自动右对齐",
        "table_studio.action.copy_markdown": "复制 Markdown",
        "table_studio.action.copy_html": "复制 HTML",
        "table_studio.action.copied": "已复制",
        "table_studio.action.cancel": "取消",
        "table_studio.action.insert": "插入到正文",

        "table_studio.toggle.header_row": "表头行",
        "table_studio.toggle.totals_row": "合计行",

        "table_studio.template.project_status": "项目进度",
        "table_studio.template.budget_pricing": "预算与报价",
        "table_studio.template.meeting_agenda": "会议议程",
        "table_studio.template.schedule": "日程安排",

        "table_studio.format.auto": "自动识别",
        "table_studio.format.tsv": "TSV",
        "table_studio.format.csv": "CSV",
        "table_studio.format.markdown": "Markdown",
        "table_studio.paste.prompt": "粘贴来自 Excel、Numbers、Google Sheets、CSV 或 Markdown 的表格内容",
        "table_studio.paste.detected_fmt": "识别格式：%@",
        "table_studio.paste.placeholder": "项目\t数量\t单价\n设计评审\t4\t¥1,800.00",

        "table_studio.grid.column_placeholder_fmt": "列 %lld",
        "table_studio.grid.cell_placeholder": "—",
        "table_studio.grid.align_help": "切换列对齐方式（左对齐 / 居中 / 右对齐）",
        "table_studio.grid.sort_asc_help": "按此列升序排列",
        "table_studio.grid.sort_desc_help": "按此列降序排列",
        "table_studio.grid.delete_col_help": "删除此列",
        "table_studio.grid.delete_row_help": "删除此行",
        "table_studio.grid.totals_label": "合计",

        "table_studio.alignment.left": "左对齐",
        "table_studio.alignment.center": "居中",
        "table_studio.alignment.right": "右对齐",

        "table_studio.preview.title": "实时输出",
        "table_studio.preview.rendered": "渲染预览",
        "table_studio.preview.markdown": "Markdown",
        "table_studio.preview.html": "HTML",
        "table_studio.preview.theme_light": "浅色预览",
        "table_studio.preview.theme_dark": "深色预览",
        "table_studio.preview.empty": "添加列或粘贴电子表格数据后即可实时预览效果。",
    ]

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
        let template = string(key, localeCode: localeCode)
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: template, locale: Locale(identifier: localeId), arguments: args)
    }
}
