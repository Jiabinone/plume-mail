import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Privacy & Security Audit Center scorecard and Markdown export.
public enum SecurityAuditL10n: Sendable {
    public static let enTable: [String: String] = [
        "security.audit.section_title": "Inbox Security Audit",
        "security.audit.section_footer": "Checks run on this Mac using cached mail.",
        "security.audit.score_of_100": "%lld / 100",
        "security.audit.high_risk.one": "%lld high-risk email",
        "security.audit.high_risk.many": "%lld high-risk emails",
        "security.audit.scanned_messages": "Scanned %lld recent inbox messages",
        "security.audit.rescan": "Rescan",
        "security.audit.copy_markdown": "Copy Report",
        "security.audit.copied": "Copied",
        "security.audit.loading": "Scanning cached inbox security posture…",
        "security.audit.metric.auth_failures": "Auth Failures",
        "security.audit.metric.spoof_idn": "Spoof / IDN",
        "security.audit.metric.policy_hits": "Policy Hits",
        "security.audit.metric.trackers_blocked": "Trackers Blocked",
        "security.audit.filter.all": "All",
        "security.audit.filter.high": "High",
        "security.audit.filter.medium": "Medium",
        "security.audit.filter.low": "Low",
        "security.audit.severity.high": "High",
        "security.audit.severity.medium": "Medium",
        "security.audit.severity.low": "Low",
        "security.audit.category.dmarc_fail": "DMARC Failed",
        "security.audit.category.spf_fail": "SPF Failed",
        "security.audit.category.dkim_fail": "DKIM Failed",
        "security.audit.category.punycode_homograph": "Punycode / Homograph",
        "security.audit.category.reply_to_mismatch": "Reply-To Mismatch",
        "security.audit.category.domain_blocked": "Blocked Domain",
        "security.audit.category.domain_suspicious": "Suspicious Domain",
        "security.audit.category.high_risk_message": "High-Risk Message",
        "security.audit.action.remediate": "Policy",
        "security.audit.action.trust_domain": "Trust Domain",
        "security.audit.action.mark_suspicious": "Mark Suspicious",
        "security.audit.action.block_domain": "Block Domain",
        "security.audit.action.open_message": "Open",
        "security.audit.action.open_message_help": "Open this message in the main mailbox window",
        "security.audit.empty_title": "Inbox posture looks clean",
        "security.audit.empty_desc": "No authentication failures, Punycode spoofing, or active high-risk findings in the scanned inbox window.",
        "security.audit.filter_empty": "No findings match this severity filter.",
        "security.audit.findings_count": "Findings %lld · Messages identified %lld",
        "security.audit.no_subject": "(No Subject)",
        "security.audit.md.title": "Plume Mail Inbox Security Audit Report",
        "security.audit.md.grade_line": "Grade: **%@** (%lld/100) · Scanned %lld messages",
        "security.audit.md.generated_at": "Generated: %@",
        "security.audit.md.summary_heading": "Summary",
        "security.audit.md.findings_heading": "Findings",
    ]

    public static let zhHansTable: [String: String] = [
        "security.audit.section_title": "收件箱安全体检",
        "security.audit.section_footer": "仅在本机检查已缓存的邮件",
        "security.audit.score_of_100": "%lld / 100",
        "security.audit.high_risk.one": "高危邮件 %lld 封",
        "security.audit.high_risk.many": "高危邮件 %lld 封",
        "security.audit.scanned_messages": "已扫描最近 %lld 封收件箱邮件",
        "security.audit.rescan": "重新扫描",
        "security.audit.copy_markdown": "复制报告",
        "security.audit.copied": "已复制",
        "security.audit.loading": "正在扫描本地收件箱安全状态…",
        "security.audit.metric.auth_failures": "认证失败",
        "security.audit.metric.spoof_idn": "仿冒 / IDN",
        "security.audit.metric.policy_hits": "策略命中",
        "security.audit.metric.trackers_blocked": "已拦截追踪器",
        "security.audit.filter.all": "全部",
        "security.audit.filter.high": "高危",
        "security.audit.filter.medium": "中危",
        "security.audit.filter.low": "低危",
        "security.audit.severity.high": "高危",
        "security.audit.severity.medium": "中危",
        "security.audit.severity.low": "低危",
        "security.audit.category.dmarc_fail": "DMARC 认证失败",
        "security.audit.category.spf_fail": "SPF 认证失败",
        "security.audit.category.dkim_fail": "DKIM 验签失败",
        "security.audit.category.punycode_homograph": "Punycode / 同形字仿冒",
        "security.audit.category.reply_to_mismatch": "Reply-To 域名不一致",
        "security.audit.category.domain_blocked": "已拉黑域名",
        "security.audit.category.domain_suspicious": "可疑域名",
        "security.audit.category.high_risk_message": "高风险邮件",
        "security.audit.action.remediate": "处置",
        "security.audit.action.trust_domain": "信任域名",
        "security.audit.action.mark_suspicious": "标记可疑",
        "security.audit.action.block_domain": "拉黑域名",
        "security.audit.action.open_message": "查看邮件",
        "security.audit.action.open_message_help": "在主窗口中打开此邮件",
        "security.audit.empty_title": "收件箱安全状态良好",
        "security.audit.empty_desc": "在已扫描的收件箱范围内未发现认证失败、Punycode 仿冒或高风险异常。",
        "security.audit.filter_empty": "当前风险等级下暂无告警项。",
        "security.audit.findings_count": "%lld 项风险 · 已识别 %lld 封邮件",
        "security.audit.no_subject": "（无主题）",
        "security.audit.md.title": "Plume Mail 收件箱安全审计报告",
        "security.audit.md.grade_line": "评级：**%@**（%lld/100）· 已扫描 %lld 封邮件",
        "security.audit.md.generated_at": "生成时间：%@",
        "security.audit.md.summary_heading": "安全概览",
        "security.audit.md.findings_heading": "风险明细",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    public static func highRiskMailCount(_ count: Int, localeCode: String) -> String {
        let key = count == 1 ? "security.audit.high_risk.one" : "security.audit.high_risk.many"
        return format(key, localeCode: localeCode, Int64(count))
    }

    public static func severityLabel(_ severity: SecurityAuditSeverity, localeCode: String) -> String {
        string("security.audit.severity.\(severity.rawValue)", localeCode: localeCode)
    }

    public static func categoryLabel(_ category: String, localeCode: String) -> String {
        let key = "security.audit.category.\(category)"
        let localized = string(key, localeCode: localeCode)
        return localized == key ? category : localized
    }
}
