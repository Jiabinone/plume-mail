import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the AI Security & BEC/Phishing Forensic Explainer Studio.
public enum AiSecurityForensicL10n: Sendable {
    public static let enTable: [String: String] = [
        "ai_sec.trigger.banner_pill": "AI Forensic Audit",
        "ai_sec.trigger.banner_pill_help": "Open AI Security Forensic Explainer to dissect phishing tactics and verify safely",
        "ai_sec.trigger.popover_title": "AI Forensic Audit",
        "ai_sec.trigger.popover_subtitle": "Decode intent, translate lures & verify safely",
        "ai_sec.trigger.popover_help": "Analyze social engineering tactics, translate suspicious phrases, and generate out-of-band check scripts",

        "ai_sec.sheet.title": "AI Security Forensic Studio",
        "ai_sec.sheet.close": "Close",
        "ai_sec.sheet.refresh": "Re-analyze",
        "ai_sec.sheet.refresh_help": "Bypass cache and run a fresh AI forensic audit",

        "ai_sec.badge.live": "Live AI",
        "ai_sec.badge.demo": "Demo Forensic",
        "ai_sec.badge.cached": "Cached",
        "ai_sec.badge.ai_off": "Local Baseline",
        "ai_sec.badge.lang_detected": "Source: %@",

        "ai_sec.loading.title": "Running AI Forensic Dissection…",
        "ai_sec.loading.subtitle": "Inspecting authentication headers, link targets, and cross-language persuasion cues",

        "ai_sec.error.title": "AI Forensic Audit Unavailable",
        "ai_sec.error.generic": "AI analysis failed: %@",
        "ai_sec.error.retry": "Retry AI Audit",

        "ai_sec.ai_off.title": "AI Forensic Engine Disabled — Showing Local Signal Baseline",
        "ai_sec.ai_off.body": "Enable AI in Settings to dissect foreign-language persuasion tactics and generate tailored out-of-band scripts.",
        "ai_sec.ai_off.open_settings": "Open AI Settings",

        "ai_sec.verdict.safe": "Verified Low Risk",
        "ai_sec.verdict.caution": "Caution Advised",
        "ai_sec.verdict.likely_phishing": "Likely Phishing",
        "ai_sec.verdict.high_risk_bec": "High-Risk BEC / Fraud",
        "ai_sec.score.label": "Risk Score",
        "ai_sec.score.of_100": "%lld / 100",

        "ai_sec.tactic.authority_impersonation": "Authority Impersonation",
        "ai_sec.tactic.artificial_urgency": "Artificial Urgency",
        "ai_sec.tactic.link_spoofing": "Link Spoofing",
        "ai_sec.tactic.payment_redirect": "Payment Redirect",
        "ai_sec.tactic.credential_harvest": "Credential Harvesting",
        "ai_sec.tactic.attachment_lure": "Attachment Lure",
        "ai_sec.tactic.domain_lookalike": "Lookalike Domain",

        "ai_sec.section.evidence": "Manipulative Phrases & Cross-Language Translation",
        "ai_sec.section.evidence_empty": "No manipulative phishing or BEC pressure phrases were flagged in this message.",
        "ai_sec.evidence.original": "Quoted Original",
        "ai_sec.evidence.translated": "Plain-Language Meaning",

        "ai_sec.section.technical": "Technical Signals in Plain Language",
        "ai_sec.section.technical_empty": "No anomalous header, authentication, or link-mismatch signals were recorded.",

        "ai_sec.section.checklist": "Safe Verification Checklist",
        "ai_sec.section.oob_script": "Out-of-Band Verification Script (Do Not Reply to Email)",

        "ai_sec.severity.high": "High Risk",
        "ai_sec.severity.caution": "Caution",
        "ai_sec.severity.none": "Normal",

        "ai_sec.action.copy_script": "Copy Check Script",
        "ai_sec.action.copied_script": "Out-of-band check script copied",
        "ai_sec.action.copy_markdown": "Copy Markdown Report",
        "ai_sec.action.copied_markdown": "Forensic Markdown report copied",
        "ai_sec.action.trust": "Trust Domain",
        "ai_sec.action.suspicious": "Mark Suspicious",
        "ai_sec.action.block": "Block Domain",

        "ai_sec.toast.policy_applied": "Applied \"%@\" policy to %@",
        "ai_sec.footer.domain_label": "Domain %@:",
        "ai_sec.footer.safety_note": "Forensic audit runs without loading remote pixels or opening links.",
        "ai_sec.a11y.close": "Close AI Security Forensic Studio",

        "ai_sec.md.title": "Plume Mail AI Security Forensic Report",
        "ai_sec.md.verdict": "Verdict",
        "ai_sec.md.risk_score": "Risk Score",
        "ai_sec.md.sender": "Sender",
        "ai_sec.md.subject": "Subject",
        "ai_sec.md.summary": "Executive Summary",
        "ai_sec.md.evidence": "Manipulative Phrases & Translation",
        "ai_sec.md.technical": "Technical Signals",
        "ai_sec.md.checklist": "Safe Verification Checklist",
        "ai_sec.md.oob_script": "Out-of-Band Verification Script",
    ]

    public static let zhHansTable: [String: String] = [
        "ai_sec.trigger.banner_pill": "AI 鉴证拆解",
        "ai_sec.trigger.banner_pill_help": "打开 AI 安全鉴证官，跨语言拆解钓鱼套路并生成安全核验步骤",
        "ai_sec.trigger.popover_title": "AI 鉴证拆解",
        "ai_sec.trigger.popover_subtitle": "拆解欺诈意图、翻译话术并生成核验脚本",
        "ai_sec.trigger.popover_help": "深度剖析社工话术、翻译可疑外文原句并生成安全带外核验脚本",

        "ai_sec.sheet.title": "AI 邮件安全鉴证工作室",
        "ai_sec.sheet.close": "关闭",
        "ai_sec.sheet.refresh": "重新鉴证",
        "ai_sec.sheet.refresh_help": "跳过缓存，立即调用 AI 重新进行安全鉴证拆解",

        "ai_sec.badge.live": "AI 实时鉴证",
        "ai_sec.badge.demo": "演示鉴证",
        "ai_sec.badge.cached": "已缓存",
        "ai_sec.badge.ai_off": "本地信号基线",
        "ai_sec.badge.lang_detected": "原文语种：%@",

        "ai_sec.loading.title": "正在进行 AI 安全鉴证拆解…",
        "ai_sec.loading.subtitle": "正在关联认证信头、隐藏跳转链接与跨语言社工诱导话术",

        "ai_sec.error.title": "AI 鉴证请求失败",
        "ai_sec.error.generic": "AI 鉴证失败：%@",
        "ai_sec.error.retry": "重试 AI 鉴证",

        "ai_sec.ai_off.title": "未开启 AI 引擎 — 当前展示本地技术信号人话基线",
        "ai_sec.ai_off.body": "前往「设置 → AI」启用后，可自动翻译外文诱导原句、拆解社工手法并生成带外核验脚本。",
        "ai_sec.ai_off.open_settings": "打开 AI 设置",

        "ai_sec.verdict.safe": "低风险 · 验证通过",
        "ai_sec.verdict.caution": "建议核验",
        "ai_sec.verdict.likely_phishing": "高度疑似钓鱼",
        "ai_sec.verdict.high_risk_bec": "高危商业欺诈 / BEC",
        "ai_sec.score.label": "风险评分",
        "ai_sec.score.of_100": "%lld / 100",

        "ai_sec.tactic.authority_impersonation": "权威机构/高管冒充",
        "ai_sec.tactic.artificial_urgency": "制造紧迫恐慌",
        "ai_sec.tactic.link_spoofing": "链接文字伪装",
        "ai_sec.tactic.payment_redirect": "收款账户篡改",
        "ai_sec.tactic.credential_harvest": "诱导盗取凭证",
        "ai_sec.tactic.attachment_lure": "高危附件诱饵",
        "ai_sec.tactic.domain_lookalike": "形似/编码域名仿冒",

        "ai_sec.section.evidence": "诱导话术原句拆解与跨语言翻译",
        "ai_sec.section.evidence_empty": "当前邮件正文中未识别出明显的钓鱼或商业欺诈诱导话术。",
        "ai_sec.evidence.original": "原文摘录",
        "ai_sec.evidence.translated": "中文人话译意",

        "ai_sec.section.technical": "技术风险信号人话解读",
        "ai_sec.section.technical_empty": "未检测到异常发件认证、域名仿冒或隐藏跳转链接。",

        "ai_sec.section.checklist": "安全核验行动清单",
        "ai_sec.section.oob_script": "带外核验话术模板（切勿直接回复此邮件）",

        "ai_sec.severity.high": "高危",
        "ai_sec.severity.caution": "警示",
        "ai_sec.severity.none": "正常",

        "ai_sec.action.copy_script": "复制核验话术",
        "ai_sec.action.copied_script": "已复制带外核验话术",
        "ai_sec.action.copy_markdown": "复制 Markdown 报告",
        "ai_sec.action.copied_markdown": "已复制鉴证报告（Markdown）",
        "ai_sec.action.trust": "信任域名",
        "ai_sec.action.suspicious": "标记可疑",
        "ai_sec.action.block": "拉黑拦截",

        "ai_sec.toast.policy_applied": "已将 %2$@ 设为「%1$@」",
        "ai_sec.footer.domain_label": "域名 %@：",
        "ai_sec.footer.safety_note": "鉴证全程在本地安全沙箱完成，不会加载远程像素或打开可疑链接。",
        "ai_sec.a11y.close": "关闭 AI 邮件安全鉴证工作室",

        "ai_sec.md.title": "Plume Mail AI 邮件安全鉴证报告",
        "ai_sec.md.verdict": "鉴证结论",
        "ai_sec.md.risk_score": "风险评分",
        "ai_sec.md.sender": "发件人",
        "ai_sec.md.subject": "邮件主题",
        "ai_sec.md.summary": "核心结论摘要",
        "ai_sec.md.evidence": "诱导话术与跨语言译文",
        "ai_sec.md.technical": "技术信号人话解读",
        "ai_sec.md.checklist": "安全核验清单",
        "ai_sec.md.oob_script": "带外核验脚本",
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
