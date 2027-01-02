import Foundation
import PlumeModels

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Attachment Safety AI Bilingual Forensics & Cross-Language Sender Verification Studio.
public enum AttachmentSafetyAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "safety_ai.verdict.verified_clean": "Verified Clean",
        "safety_ai.verdict.likely_false_positive": "Likely False Positive",
        "safety_ai.verdict.verify_out_of_band": "Verify Out-of-Band",
        "safety_ai.verdict.likely_malicious_lure": "Likely Malicious Lure",

        "safety_ai.tone.polite_partner": "Polite Partner",
        "safety_ai.tone.polite_partner.desc": "Warm, non-accusatory wording for trusted contacts",
        "safety_ai.tone.firm_security": "Firm Security",
        "safety_ai.tone.firm_security.desc": "Clear policy pushback requiring clean PDF / verification",

        "safety_ai.tab.forensics": "Threat Forensics",
        "safety_ai.tab.verification": "Sender Verification",
        "safety_ai.tab.escalation": "IT Escalation",

        "safety_ai.drawer.title": "AI Safety Forensics & Verification",
        "safety_ai.drawer.badge_live": "Live AI",
        "safety_ai.drawer.badge_demo": "Demo",
        "safety_ai.drawer.badge_local": "Local Heuristic",
        "safety_ai.drawer.cta_high_risk": "AI Security Forensics & Verification",
        "safety_ai.drawer.cta_caution": "AI Risk Assessment & Safe Handling",
        "safety_ai.drawer.cta_safe": "AI Supply-Chain Compliance Review",
        "safety_ai.drawer.cta_hint_risk": "Correlate sender context, attack vectors, macOS steps, and native verification draft",
        "safety_ai.drawer.cta_hint_safe": "Run lightweight sender & format supply-chain verification",
        "safety_ai.drawer.analyzing": "Correlating offline signals, sender context, and macOS safe-handling guidance…",
        "safety_ai.drawer.confidence": "%lld%% confidence",
        "safety_ai.drawer.top_steps": "Top macOS Handling Steps",
        "safety_ai.drawer.open_studio": "Open Bilingual Forensics & Verification Studio",
        "safety_ai.drawer.verify_sender": "Verify Sender",
        "safety_ai.drawer.rerun": "Re-analyze",
        "safety_ai.drawer.retry": "Retry",
        "safety_ai.drawer.error_prefix": "Forensics unavailable: %@",

        "safety_ai.studio.title": "Bilingual Safety Forensics & Sender Verification Studio",
        "safety_ai.studio.subtitle": "Contextual threat judgment, macOS handling checklist & cross-language outreach",
        "safety_ai.studio.close": "Close",
        "safety_ai.studio.ai_off_banner": "Cloud AI is disabled — showing deterministic local forensic heuristics. Enable Cloud AI in Settings for live contextual analysis.",
        "safety_ai.studio.open_ai_settings": "Open AI Settings…",
        "safety_ai.studio.loading": "Running contextual threat forensics & drafting cross-language verification…",

        "safety_ai.forensics.summary_heading": "Contextual Verdict & Plain-Language Summary",
        "safety_ai.forensics.offline_signals": "Offline Analyzer Indicators",
        "safety_ai.forensics.offline_clean": "No suspicious extension, BiDi override, or MIME mismatch indicators detected.",
        "safety_ai.forensics.vectors_heading": "Attack Vector Breakdown",
        "safety_ai.forensics.vectors_empty": "No active attack vectors identified from current file metadata.",
        "safety_ai.forensics.checklist_heading": "macOS Safe Handling Checklist",
        "safety_ai.forensics.checklist_progress": "%lld/%lld completed",
        "safety_ai.forensics.recommended_badge": "Recommended",
        "safety_ai.forensics.reset_checks": "Reset",

        "safety_ai.verify.target_language": "Sender Language",
        "safety_ai.verify.tone_label": "Verification Tone",
        "safety_ai.verify.regenerate": "Regenerate Draft",
        "safety_ai.verify.regenerating": "Updating cross-language draft…",
        "safety_ai.verify.recipient_label": "Recipient",
        "safety_ai.verify.subject_label": "Verification Subject",
        "safety_ai.verify.target_draft_heading": "Target Language Reply (%@)",
        "safety_ai.verify.back_translation_heading": "Native Back-Translation Check (%@)",
        "safety_ai.verify.back_translation_hint": "Verify exact tone and meaning before sending",
        "safety_ai.verify.copy_reply": "Copy Verification Reply",
        "safety_ai.verify.open_compose": "Open Reply in Compose Window",
        "safety_ai.verify.copied_feedback": "Verification reply copied to clipboard",
        "safety_ai.verify.compose_toast": "Loaded sender verification draft into Compose window",

        "safety_ai.escalation.heading": "IT Security / SecOps Escalation Brief",
        "safety_ai.escalation.hint": "Structured forensic summary ready for internal security review or ticketing",
        "safety_ai.escalation.subject_label": "Escalation Subject",
        "safety_ai.escalation.body_label": "Escalation Body",
        "safety_ai.escalation.markdown_preview": "Full Markdown Forensic Report",
        "safety_ai.escalation.copy_markdown": "Copy Markdown Forensic Report",
        "safety_ai.escalation.open_compose": "Open IT Escalation Draft",
        "safety_ai.escalation.copied_markdown": "Markdown forensic report copied to clipboard",
        "safety_ai.escalation.compose_toast": "Loaded IT security escalation brief into Compose window",

        "safety_ai.md.title": "Attachment Safety AI Forensic Report",
        "safety_ai.md.attachment": "Attachment",
        "safety_ai.md.sender": "Sender",
        "safety_ai.md.subject": "Email Subject",
        "safety_ai.md.verdict": "Forensic Verdict",
        "safety_ai.md.confidence": "Confidence",
        "safety_ai.md.summary": "Plain-Language Summary",
        "safety_ai.md.offline_findings": "Offline Security Indicators",
        "safety_ai.md.attack_vectors": "Attack Vector Breakdown",
        "safety_ai.md.checklist": "macOS Safe Handling Checklist",
        "safety_ai.md.escalation": "IT Security Escalation Brief",
    ]

    public static let zhHansTable: [String: String] = [
        "safety_ai.verdict.verified_clean": "核验安全",
        "safety_ai.verdict.likely_false_positive": "疑似误报（可核验）",
        "safety_ai.verdict.verify_out_of_band": "需带外二次核验",
        "safety_ai.verdict.likely_malicious_lure": "高度疑似恶意诱饵",

        "safety_ai.tone.polite_partner": "礼貌合作口吻",
        "safety_ai.tone.polite_partner.desc": "措辞友善克制，适合已合作客户或外部伙伴",
        "safety_ai.tone.firm_security": "正式安全核验",
        "safety_ai.tone.firm_security.desc": "明确要求按安全规范重发纯 PDF 或二次确认",

        "safety_ai.tab.forensics": "威胁鉴证与处置",
        "safety_ai.tab.verification": "跨语言发件人核验",
        "safety_ai.tab.escalation": "IT 安全升级简报",

        "safety_ai.drawer.title": "AI 安全法证官与跨语言核验",
        "safety_ai.drawer.badge_live": "实时 AI",
        "safety_ai.drawer.badge_demo": "演示模式",
        "safety_ai.drawer.badge_local": "本地启发式",
        "safety_ai.drawer.cta_high_risk": "AI 安全鉴证与核验",
        "safety_ai.drawer.cta_caution": "AI 风险研判与处置建议",
        "safety_ai.drawer.cta_safe": "AI 供应链合规复核",
        "safety_ai.drawer.cta_hint_risk": "结合发件人上下文拆解攻击向量、生成 macOS 处置清单与多语种核验信",
        "safety_ai.drawer.cta_hint_safe": "对发件人上下文与文件格式执行轻量供应链合规复核",
        "safety_ai.drawer.analyzing": "正在关联离线规则、发件人上下文与 macOS 安全处置指引…",
        "safety_ai.drawer.confidence": "置信度 %lld%%",
        "safety_ai.drawer.top_steps": "macOS 优先处置建议",
        "safety_ai.drawer.open_studio": "打开双语法证与核验工作室",
        "safety_ai.drawer.verify_sender": "发件人核验",
        "safety_ai.drawer.rerun": "重新分析",
        "safety_ai.drawer.retry": "重试",
        "safety_ai.drawer.error_prefix": "法证分析失败：%@",

        "safety_ai.studio.title": "双语法证与跨语言发件人核验工作室",
        "safety_ai.studio.subtitle": "上下文威胁研判、macOS 安全处置清单与跨语种核验回译",
        "safety_ai.studio.close": "关闭",
        "safety_ai.studio.ai_off_banner": "云端 AI 未开启 — 当前展示本地确定性法证启发结果。前往「设置 → AI」开启后可获得实时上下文鉴证。",
        "safety_ai.studio.open_ai_settings": "打开 AI 设置…",
        "safety_ai.studio.loading": "正在执行上下文威胁鉴证并生成跨语言核验草稿…",

        "safety_ai.forensics.summary_heading": "综合研判与通俗双语解读",
        "safety_ai.forensics.offline_signals": "离线安全规则命中项",
        "safety_ai.forensics.offline_clean": "未命中高危扩展名、BiDi 字符欺骗或 MIME 不匹配告警。",
        "safety_ai.forensics.vectors_heading": "攻击向量拆解",
        "safety_ai.forensics.vectors_empty": "基于当前附件元数据，未识别出明确攻击向量。",
        "safety_ai.forensics.checklist_heading": "macOS 安全处置清单",
        "safety_ai.forensics.checklist_progress": "已完成 %lld/%lld",
        "safety_ai.forensics.recommended_badge": "强烈推荐",
        "safety_ai.forensics.reset_checks": "重置",

        "safety_ai.verify.target_language": "对方语言",
        "safety_ai.verify.tone_label": "核验语气",
        "safety_ai.verify.regenerate": "重新生成草稿",
        "safety_ai.verify.regenerating": "正在更新跨语言核验草稿…",
        "safety_ai.verify.recipient_label": "收件人",
        "safety_ai.verify.subject_label": "核验邮件主题",
        "safety_ai.verify.target_draft_heading": "目标语核验邮件（%@）",
        "safety_ai.verify.back_translation_heading": "母语回译核验（%@）",
        "safety_ai.verify.back_translation_hint": "发送前核对礼貌分寸与真实语义",
        "safety_ai.verify.copy_reply": "复制核验回复",
        "safety_ai.verify.open_compose": "在写信窗口打开回复",
        "safety_ai.verify.copied_feedback": "已复制跨语言核验回复到剪贴板",
        "safety_ai.verify.compose_toast": "已将发件人核验草稿载入写信窗口",

        "safety_ai.escalation.heading": "IT 安全 / SecOps 升级简报",
        "safety_ai.escalation.hint": "结构化包含文件名、MIME、发件人与告警指标，可直接提交安全团队",
        "safety_ai.escalation.subject_label": "升级主题",
        "safety_ai.escalation.body_label": "升级正文",
        "safety_ai.escalation.markdown_preview": "完整 Markdown 取证报告预览",
        "safety_ai.escalation.copy_markdown": "复制 Markdown 法证报告",
        "safety_ai.escalation.open_compose": "打开 IT 升级邮件草稿",
        "safety_ai.escalation.copied_markdown": "已复制 Markdown 全量法证报告到剪贴板",
        "safety_ai.escalation.compose_toast": "已将 IT 安全升级简报载入写信窗口",

        "safety_ai.md.title": "附件安全 AI 双语法证报告",
        "safety_ai.md.attachment": "附件信息",
        "safety_ai.md.sender": "发件人",
        "safety_ai.md.subject": "邮件主题",
        "safety_ai.md.verdict": "法证研判结论",
        "safety_ai.md.confidence": "置信度",
        "safety_ai.md.summary": "通俗研判摘要",
        "safety_ai.md.offline_findings": "离线安全告警指标",
        "safety_ai.md.attack_vectors": "攻击向量拆解",
        "safety_ai.md.checklist": "macOS 安全处置清单",
        "safety_ai.md.escalation": "IT 安全升级简报",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
