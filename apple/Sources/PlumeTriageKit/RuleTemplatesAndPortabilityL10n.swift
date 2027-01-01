import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Smart Mail Rules Templates Gallery and JSON Import/Export portability.
public enum RuleTemplatesAndPortabilityL10n: Sendable {
    public static let enTable: [String: String] = [
        "rules.list.loading": "Loading rules…",
        "rules.empty.shortcut_invoice": "Star Invoices",
        "rules.empty.shortcut_promotions": "Archive Promos",
        "rules.gallery.section": "Rule Templates",
        "rules.gallery.subtitle": "Add a template or customize it first.",
        "rules.gallery.toggle_expand": "Show",
        "rules.gallery.toggle_collapse": "Hide",
        "rules.gallery.add": "Add",
        "rules.gallery.added": "Added",
        "rules.gallery.customize": "Customize",
        "rules.gallery.template_added_status": "Added template \"%@\"",
        "rules.gallery.template_already_added": "Template \"%@\" is already in your rules.",

        "rules.tpl.invoices.title": "Star Invoices & Receipts",
        "rules.tpl.invoices.subtitle": "Star emails matching Invoice, Receipt, or 发票 and mark Primary.",
        "rules.tpl.code_ci.title": "Quiet Code & CI Alerts",
        "rules.tpl.code_ci.subtitle": "Mark GitHub, GitLab, and [CI] notifications as read and archive.",
        "rules.tpl.shipping.title": "Star Shipping & Travel",
        "rules.tpl.shipping.subtitle": "Highlight tracking, shipment, flight, and delivery updates.",
        "rules.tpl.promotions.title": "Auto-Archive Promotions",
        "rules.tpl.promotions.subtitle": "Quietly mark promotional emails with unsubscribe links read and archive.",
        "rules.tpl.newsletters.title": "Organize Newsletters",
        "rules.tpl.newsletters.subtitle": "Tag newsletters & weekly digests cleanly and mark them read.",
        "rules.tpl.meetings.title": "Star Meeting Invites",
        "rules.tpl.meetings.subtitle": "Star calendar invitations and flag them as Needs Reply.",

        "rules.portability.import_button": "Import JSON",
        "rules.portability.export_button": "Export JSON",
        "rules.portability.export_panel_title": "Export Mail Rules",
        "rules.portability.export_default_filename": "plume-mail-rules.json",
        "rules.portability.import_panel_title": "Import Mail Rules JSON",
        "rules.portability.export_empty": "No rules to export yet.",
        "rules.portability.export_success": "Exported %lld mail rules to %@.",
        "rules.portability.export_failed": "Failed to export rules: %@",
        "rules.portability.import_read_failed": "Failed to read rules file: %@",
        "rules.portability.error.invalid_json": "The selected file is not a valid Plume Mail rules JSON bundle.",
        "rules.portability.error.unsupported_version": "Unsupported rules bundle schema version (%lld).",

        "rules.import_preview.title": "Import Rules Preview",
        "rules.import_preview.subtitle": "Schema v%lld · Review rules before adding them to your local rule list.",
        "rules.import_preview.stat_new": "New to import",
        "rules.import_preview.stat_duplicate": "Duplicates skipped",
        "rules.import_preview.stat_invalid": "Invalid skipped",
        "rules.import_preview.empty_title": "No New Rules to Import",
        "rules.import_preview.empty_desc": "All valid rules in this file already exist in your rule list.",
        "rules.import_preview.match_all": "Match ALL",
        "rules.import_preview.match_any": "Match ANY",
        "rules.import_preview.confirm": "Import %lld Rules",
        "rules.import_preview.importing": "Importing…",
        "rules.portability.import_success": "Imported %lld new mail rules.",
        "rules.portability.import_partial": "Imported %1$lld rules (%2$lld failed to save).",
        "rules.portability.import_none": "No new rules were imported.",
    ]

    public static let zhHansTable: [String: String] = [
        "rules.list.loading": "正在加载规则…",
        "rules.empty.shortcut_invoice": "发票加星",
        "rules.empty.shortcut_promotions": "归档推广",
        "rules.gallery.section": "规则模板",
        "rules.gallery.subtitle": "可直接添加或先自定义",
        "rules.gallery.toggle_expand": "展开",
        "rules.gallery.toggle_collapse": "收起",
        "rules.gallery.add": "添加",
        "rules.gallery.added": "已添加",
        "rules.gallery.customize": "自定义",
        "rules.gallery.template_added_status": "已添加规则模板「%@」",
        "rules.gallery.template_already_added": "规则模板「%@」已存在，无需重复添加。",

        "rules.tpl.invoices.title": "发票与账单加星",
        "rules.tpl.invoices.subtitle": "将含 Invoice、Receipt 或「发票」的邮件标星并归为重要。",
        "rules.tpl.code_ci.title": "代码与 CI 通知静默归档",
        "rules.tpl.code_ci.subtitle": "将 GitHub、GitLab 及 [CI] 通知自动标为已读并归档。",
        "rules.tpl.shipping.title": "快递与行程提醒加星",
        "rules.tpl.shipping.subtitle": "高亮物流单号、发货、航班与快递提醒并归为动态更新。",
        "rules.tpl.promotions.title": "促销推广自动归档",
        "rules.tpl.promotions.subtitle": "将带退订链接的推广促销邮件自动标为已读并归档。",
        "rules.tpl.newsletters.title": "新闻简报归类整理",
        "rules.tpl.newsletters.subtitle": "将 Newsletter、周刊与简报自动归入订阅分类并标为已读。",
        "rules.tpl.meetings.title": "重要会议邀请加星",
        "rules.tpl.meetings.subtitle": "将日历与会议邀请自动标星并标记为待回复。",

        "rules.portability.import_button": "导入",
        "rules.portability.export_button": "导出",
        "rules.portability.export_panel_title": "导出邮件规则",
        "rules.portability.export_default_filename": "plume-mail-rules.json",
        "rules.portability.import_panel_title": "导入邮件规则 JSON",
        "rules.portability.export_empty": "当前没有可导出的规则。",
        "rules.portability.export_success": "已导出 %lld 条邮件规则至 %@。",
        "rules.portability.export_failed": "导出规则失败：%@",
        "rules.portability.import_read_failed": "读取规则文件失败：%@",
        "rules.portability.error.invalid_json": "所选文件不是有效的 Plume Mail 规则 JSON 文件。",
        "rules.portability.error.unsupported_version": "不支持的规则包格式版本（schema_version: %lld）。",

        "rules.import_preview.title": "导入规则预检",
        "rules.import_preview.subtitle": "格式版本 v%lld · 请确认即将添加到本地规则列表的条目。",
        "rules.import_preview.stat_new": "待新增",
        "rules.import_preview.stat_duplicate": "重复跳过",
        "rules.import_preview.stat_invalid": "无效跳过",
        "rules.import_preview.empty_title": "没有可导入的新规则",
        "rules.import_preview.empty_desc": "该文件中的有效规则已全部存在于本地规则列表中。",
        "rules.import_preview.match_all": "满足全部条件",
        "rules.import_preview.match_any": "满足任一条件",
        "rules.import_preview.confirm": "确认导入 %lld 条规则",
        "rules.import_preview.importing": "导入中…",
        "rules.portability.import_success": "已成功导入 %lld 条新规则。",
        "rules.portability.import_partial": "已导入 %1$lld 条规则（%2$lld 条保存失败）。",
        "rules.portability.import_none": "未导入任何新规则。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
