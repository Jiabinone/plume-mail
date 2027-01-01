import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Signature Contact Harvester studio and Sender Dossier signature card.
public enum SignatureHarvesterL10n: Sendable {
    public static let enTable: [String: String] = [
        "harvester.entry.button": "Harvest Signatures",
        "harvester.entry.help": "Extract titles, phones, WeChat, and links from email signatures",

        "harvester.sheet.title": "Signature Contact Harvester",
        "harvester.sheet.subtitle": "Local-only structured business card extraction from email signatures.",
        "harvester.sheet.close": "Done",
        "harvester.sheet.deep_scan": "Deep Scan",
        "harvester.sheet.scanning": "Scanning %1$lld/%2$lld…",
        "harvester.sheet.cancel_scan": "Cancel",

        "harvester.kpi.total": "Cards Found",
        "harvester.kpi.phone": "With Phone",
        "harvester.kpi.role": "Title / Org",
        "harvester.kpi.actionable": "New / Enrichable",
        "harvester.kpi.merged": "Merged",

        "harvester.filter.all": "All (%lld)",
        "harvester.filter.has_phone": "Phone (%lld)",
        "harvester.filter.has_role": "Role / Org (%lld)",
        "harvester.filter.new_or_enrichable": "New / Enrich (%lld)",
        "harvester.filter.dismissed": "Dismissed (%lld)",

        "harvester.search.placeholder": "Search name, company, title, phone, or WeChat…",
        "harvester.select.all": "Select All",
        "harvester.select.none": "Clear Selection",
        "harvester.select.count": "%lld selected",

        "harvester.field.title": "Title",
        "harvester.field.company": "Company",
        "harvester.field.phone": "Phone",
        "harvester.field.wechat": "WeChat",
        "harvester.field.location": "Location",
        "harvester.field.social": "Social & Web",
        "harvester.field.source": "From: %@",

        "harvester.badge.new": "New Contact",
        "harvester.badge.enrichable": "Enrichable",
        "harvester.badge.merged": "Merged",
        "harvester.badge.dismissed": "Dismissed",
        "harvester.badge.demo": "Demo",
        "harvester.badge.confidence": "%lld%% match",

        "harvester.action.merge": "Merge to Contacts",
        "harvester.action.merge_selected": "Merge Selected (%lld)",
        "harvester.action.merged": "Merged",
        "harvester.action.copy_vcard": "Copy vCard",
        "harvester.action.copied_vcard": "vCard Copied",
        "harvester.action.copied_value": "Copied %@",
        "harvester.action.export_vcf": "Export .vcf",
        "harvester.action.export_csv": "Export .csv",
        "harvester.action.locate_email": "Open Email",
        "harvester.action.dismiss": "Dismiss",
        "harvester.action.restore": "Restore",

        "harvester.platform.linkedin": "LinkedIn",
        "harvester.platform.github": "GitHub",
        "harvester.platform.twitterX": "X",
        "harvester.platform.website": "Website",

        "harvester.export.vcf_title": "Export Harvested Business Cards (vCard)",
        "harvester.export.csv_title": "Export Harvested Business Cards (CSV)",
        "harvester.export.default_vcf_filename": "plume-signature-cards.vcf",
        "harvester.export.default_csv_filename": "plume-signature-cards.csv",
        "harvester.export.empty": "No business cards available to export.",
        "harvester.export.success": "Exported %1$lld business cards to %2$@.",
        "harvester.export.failed": "Export failed: %@",

        "harvester.feedback.merged_one": "Merged %@ into Contacts.",
        "harvester.feedback.merged_many": "Merged %lld contacts (%lld new, %lld updated).",
        "harvester.feedback.scan_complete": "Deep scan checked %lld messages and found %lld cards.",
        "harvester.feedback.scan_cancelled": "Deep scan stopped.",
        "harvester.feedback.dismissed": "Dismissed %@.",
        "harvester.feedback.restored": "Restored %@.",

        "harvester.empty.title": "No signature cards detected",
        "harvester.empty.subtitle": "Click Deep Scan to inspect message bodies locally and extract titles, phones, WeChat IDs, and links.",
        "harvester.empty.filtered_title": "No matching signature cards",
        "harvester.empty.filtered_subtitle": "Try clearing the search box or switching filter pills.",

        "harvester.dossier.title": "Signature Card",
        "harvester.dossier.copy_phone_help": "Copy phone number",
        "harvester.dossier.copy_wechat_help": "Copy WeChat ID",
        "harvester.dossier.copy_vcard_help": "Copy RFC 6350 vCard to clipboard",
        "harvester.a11y.select_card": "Select business card for %@",
    ]

    public static let zhHansTable: [String: String] = [
        "harvester.entry.button": "名片提取",
        "harvester.entry.help": "从邮件签名档提取职位、手机号、微信号与社交主页",

        "harvester.sheet.title": "邮件签名档名片提取工坊",
        "harvester.sheet.subtitle": "纯本地零上传，智能解析来信签名中的结构化名片信息。",
        "harvester.sheet.close": "完成",
        "harvester.sheet.deep_scan": "扫描正文",
        "harvester.sheet.scanning": "正在扫描 %1$lld/%2$lld…",
        "harvester.sheet.cancel_scan": "停止",

        "harvester.kpi.total": "发现名片",
        "harvester.kpi.phone": "含手机号",
        "harvester.kpi.role": "含职位/公司",
        "harvester.kpi.actionable": "待录入/补全",
        "harvester.kpi.merged": "已合并",

        "harvester.filter.all": "全部 (%lld)",
        "harvester.filter.has_phone": "含电话 (%lld)",
        "harvester.filter.has_role": "含职位 (%lld)",
        "harvester.filter.new_or_enrichable": "新/可补全 (%lld)",
        "harvester.filter.dismissed": "已忽略 (%lld)",

        "harvester.search.placeholder": "搜索姓名、公司、职位、手机号或微信号…",
        "harvester.select.all": "全选",
        "harvester.select.none": "取消全选",
        "harvester.select.count": "已选 %lld 张",

        "harvester.field.title": "职位",
        "harvester.field.company": "公司",
        "harvester.field.phone": "电话",
        "harvester.field.wechat": "微信",
        "harvester.field.location": "地点",
        "harvester.field.social": "社交与主页",
        "harvester.field.source": "来源：%@",

        "harvester.badge.new": "新联系人",
        "harvester.badge.enrichable": "可补全",
        "harvester.badge.merged": "已合并",
        "harvester.badge.dismissed": "已忽略",
        "harvester.badge.demo": "演示",
        "harvester.badge.confidence": "置信度 %lld%%",

        "harvester.action.merge": "合并至通讯录",
        "harvester.action.merge_selected": "批量合并 (%lld)",
        "harvester.action.merged": "已合并",
        "harvester.action.copy_vcard": "复制 vCard",
        "harvester.action.copied_vcard": "已复制 vCard",
        "harvester.action.copied_value": "已复制 %@",
        "harvester.action.export_vcf": "导出 .vcf",
        "harvester.action.export_csv": "导出 .csv",
        "harvester.action.locate_email": "定位原邮件",
        "harvester.action.dismiss": "忽略",
        "harvester.action.restore": "恢复",

        "harvester.platform.linkedin": "LinkedIn",
        "harvester.platform.github": "GitHub",
        "harvester.platform.twitterX": "X",
        "harvester.platform.website": "官网",

        "harvester.export.vcf_title": "导出提取的名片（vCard）",
        "harvester.export.csv_title": "导出提取的名片（CSV）",
        "harvester.export.default_vcf_filename": "plume-signature-cards.vcf",
        "harvester.export.default_csv_filename": "plume-signature-cards.csv",
        "harvester.export.empty": "当前没有可导出的名片。",
        "harvester.export.success": "已导出 %1$lld 张名片至 %2$@。",
        "harvester.export.failed": "导出失败：%@",

        "harvester.feedback.merged_one": "已将 %@ 合并至通讯录。",
        "harvester.feedback.merged_many": "已批量合并 %lld 位联系人（新增 %lld，更新 %lld）。",
        "harvester.feedback.scan_complete": "深度扫描完成：检查 %lld 封邮件，提取 %lld 张名片。",
        "harvester.feedback.scan_cancelled": "已停止扫描正文。",
        "harvester.feedback.dismissed": "已忽略 %@。",
        "harvester.feedback.restored": "已恢复 %@。",

        "harvester.empty.title": "暂未发现签名名片",
        "harvester.empty.subtitle": "点击「扫描正文」纯本地分析近期邮件正文，自动提取职位、电话、微信与主页链接。",
        "harvester.empty.filtered_title": "未找到匹配的名片",
        "harvester.empty.filtered_subtitle": "请尝试清空搜索词或切换上方筛选标签。",

        "harvester.dossier.title": "签名档名片",
        "harvester.dossier.copy_phone_help": "复制电话号码",
        "harvester.dossier.copy_wechat_help": "复制微信号",
        "harvester.dossier.copy_vcard_help": "复制 RFC 6350 vCard 名片",
        "harvester.a11y.select_card": "选择 %@ 的名片",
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
