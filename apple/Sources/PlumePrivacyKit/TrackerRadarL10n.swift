import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Tracker Surveillance Radar Studio (`TrackerRadar`).
public enum TrackerRadarL10n: Sendable {
    public static let enTable: [String: String] = [
        "tracker_radar.dashboard.inspect": "Radar Studio",
        "tracker_radar.dashboard.inspect_help": "Open Tracker Surveillance Radar Studio",
        "tracker_radar.dashboard.demo_hint": "Showing sample tracker telemetry in Demo Mode.",

        "tracker_radar.sheet.title": "Tracker Surveillance Radar",
        "tracker_radar.sheet.subtitle": "Local pixel network attribution, exposure grading & one-click domain governance",
        "tracker_radar.sheet.demo_badge": "Demo Telemetry",
        "tracker_radar.sheet.refresh": "Refresh",
        "tracker_radar.sheet.close": "Close",

        "tracker_radar.kpi.blocked": "Trackers Blocked",
        "tracker_radar.kpi.blocked_sub": "%lld msgs with pixels",
        "tracker_radar.kpi.exposure": "Tracked Share",
        "tracker_radar.kpi.exposure_sub": "of %lld scanned",
        "tracker_radar.kpi.grade": "Exposure Grade",
        "tracker_radar.kpi.networks": "Detected Networks",
        "tracker_radar.kpi.networks_sub": "%lld unique hosts",

        "tracker_radar.category.all": "All",
        "tracker_radar.category.esp_delivery": "ESP Delivery",
        "tracker_radar.category.marketing_automation": "Marketing Automation",
        "tracker_radar.category.sales_spy_pixel": "Sales Spy Pixel",
        "tracker_radar.category.analytics_ad": "Analytics & Ad Network",
        "tracker_radar.category.unknown": "Self-Hosted / Unknown",

        "tracker_radar.category_short.esp_delivery": "ESP",
        "tracker_radar.category_short.marketing_automation": "Marketing",
        "tracker_radar.category_short.sales_spy_pixel": "Sales Spy",
        "tracker_radar.category_short.analytics_ad": "Ads & Analytics",
        "tracker_radar.category_short.unknown": "Unknown",

        "tracker_radar.risk.low": "Low Risk",
        "tracker_radar.risk.medium": "Medium Risk",
        "tracker_radar.risk.high": "High Risk",

        "tracker_radar.vendor.unknown": "Self-Hosted / Unknown",

        "tracker_radar.grade.a.title": "Minimal Surveillance",
        "tracker_radar.grade.a.desc": "Few or low-risk delivery trackers detected.",
        "tracker_radar.grade.b.title": "Moderate Exposure",
        "tracker_radar.grade.b.desc": "Routine newsletter and delivery pixels neutralized.",
        "tracker_radar.grade.c.title": "Elevated Tracking",
        "tracker_radar.grade.c.desc": "Significant marketing automation or ad pixels intercepted.",
        "tracker_radar.grade.d.title": "Heavy Surveillance",
        "tracker_radar.grade.d.desc": "High exposure rate or active sales open-tracking pixels.",
        "tracker_radar.grade.f.title": "Aggressive Spying",
        "tracker_radar.grade.f.desc": "Widespread spy pixels and ad retargeting across inbox.",

        "tracker_radar.distribution.title": "Category Breakdown",
        "tracker_radar.distribution.reset_filter": "Clear filter",
        "tracker_radar.view_mode.hosts": "By Host",
        "tracker_radar.view_mode.vendors": "By Vendor",
        "tracker_radar.search.placeholder": "Filter host, vendor, or category…",
        "tracker_radar.search.clear": "Clear search",

        "tracker_radar.row.hits_summary": "%lld hits · %lld msg · %@",
        "tracker_radar.row.vendor_summary": "%lld hosts · %lld hits · %lld msg · %@",
        "tracker_radar.row.policy_inherited": "via %@",
        "tracker_radar.row.policy_inherited_short": "Inherited",

        "tracker_radar.action.block": "Block",
        "tracker_radar.action.suspicious": "Suspicious",
        "tracker_radar.action.trust": "Trust",
        "tracker_radar.action.remove_policy": "Clear Policy",
        "tracker_radar.action.copy_host": "Copy Host",
        "tracker_radar.action.copied": "Copied",
        "tracker_radar.action.copy_markdown": "Copy Markdown",
        "tracker_radar.action.export_csv": "Export CSV",

        "tracker_radar.export.csv_title": "Export Tracker Surveillance Report",
        "tracker_radar.export.csv_filename": "plume-tracker-radar.csv",

        "tracker_radar.feedback.policy_updated": "Policy set to %@ for %@",
        "tracker_radar.feedback.policy_removed": "Removed policy for %@",
        "tracker_radar.feedback.copied_host": "Copied host %@",
        "tracker_radar.feedback.copied_markdown": "Copied Markdown report (%lld hosts)",
        "tracker_radar.feedback.exported_csv": "Exported CSV (%lld hosts) to %@",
        "tracker_radar.feedback.export_failed": "Export failed: %@",
        "tracker_radar.feedback.empty_export": "No tracker hosts in current view to export",

        "tracker_radar.empty.title": "No Tracker Networks Intercepted",
        "tracker_radar.empty.subtitle": "Remote pixel domains blocked while reading or syncing mail will be attributed here locally.",
        "tracker_radar.empty.filtered_title": "No Matching Tracker Hosts",
        "tracker_radar.empty.filtered_subtitle": "Try clearing your search query or switching the category filter.",
        "tracker_radar.empty.reset_filters": "Reset Filters",

        "tracker_radar.md.title": "Plume Mail Tracker Surveillance Radar Report",
        "tracker_radar.md.summary_heading": "Summary",
        "tracker_radar.md.vendors_heading": "Top Attributed Networks",
        "tracker_radar.md.hosts_heading": "Blocked Tracker Hosts",
        "tracker_radar.md.col.host": "Host",
        "tracker_radar.md.col.vendor": "Vendor",
        "tracker_radar.md.col.category": "Category",
        "tracker_radar.md.col.risk": "Risk",
        "tracker_radar.md.col.blocked": "Blocked",
        "tracker_radar.md.col.messages": "Messages",
        "tracker_radar.md.col.share": "Share",
        "tracker_radar.md.col.policy": "Policy",
        "tracker_radar.md.policy_none": "None",
        "tracker_radar.md.no_hosts": "No blocked tracker hosts recorded.",

        "tracker_radar.a11y.close": "Close Tracker Surveillance Radar",
        "tracker_radar.a11y.view_mode": "Leaderboard grouping mode",
        "tracker_radar.a11y.category_filter": "Tracker category filter",
    ]

    public static let zhHansTable: [String: String] = [
        "tracker_radar.dashboard.inspect": "透视工坊",
        "tracker_radar.dashboard.inspect_help": "打开追踪像素网络归因透视工坊",
        "tracker_radar.dashboard.demo_hint": "演示模式下正在展示示例追踪像素遥测数据。",

        "tracker_radar.sheet.title": "追踪像素透视工坊",
        "tracker_radar.sheet.subtitle": "纯本地追踪厂商归因、隐私暴露评级与一键域名策略治理",
        "tracker_radar.sheet.demo_badge": "演示样本",
        "tracker_radar.sheet.refresh": "刷新",
        "tracker_radar.sheet.close": "关闭",

        "tracker_radar.kpi.blocked": "已拦截像素",
        "tracker_radar.kpi.blocked_sub": "涉及 %lld 封邮件",
        "tracker_radar.kpi.exposure": "受追踪占比",
        "tracker_radar.kpi.exposure_sub": "共扫描 %lld 封邮件",
        "tracker_radar.kpi.grade": "隐私暴露评级",
        "tracker_radar.kpi.networks": "识别追踪网络",
        "tracker_radar.kpi.networks_sub": "%lld 个独立域名",

        "tracker_radar.category.all": "全部",
        "tracker_radar.category.esp_delivery": "邮件投递平台",
        "tracker_radar.category.marketing_automation": "营销自动化",
        "tracker_radar.category.sales_spy_pixel": "销售偷窥像素",
        "tracker_radar.category.analytics_ad": "分析与广告网络",
        "tracker_radar.category.unknown": "自建 / 未知追踪",

        "tracker_radar.category_short.esp_delivery": "投递平台",
        "tracker_radar.category_short.marketing_automation": "营销自动化",
        "tracker_radar.category_short.sales_spy_pixel": "销售偷窥",
        "tracker_radar.category_short.analytics_ad": "分析广告",
        "tracker_radar.category_short.unknown": "未知域",

        "tracker_radar.risk.low": "低风险",
        "tracker_radar.risk.medium": "中风险",
        "tracker_radar.risk.high": "高风险",

        "tracker_radar.vendor.unknown": "未知 / 自建追踪域",

        "tracker_radar.grade.a.title": "极低监控暴露",
        "tracker_radar.grade.a.desc": "仅检测到极少量或低风险的投递基础设施追踪。",
        "tracker_radar.grade.b.title": "轻度追踪暴露",
        "tracker_radar.grade.b.desc": "主要拦截常规简报与投递平台开信像素。",
        "tracker_radar.grade.c.title": "中度追踪风险",
        "tracker_radar.grade.c.desc": "拦截到较多营销自动化或广告分析网络像素。",
        "tracker_radar.grade.d.title": "高频监控暴露",
        "tracker_radar.grade.d.desc": "受追踪邮件占比较高，或存在活跃销售偷窥像素。",
        "tracker_radar.grade.f.title": "重度隐私刺探",
        "tracker_radar.grade.f.desc": "收件箱内广泛存在销售偷窥像素与广告再营销追踪。",

        "tracker_radar.distribution.title": "追踪网络分类占比",
        "tracker_radar.distribution.reset_filter": "清除筛选",
        "tracker_radar.view_mode.hosts": "按域名",
        "tracker_radar.view_mode.vendors": "按厂商",
        "tracker_radar.search.placeholder": "搜索域名、追踪厂商或分类…",
        "tracker_radar.search.clear": "清除搜索",

        "tracker_radar.row.hits_summary": "拦截 %lld 次 · %lld 封 · %@",
        "tracker_radar.row.vendor_summary": "%lld 个域名 · 拦截 %lld 次 · %lld 封 · %@",
        "tracker_radar.row.policy_inherited": "继承自 %@",
        "tracker_radar.row.policy_inherited_short": "继承策略",

        "tracker_radar.action.block": "拦截",
        "tracker_radar.action.suspicious": "可疑",
        "tracker_radar.action.trust": "信任",
        "tracker_radar.action.remove_policy": "移除策略",
        "tracker_radar.action.copy_host": "复制域名",
        "tracker_radar.action.copied": "已复制",
        "tracker_radar.action.copy_markdown": "复制 Markdown 报告",
        "tracker_radar.action.export_csv": "导出 CSV",

        "tracker_radar.export.csv_title": "导出追踪像素透视审计报告",
        "tracker_radar.export.csv_filename": "plume-tracker-radar.csv",

        "tracker_radar.feedback.policy_updated": "已将 %@ 设为「%@」",
        "tracker_radar.feedback.policy_removed": "已移除 %@ 的域名策略",
        "tracker_radar.feedback.copied_host": "已复制域名 %@",
        "tracker_radar.feedback.copied_markdown": "已复制 Markdown 报告（共 %lld 个域名）",
        "tracker_radar.feedback.exported_csv": "已导出 CSV（%lld 个域名）至 %@",
        "tracker_radar.feedback.export_failed": "导出失败：%@",
        "tracker_radar.feedback.empty_export": "当前筛选结果为空，无法导出",

        "tracker_radar.empty.title": "暂未拦截到追踪像素网络",
        "tracker_radar.empty.subtitle": "在本地读取或同步邮件时拦截到的远程追踪域名将自动归因并展示于此。",
        "tracker_radar.empty.filtered_title": "没有匹配的追踪域名",
        "tracker_radar.empty.filtered_subtitle": "请尝试清空搜索关键词或切换厂商分类筛选。",
        "tracker_radar.empty.reset_filters": "重置筛选",

        "tracker_radar.md.title": "Plume Mail 追踪像素网络归因审计报告",
        "tracker_radar.md.summary_heading": "暴露概览",
        "tracker_radar.md.vendors_heading": "高频追踪厂商排行",
        "tracker_radar.md.hosts_heading": "拦截追踪域名明细",
        "tracker_radar.md.col.host": "域名",
        "tracker_radar.md.col.vendor": "归因厂商",
        "tracker_radar.md.col.category": "分类",
        "tracker_radar.md.col.risk": "风险",
        "tracker_radar.md.col.blocked": "拦截次数",
        "tracker_radar.md.col.messages": "涉及邮件",
        "tracker_radar.md.col.share": "占比",
        "tracker_radar.md.col.policy": "当前策略",
        "tracker_radar.md.policy_none": "未配置",
        "tracker_radar.md.no_hosts": "暂无已拦截的追踪域名记录。",

        "tracker_radar.a11y.close": "关闭追踪像素透视工坊",
        "tracker_radar.a11y.view_mode": "排行榜聚合视角",
        "tracker_radar.a11y.category_filter": "追踪厂商分类筛选",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
