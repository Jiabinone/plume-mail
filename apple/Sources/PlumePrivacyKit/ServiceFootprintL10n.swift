import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Cross-Inbox Registered Service & Email Alias Footprint Atlas.
public enum ServiceFootprintL10n: Sendable {
    public static let enTable: [String: String] = [
        "footprint.settings.card_title": "Service & Alias Footprint Atlas",
        "footprint.settings.card_summary": "%lld services across %lld emails & +tag aliases",
        "footprint.settings.card_subtitle": "Inventory registered accounts, map +tag aliases, and track email migrations when switching addresses or domains.",
        "footprint.settings.progress_pill": "%lld%% audited",
        "footprint.settings.open_button": "Open Atlas",

        "footprint.sheet.title": "Service & Alias Footprint Atlas",
        "footprint.sheet.subtitle": "Offline registration inventory, +tag alias mapping, and migration checklist",
        "footprint.sheet.demo_badge": "Demo Samples",
        "footprint.sheet.close": "Done",

        "footprint.kpi.services": "Services",
        "footprint.kpi.aliases": "Aliases",
        "footprint.kpi.plus_aliases": "%lld +tag",
        "footprint.kpi.security": "2FA / Security",
        "footprint.kpi.action_needed": "To Migrate / Close",
        "footprint.kpi.progress": "Audit progress: %lld / %lld (%lld%%)",

        "footprint.view.by_service": "By Service",
        "footprint.view.by_alias": "By Alias",

        "footprint.category.all": "All Categories",
        "footprint.category.dev_cloud": "Dev & Cloud",
        "footprint.category.ai_tools": "AI Tools",
        "footprint.category.finance_bank": "Finance & Bank",
        "footprint.category.productivity": "Productivity",
        "footprint.category.work_saas": "Work SaaS",
        "footprint.category.shopping_travel": "Shopping & Travel",
        "footprint.category.social_community": "Social & Community",
        "footprint.category.other": "Other",

        "footprint.status.all": "All",
        "footprint.status.unreviewed": "Unreviewed",
        "footprint.status.keep": "Keep",
        "footprint.status.migrate": "Migrate",
        "footprint.status.close": "Close",

        "footprint.search.placeholder": "Search service, domain, alias, or subject…",
        "footprint.search.clear": "Clear search",
        "footprint.filter.plus_only": "Only +tag aliases",

        "footprint.row.emails_count": "%lld emails",
        "footprint.row.security_count": "%lld security",
        "footprint.row.password_reset": "Password Reset",
        "footprint.row.welcome_signal": "Account Setup",
        "footprint.row.no_subject": "(No Subject)",
        "footprint.row.no_alias": "Unknown recipient",
        "footprint.row.copy_alias": "Copy Alias",
        "footprint.row.copied_alias": "Copied",
        "footprint.row.open_email": "Latest Email",

        "footprint.alias.plus_badge": "+%@",
        "footprint.alias.primary_badge": "Direct Address",
        "footprint.alias.service_count": "%lld services",
        "footprint.alias.concentration_risk": "High exposure (%lld+ services)",
        "footprint.alias.pending_actions": "%lld pending migration/closure",
        "footprint.alias.copy_checklist": "Copy Alias Plan",

        "footprint.empty.title": "No registered services detected yet",
        "footprint.empty.desc": "Plume scans cached inbox messages offline for account creation, verification, 2FA, and password reset signals while filtering out marketing newsletters.",
        "footprint.empty.filtered_title": "No matching services or aliases",
        "footprint.empty.filtered_desc": "Adjust your view mode, category, status, or search filter.",

        "footprint.footer.showing": "Showing %lld of %lld services",
        "footprint.footer.showing_aliases": "Showing %lld of %lld aliases",
        "footprint.action.copy_markdown": "Copy Markdown Checklist",
        "footprint.action.export_csv": "Export CSV",
        "footprint.export.csv_title": "Export Service & Alias Footprint Atlas (CSV)",
        "footprint.export.csv_filename": "plume-service-footprint-atlas.csv",

        "footprint.feedback.copied_alias": "Copied alias: %@",
        "footprint.feedback.copied_alias_plan": "Copied migration list for %@ (%lld services)",
        "footprint.feedback.copied_markdown": "Copied Markdown checklist (%lld services)",
        "footprint.feedback.exported_csv": "Exported %lld services to %@",
        "footprint.feedback.export_failed": "Export failed: %@",
        "footprint.feedback.empty_export": "No services available to export in the current view.",

        "footprint.md.title": "Plume Mail Service & Alias Migration Checklist",
        "footprint.md.generated_at": "Generated: %@",
        "footprint.md.summary": "Summary: %lld services · %lld unique emails/aliases (%lld +tag) · %lld keep · %lld migrate · %lld close · %lld unreviewed",
        "footprint.md.empty": "No registered services matched the current filter.",
        "footprint.md.open_link": "Open Latest Email",
        "footprint.md.aliases_label": "Aliases",
        "footprint.md.security_label": "Security signals",
    ]

    public static let zhHansTable: [String: String] = [
        "footprint.settings.card_title": "注册服务与邮箱别名资产盘点台",
        "footprint.settings.card_summary": "已盘点 %lld 个服务 · 关联 %lld 个邮箱及 +tag 别名",
        "footprint.settings.card_subtitle": "离线盘点跨收件箱注册过的网站与 App，理清 +tag 别名暴露面，并在更换主邮箱或域名时逐一追踪换绑进度。",
        "footprint.settings.progress_pill": "已盘点 %lld%%",
        "footprint.settings.open_button": "打开盘点台",

        "footprint.sheet.title": "注册服务与邮箱别名资产盘点台",
        "footprint.sheet.subtitle": "纯本地注册资产盘点、+tag 别名关系图谱与换绑迁移核对表",
        "footprint.sheet.demo_badge": "演示样本",
        "footprint.sheet.close": "完成",

        "footprint.kpi.services": "已发现服务",
        "footprint.kpi.aliases": "暴露邮箱/别名",
        "footprint.kpi.plus_aliases": "%lld 个 +tag",
        "footprint.kpi.security": "含安全/2FA 信号",
        "footprint.kpi.action_needed": "待迁移/注销",
        "footprint.kpi.progress": "盘点进度：%lld / %lld（%lld%%）",

        "footprint.view.by_service": "按服务",
        "footprint.view.by_alias": "按别名",

        "footprint.category.all": "全部分类",
        "footprint.category.dev_cloud": "开发与云服务",
        "footprint.category.ai_tools": "AI 工具",
        "footprint.category.finance_bank": "金融与支付",
        "footprint.category.productivity": "效率协作",
        "footprint.category.work_saas": "企业 SaaS",
        "footprint.category.shopping_travel": "购物与出行",
        "footprint.category.social_community": "社交与社区",
        "footprint.category.other": "其他服务",

        "footprint.status.all": "全部",
        "footprint.status.unreviewed": "待盘点",
        "footprint.status.keep": "保留",
        "footprint.status.migrate": "待迁移",
        "footprint.status.close": "计划注销",

        "footprint.search.placeholder": "搜索服务名、域名、别名或邮件主题…",
        "footprint.search.clear": "清除搜索",
        "footprint.filter.plus_only": "仅看 +tag 别名",

        "footprint.row.emails_count": "%lld 封邮件",
        "footprint.row.security_count": "%lld 次安全信号",
        "footprint.row.password_reset": "含密码重置",
        "footprint.row.welcome_signal": "含开户验证",
        "footprint.row.no_subject": "（无主题）",
        "footprint.row.no_alias": "未记录收件别名",
        "footprint.row.copy_alias": "复制别名",
        "footprint.row.copied_alias": "已复制",
        "footprint.row.open_email": "定位原邮件",

        "footprint.alias.plus_badge": "+%@",
        "footprint.alias.primary_badge": "直连主地址",
        "footprint.alias.service_count": "关联 %lld 个服务",
        "footprint.alias.concentration_risk": "高暴露集中（%lld+ 服务）",
        "footprint.alias.pending_actions": "%lld 项待迁移/注销",
        "footprint.alias.copy_checklist": "复制该别名清单",

        "footprint.empty.title": "暂未检测到注册服务",
        "footprint.empty.desc": "Plume 仅在本地离线扫描注册欢迎、邮箱验证、两步验证与密码重置等强账号信号，自动排除普通周报与营销促销邮件。",
        "footprint.empty.filtered_title": "当前筛选条件下暂无记录",
        "footprint.empty.filtered_desc": "请切换视图、服务分类、迁移状态或清空搜索关键词。",

        "footprint.footer.showing": "显示 %lld / %lld 个服务",
        "footprint.footer.showing_aliases": "显示 %lld / %lld 个别名",
        "footprint.action.copy_markdown": "复制 Markdown 迁移清单",
        "footprint.action.export_csv": "导出 CSV",
        "footprint.export.csv_title": "导出注册服务与别名资产盘点表（CSV）",
        "footprint.export.csv_filename": "plume-注册服务与别名盘点表.csv",

        "footprint.feedback.copied_alias": "已复制别名：%@",
        "footprint.feedback.copied_alias_plan": "已复制 %@ 的迁移清单（共 %lld 个服务）",
        "footprint.feedback.copied_markdown": "已复制 Markdown 迁移清单（共 %lld 个服务）",
        "footprint.feedback.exported_csv": "已导出 %lld 条服务记录至 %@",
        "footprint.feedback.export_failed": "导出失败：%@",
        "footprint.feedback.empty_export": "当前视图无可导出的服务记录。",

        "footprint.md.title": "Plume Mail 注册服务与邮箱别名迁移核对表",
        "footprint.md.generated_at": "生成时间：%@",
        "footprint.md.summary": "概览：%lld 个服务 · %lld 个邮箱/别名（其中 %lld 个 +tag）· 保留 %lld · 待迁移 %lld · 计划注销 %lld · 待盘点 %lld",
        "footprint.md.empty": "当前筛选条件下无匹配的注册服务。",
        "footprint.md.open_link": "定位最新邮件",
        "footprint.md.aliases_label": "绑定别名",
        "footprint.md.security_label": "安全信号",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        if let value = enTable[key] {
            return value
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        return String(format: string(key, localeCode: localeCode), locale: locale, arguments: arguments)
    }
}
