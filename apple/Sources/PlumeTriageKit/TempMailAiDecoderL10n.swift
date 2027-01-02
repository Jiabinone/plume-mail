import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// TempMail AI Bilingual Decoder, Tracker/Phishing Shield & Safe Alias Reply Studio.
public enum TempMailAiDecoderL10n: Sendable {
    public static let enTable: [String: String] = [
        // Drawer trigger & controls
        "tempmail_ai.drawer.trigger": "AI Bilingual Decode",
        "tempmail_ai.drawer.collapse": "Hide AI Decode",
        "tempmail_ai.drawer.decoding": "Decoding…",
        "tempmail_ai.drawer.refresh": "Re-run AI decode",
        "tempmail_ai.drawer.target_lang": "Target language",
        "tempmail_ai.drawer.glossary_pill": "Glossary %lld",
        "tempmail_ai.drawer.glossary_title": "Active Translation Glossary",
        "tempmail_ai.drawer.glossary_empty": "No active glossary rules configured.",
        "tempmail_ai.drawer.glossary_matched": "Matched in this email",
        "tempmail_ai.drawer.glossary_keep": "Keep original",
        "tempmail_ai.drawer.trust_score": "Trust %lld/100",
        "tempmail_ai.drawer.translated_subject": "Translated Subject",
        "tempmail_ai.drawer.summary_title": "Executive Bilingual Brief",
        "tempmail_ai.drawer.verdict_reason": "Lifecycle Verdict",
        "tempmail_ai.drawer.risks_title": "Billing, Leakage & Phishing Forensics",
        "tempmail_ai.drawer.actions_title": "Extracted Actions",
        "tempmail_ai.drawer.reader_title": "Reader Mode",
        "tempmail_ai.drawer.copied_value": "Copied",
        "tempmail_ai.drawer.open_link": "Open Link",
        "tempmail_ai.drawer.copy_link": "Copy URL",
        "tempmail_ai.drawer.source_cache": "6h Cache",
        "tempmail_ai.drawer.source_live": "Live AI",
        "tempmail_ai.drawer.source_demo": "Demo AI",
        "tempmail_ai.drawer.source_heuristic": "Local Forensics",
        "tempmail_ai.drawer.ai_disabled_hint": "AI is disabled; showing local forensic decode. Enable AI in Settings for live bilingual decoding.",
        "tempmail_ai.drawer.open_settings": "AI Settings",
        "tempmail_ai.drawer.risk_flag_badge": "%lld Risk Flag",
        "tempmail_ai.drawer.risk_flags_badge": "%lld Risk Flags",

        // Classifications
        "tempmail_ai.class.verification_otp": "OTP Verification",
        "tempmail_ai.class.trial_onboarding": "Trial Onboarding",
        "tempmail_ai.class.billing_auto_renew": "Billing / Auto-Renew",
        "tempmail_ai.class.marketing_promo": "Marketing",
        "tempmail_ai.class.security_alert": "Security Alert",
        "tempmail_ai.class.phishing_suspicious": "Phishing Risk",
        "tempmail_ai.class.support_reply": "Support",

        // Message Keep vs Burn Verdicts
        "tempmail_ai.verdict.keep_for_trial": "Keep for Trial",
        "tempmail_ai.verdict.keep_for_receipt": "Keep for Receipt",
        "tempmail_ai.verdict.safe_to_burn": "Safe to Burn",
        "tempmail_ai.verdict.burn_immediately": "Burn Immediately",

        // Alias Verdicts
        "tempmail_ai.alias_verdict.keep": "Keep Alias",
        "tempmail_ai.alias_verdict.extend": "Extend TTL",
        "tempmail_ai.alias_verdict.burn_and_replace": "Burn & Replace",

        // Display modes
        "tempmail_ai.display_mode.original": "Original",
        "tempmail_ai.display_mode.bilingual": "Bilingual",
        "tempmail_ai.display_mode.translated": "Translated",

        // Severities
        "tempmail_ai.severity.low": "Low",
        "tempmail_ai.severity.medium": "Medium",
        "tempmail_ai.severity.high": "High",

        // Action kinds
        "tempmail_ai.action_kind.verify_link": "Verify URL",
        "tempmail_ai.action_kind.cancel_trial": "Cancel Trial",
        "tempmail_ai.action_kind.opt_out": "Opt Out",
        "tempmail_ai.action_kind.copy_code": "Copy Code",
        "tempmail_ai.action_kind.deadline": "Deadline",

        // Header trigger strip
        "tempmail_ai.strip.shield_button": "AI Shield",
        "tempmail_ai.strip.subtitle_clean": "Bilingual decoder, leakage radar & safe opt-out studio",
        "tempmail_ai.strip.subtitle_leak": "Possible vendor leakage detected (%@)",
        "tempmail_ai.strip.decode_latest": "Decode Latest",

        // Shield Sheet
        "tempmail_ai.shield.title": "TempMail AI Shield & Alias Studio",
        "tempmail_ai.shield.subtitle": "%@ · %lld messages",
        "tempmail_ai.shield.close": "Close",
        "tempmail_ai.shield.tab.audit": "Privacy Shield & Lifecycle",
        "tempmail_ai.shield.tab.outreach": "Cross-Language Opt-Out / Delete",
        "tempmail_ai.shield.trust_label": "Alias Trust Score",
        "tempmail_ai.shield.refresh_audit": "Re-Audit",
        "tempmail_ai.shield.leak_title": "Vendor Leakage Radar",
        "tempmail_ai.shield.leak_clean": "All sender domains align with this alias's intended purpose.",
        "tempmail_ai.shield.leak_detected": "Unexpected sender domains detected vs. alias note:",
        "tempmail_ai.shield.findings_title": "Aggregated Security & Billing Findings",
        "tempmail_ai.shield.findings_empty": "No auto-renewal traps, credential lures, or leakage anomalies found.",
        "tempmail_ai.shield.burn_replace": "Burn & Create Clean Alias",
        "tempmail_ai.shield.burning": "Replacing…",
        "tempmail_ai.shield.replacement_note_label": "Suggested clean alias note",
        "tempmail_ai.shield.copy_brief": "Copy Audit Brief",
        "tempmail_ai.shield.toast_burned": "Burned risky alias and created clean replacement",
        "tempmail_ai.shield.toast_copied": "Copied to clipboard",
        "tempmail_ai.shield.no_messages_note": "No messages received on this alias yet. Auditing metadata and alias hygiene.",

        // Outreach Tab
        "tempmail_ai.goal.cancel_trial": "Cancel Trial",
        "tempmail_ai.goal.delete_account": "Delete Account",
        "tempmail_ai.goal.opt_out_marketing": "Opt-Out Marketing",
        "tempmail_ai.goal.report_abuse": "Report Abuse",
        "tempmail_ai.outreach.goal_label": "Outreach Goal",
        "tempmail_ai.outreach.lang_label": "Vendor Language",
        "tempmail_ai.outreach.note_placeholder": "Optional specifics (e.g., invoice # or account ID)…",
        "tempmail_ai.outreach.generate": "Generate Draft",
        "tempmail_ai.outreach.recipient": "To",
        "tempmail_ai.outreach.subject": "Subject",
        "tempmail_ai.outreach.body": "Draft Body",
        "tempmail_ai.outreach.back_translation": "Back-Translation Verification (%@)",
        "tempmail_ai.outreach.fact_guard_ok": "Fact Guard: Alias address & key details verified",
        "tempmail_ai.outreach.fact_guard_warn": "Fact Guard: Missing from draft — %@",
        "tempmail_ai.outreach.copy_draft": "Copy Draft",
        "tempmail_ai.outreach.open_compose": "Open in Compose",
        "tempmail_ai.outreach.burn_after_compose": "Also burn alias after opening Compose",
    ]

    public static let zhHansTable: [String: String] = [
        // Drawer trigger & controls
        "tempmail_ai.drawer.trigger": "AI 双语解码",
        "tempmail_ai.drawer.collapse": "收起 AI 解码",
        "tempmail_ai.drawer.decoding": "解码中…",
        "tempmail_ai.drawer.refresh": "重新运行 AI 解码",
        "tempmail_ai.drawer.target_lang": "目标语言",
        "tempmail_ai.drawer.glossary_pill": "术语表 %lld",
        "tempmail_ai.drawer.glossary_title": "已启用翻译术语表",
        "tempmail_ai.drawer.glossary_empty": "暂未配置启用的术语表规则。",
        "tempmail_ai.drawer.glossary_matched": "本邮件命中术语",
        "tempmail_ai.drawer.glossary_keep": "保留原文",
        "tempmail_ai.drawer.trust_score": "可信度 %lld/100",
        "tempmail_ai.drawer.translated_subject": "译文主题",
        "tempmail_ai.drawer.summary_title": "双语核心摘要",
        "tempmail_ai.drawer.verdict_reason": "生命周期建议",
        "tempmail_ai.drawer.risks_title": "扣费陷阱、泄露与钓鱼鉴证",
        "tempmail_ai.drawer.actions_title": "提取的快捷操作",
        "tempmail_ai.drawer.reader_title": "阅读视图",
        "tempmail_ai.drawer.copied_value": "已复制",
        "tempmail_ai.drawer.open_link": "打开链接",
        "tempmail_ai.drawer.copy_link": "复制链接",
        "tempmail_ai.drawer.source_cache": "6小时缓存",
        "tempmail_ai.drawer.source_live": "实时 AI",
        "tempmail_ai.drawer.source_demo": "演示 AI",
        "tempmail_ai.drawer.source_heuristic": "本地鉴证",
        "tempmail_ai.drawer.ai_disabled_hint": "AI 尚未启用，当前展示本地鉴证结果；在设置中开启 AI 可获得实时双语解码。",
        "tempmail_ai.drawer.open_settings": "AI 设置",
        "tempmail_ai.drawer.risk_flag_badge": "%lld 项风险",
        "tempmail_ai.drawer.risk_flags_badge": "%lld 项风险",

        // Classifications
        "tempmail_ai.class.verification_otp": "验证码",
        "tempmail_ai.class.trial_onboarding": "试用引导",
        "tempmail_ai.class.billing_auto_renew": "账单 / 自动续费",
        "tempmail_ai.class.marketing_promo": "营销推广",
        "tempmail_ai.class.security_alert": "安全提醒",
        "tempmail_ai.class.phishing_suspicious": "疑似钓鱼",
        "tempmail_ai.class.support_reply": "客服回复",

        // Message Keep vs Burn Verdicts
        "tempmail_ai.verdict.keep_for_trial": "保留用于试用",
        "tempmail_ai.verdict.keep_for_receipt": "保留作凭据",
        "tempmail_ai.verdict.safe_to_burn": "可随时销毁",
        "tempmail_ai.verdict.burn_immediately": "建议立即销毁",

        // Alias Verdicts
        "tempmail_ai.alias_verdict.keep": "建议保留",
        "tempmail_ai.alias_verdict.extend": "建议续期",
        "tempmail_ai.alias_verdict.burn_and_replace": "销毁并换新",

        // Display modes
        "tempmail_ai.display_mode.original": "原文",
        "tempmail_ai.display_mode.bilingual": "双语对照",
        "tempmail_ai.display_mode.translated": "仅译文",

        // Severities
        "tempmail_ai.severity.low": "低",
        "tempmail_ai.severity.medium": "中",
        "tempmail_ai.severity.high": "高",

        // Action kinds
        "tempmail_ai.action_kind.verify_link": "验证链接",
        "tempmail_ai.action_kind.cancel_trial": "取消试用",
        "tempmail_ai.action_kind.opt_out": "退订通知",
        "tempmail_ai.action_kind.copy_code": "复制验证码",
        "tempmail_ai.action_kind.deadline": "截止时间",

        // Header trigger strip
        "tempmail_ai.strip.shield_button": "AI 护盾",
        "tempmail_ai.strip.subtitle_clean": "双语解码、第三方泄露雷达与安全退订工作室",
        "tempmail_ai.strip.subtitle_leak": "疑似地址泄露（%@）",
        "tempmail_ai.strip.decode_latest": "解码最新邮件",

        // Shield Sheet
        "tempmail_ai.shield.title": "临时邮箱 AI 护盾与别名工作室",
        "tempmail_ai.shield.subtitle": "%@ · %lld 封邮件",
        "tempmail_ai.shield.close": "关闭",
        "tempmail_ai.shield.tab.audit": "隐私护盾与生命周期",
        "tempmail_ai.shield.tab.outreach": "跨语言退订 / 删号草稿",
        "tempmail_ai.shield.trust_label": "别名可信评分",
        "tempmail_ai.shield.refresh_audit": "重新审计",
        "tempmail_ai.shield.leak_title": "第三方泄露雷达",
        "tempmail_ai.shield.leak_clean": "所有发件域名均与该临时别名备注用途一致。",
        "tempmail_ai.shield.leak_detected": "检测到与别名备注不匹配的发件域名：",
        "tempmail_ai.shield.findings_title": "聚合安全与隐蔽扣费审计",
        "tempmail_ai.shield.findings_empty": "未发现自动续费陷阱、钓鱼诱导或域名泄露异常。",
        "tempmail_ai.shield.burn_replace": "立即销毁并生成洁净别名",
        "tempmail_ai.shield.burning": "替换中…",
        "tempmail_ai.shield.replacement_note_label": "建议新别名备注",
        "tempmail_ai.shield.copy_brief": "复制审计摘要",
        "tempmail_ai.shield.toast_burned": "已销毁旧别名并生成洁净替代地址",
        "tempmail_ai.shield.toast_copied": "已复制到剪贴板",
        "tempmail_ai.shield.no_messages_note": "该别名暂未收到邮件，当前基于别名元数据执行健康审计。",

        // Outreach Tab
        "tempmail_ai.goal.cancel_trial": "取消试用",
        "tempmail_ai.goal.delete_account": "注销并删号",
        "tempmail_ai.goal.opt_out_marketing": "退订营销",
        "tempmail_ai.goal.report_abuse": "举报滥用",
        "tempmail_ai.outreach.goal_label": "沟通目标",
        "tempmail_ai.outreach.lang_label": "发件方语言",
        "tempmail_ai.outreach.note_placeholder": "可选补充说明（如订单号、账号 ID 等）…",
        "tempmail_ai.outreach.generate": "生成草稿",
        "tempmail_ai.outreach.recipient": "收件人",
        "tempmail_ai.outreach.subject": "主题",
        "tempmail_ai.outreach.body": "正文草稿",
        "tempmail_ai.outreach.back_translation": "母语回译核验（%@）",
        "tempmail_ai.outreach.fact_guard_ok": "事实护栏：临时邮箱地址与关键信息完整保留",
        "tempmail_ai.outreach.fact_guard_warn": "事实护栏：草稿遗漏关键信息 — %@",
        "tempmail_ai.outreach.copy_draft": "复制草稿",
        "tempmail_ai.outreach.open_compose": "在写信窗口打开",
        "tempmail_ai.outreach.burn_after_compose": "打开写信后同时销毁此临时别名",
    ]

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
