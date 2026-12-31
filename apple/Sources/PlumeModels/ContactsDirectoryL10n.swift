import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Contacts & VIP Directory and vCard/CSV Portability views.
public enum ContactsDirectoryL10n: Sendable {
    public static let enTable: [String: String] = [
        "contacts.settings.card_title": "Contacts & VIP Directory",
        "contacts.settings.card_subtitle": "Pre-authorize VIP senders, edit saved contacts, and import or export vCard & CSV.",
        "contacts.settings.card_summary": "%1$lld contacts · %2$lld VIP",
        "contacts.settings.open_button": "Manage…",

        "contacts.sheet.title": "Contacts & VIP Directory",
        "contacts.sheet.subtitle": "Manage VIP senders, pinned contacts, and vCard/CSV portability.",
        "contacts.sheet.close": "Done",

        "contacts.search.placeholder": "Search name, email, or domain…",
        "contacts.filter.all": "All (%lld)",
        "contacts.filter.vip": "VIP (%lld)",
        "contacts.filter.pinned": "Pinned (%lld)",
        "contacts.sort.label": "Sort",
        "contacts.sort.frequency": "Most Frequent",
        "contacts.sort.recent": "Most Recent",
        "contacts.sort.name": "Name (A–Z)",

        "contacts.add.toggle": "Add Contact / VIP",
        "contacts.add.email_placeholder": "Email address (e.g. alex@acme.dev)",
        "contacts.add.name_placeholder": "Display name (optional)",
        "contacts.add.vip_toggle": "VIP",
        "contacts.add.pin_toggle": "Pin",
        "contacts.add.save": "Save",
        "contacts.add.update": "Update",
        "contacts.add.cancel": "Cancel",
        "contacts.add.invalid_email": "Enter a valid email address.",

        "contacts.badge.vip": "VIP",
        "contacts.badge.pinned": "Pinned",
        "contacts.source.mailbox": "Inbox",
        "contacts.source.sent": "Sent",
        "contacts.source.pinned": "Pinned",
        "contacts.source.manual": "Manual",
        "contacts.source.vip_only": "VIP List",
        "contacts.meta.interactions_one": "1 message",
        "contacts.meta.interactions_many": "%lld messages",

        "contacts.action.vip_add": "Mark as VIP",
        "contacts.action.vip_remove": "Remove VIP",
        "contacts.action.pin": "Pin contact",
        "contacts.action.unpin": "Unpin contact",
        "contacts.action.edit": "Edit contact",
        "contacts.action.compose": "Compose email",
        "contacts.action.filter_mail": "Filter mail",
        "contacts.action.remove": "Remove contact",

        "contacts.portability.import": "Import…",
        "contacts.portability.import_vcard": "Import vCard (.vcf)…",
        "contacts.portability.import_csv": "Import CSV (.csv)…",
        "contacts.portability.export": "Export",
        "contacts.portability.export_vcard": "Export vCard (.vcf)…",
        "contacts.portability.export_csv": "Export CSV (.csv)…",
        "contacts.portability.import_panel_title": "Import Contacts (.vcf or .csv)",
        "contacts.portability.export_vcard_title": "Export Contacts as vCard",
        "contacts.portability.export_csv_title": "Export Contacts as CSV",
        "contacts.portability.default_vcard_filename": "plume-contacts.vcf",
        "contacts.portability.default_csv_filename": "plume-contacts.csv",
        "contacts.portability.export_empty": "No contacts to export in the current view.",
        "contacts.portability.export_success": "Exported %1$lld contacts to %2$@.",
        "contacts.portability.export_failed": "Export failed: %@",
        "contacts.portability.import_success": "Imported %1$lld new, %2$lld updated (%3$lld skipped).",
        "contacts.portability.import_none": "No valid contacts found (%lld skipped).",
        "contacts.portability.import_failed": "Import failed: %@",

        "contacts.empty.all.title": "No contacts yet",
        "contacts.empty.all.subtitle": "Contacts you email or mark as VIP appear here. Add a VIP ahead of time or import a vCard/CSV file.",
        "contacts.empty.filtered.title": "No matching contacts",
        "contacts.empty.filtered.subtitle": "Try clearing your search query or switching filter tabs.",
        "contacts.feedback.saved": "Saved %@",
        "contacts.feedback.removed": "Removed %@",
    ]

    public static let zhHansTable: [String: String] = [
        "contacts.settings.card_title": "联系人与 VIP 通讯录",
        "contacts.settings.card_subtitle": "提前添加 VIP 发件人、维护常用联系人，并支持 vCard 与 CSV 导入导出。",
        "contacts.settings.card_summary": "%1$lld 位联系人 · %2$lld 位 VIP",
        "contacts.settings.open_button": "管理通讯录…",

        "contacts.sheet.title": "联系人与 VIP 通讯录",
        "contacts.sheet.subtitle": "管理 VIP 发件人、置顶常用联系人，并在不同邮箱应用间迁移通讯录。",
        "contacts.sheet.close": "完成",

        "contacts.search.placeholder": "搜索姓名、邮箱或域名…",
        "contacts.filter.all": "全部 (%lld)",
        "contacts.filter.vip": "VIP (%lld)",
        "contacts.filter.pinned": "已置顶 (%lld)",
        "contacts.sort.label": "排序",
        "contacts.sort.frequency": "按往来频次",
        "contacts.sort.recent": "按最近联系",
        "contacts.sort.name": "按名称排序",

        "contacts.add.toggle": "添加联系人 / VIP",
        "contacts.add.email_placeholder": "邮箱地址（如 alex@acme.dev）",
        "contacts.add.name_placeholder": "显示名称（选填）",
        "contacts.add.vip_toggle": "VIP",
        "contacts.add.pin_toggle": "置顶",
        "contacts.add.save": "保存",
        "contacts.add.update": "更新",
        "contacts.add.cancel": "取消",
        "contacts.add.invalid_email": "请输入有效的邮箱地址。",

        "contacts.badge.vip": "VIP",
        "contacts.badge.pinned": "置顶",
        "contacts.source.mailbox": "来信",
        "contacts.source.sent": "已发送",
        "contacts.source.pinned": "置顶",
        "contacts.source.manual": "手动添加",
        "contacts.source.vip_only": "VIP 名单",
        "contacts.meta.interactions_one": "1 次往来",
        "contacts.meta.interactions_many": "%lld 次往来",

        "contacts.action.vip_add": "设为 VIP",
        "contacts.action.vip_remove": "取消 VIP",
        "contacts.action.pin": "置顶联系人",
        "contacts.action.unpin": "取消置顶",
        "contacts.action.edit": "编辑联系人",
        "contacts.action.compose": "发起写信",
        "contacts.action.filter_mail": "筛选邮件",
        "contacts.action.remove": "删除联系人",

        "contacts.portability.import": "导入…",
        "contacts.portability.import_vcard": "导入 vCard (.vcf)…",
        "contacts.portability.import_csv": "导入 CSV (.csv)…",
        "contacts.portability.export": "导出",
        "contacts.portability.export_vcard": "导出 vCard (.vcf)…",
        "contacts.portability.export_csv": "导出 CSV (.csv)…",
        "contacts.portability.import_panel_title": "导入联系人（.vcf 或 .csv）",
        "contacts.portability.export_vcard_title": "导出联系人（vCard）",
        "contacts.portability.export_csv_title": "导出联系人（CSV）",
        "contacts.portability.default_vcard_filename": "plume-contacts.vcf",
        "contacts.portability.default_csv_filename": "plume-contacts.csv",
        "contacts.portability.export_empty": "当前列表没有可导出的联系人。",
        "contacts.portability.export_success": "已导出 %1$lld 位联系人至 %2$@。",
        "contacts.portability.export_failed": "导出失败：%@",
        "contacts.portability.import_success": "导入完成：新增 %1$lld 位，更新 %2$lld 位（跳过 %3$lld 条无效记录）。",
        "contacts.portability.import_none": "未发现有效联系人（跳过 %lld 条无效记录）。",
        "contacts.portability.import_failed": "导入失败：%@",

        "contacts.empty.all.title": "暂无联系人",
        "contacts.empty.all.subtitle": "你发过邮件或设为 VIP 的联系人会显示在这里，也可以提前添加 VIP 或导入 vCard / CSV 文件。",
        "contacts.empty.filtered.title": "未找到匹配的联系人",
        "contacts.empty.filtered.subtitle": "请尝试清空搜索词或切换筛选分组。",
        "contacts.feedback.saved": "已保存 %@",
        "contacts.feedback.removed": "已移除 %@",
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

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
