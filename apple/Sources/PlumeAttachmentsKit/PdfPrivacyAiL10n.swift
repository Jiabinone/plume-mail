import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// AI PDF Privacy Risk Auditor, Bilingual Hidden-Note Translator & Clearance Studio.
public enum PdfPrivacyAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "pdf_ai.header.toggle": "AI Auditor",
        "pdf_ai.header.toggle_help": "Open AI Privacy Risk Auditor, Bilingual Hidden-Note Translator & Clearance Studio",

        "pdf_ai.drawer.title": "AI Privacy Auditor",
        "pdf_ai.drawer.language_label": "Target output language",
        "pdf_ai.drawer.refresh_help": "Re-run AI analysis (bypass cache)",
        "pdf_ai.drawer.close_help": "Collapse AI Auditor drawer",

        "pdf_ai.tab.audit": "Audit",
        "pdf_ai.tab.bilingual": "Bilingual",

        "pdf_ai.badge.cached": "Cached",
        "pdf_ai.badge.demo": "Demo",
        "pdf_ai.badge.local": "Local Heuristic",
        "pdf_ai.badge.live": "Live AI",

        "pdf_ai.ai_disabled.banner": "Cloud AI is off — showing deterministic local risk audit. Enable Cloud AI in Settings for semantic risk scoring & live translation.",
        "pdf_ai.ai_disabled.open_settings": "Open AI Settings…",

        "pdf_ai.verdict.safe_to_share": "Safe to Share",
        "pdf_ai.verdict.scrub_recommended": "Scrub Recommended",
        "pdf_ai.verdict.do_not_share_unscrubbed": "Do Not Share Unscrubbed",

        "pdf_ai.category.identity_leak": "Identity Leak",
        "pdf_ai.category.hidden_commentary": "Hidden Commentary",
        "pdf_ai.category.toolchain_fingerprint": "Toolchain Fingerprint",
        "pdf_ai.category.timeline_trace": "Timeline Trace",
        "pdf_ai.category.external_link": "External Link",
        "pdf_ai.category.interactive_structure": "Structure / Forms",

        "pdf_ai.audit.loading": "Auditing metadata & hidden annotations…",
        "pdf_ai.audit.empty": "Run AI risk diagnostics on this PDF's metadata, sticky notes, and structure.",
        "pdf_ai.audit.run_now": "Run AI Risk Audit",
        "pdf_ai.audit.retry": "Retry",
        "pdf_ai.audit.score_label": "Exposure Score",
        "pdf_ai.audit.score_value": "%lld/100",
        "pdf_ai.audit.summary_heading": "Executive Risk Diagnosis",
        "pdf_ai.audit.policy_heading": "Recommended Scrub Policy",
        "pdf_ai.audit.apply_policy": "Apply Policy",
        "pdf_ai.audit.policy_applied": "Applied",
        "pdf_ai.audit.undo_policy": "Undo Policy",
        "pdf_ai.audit.findings_heading": "Itemized Exposures (%lld)",
        "pdf_ai.audit.findings_empty": "No residual privacy exposures require remediation.",
        "pdf_ai.audit.page_tag": "Page %lld",

        "pdf_ai.bilingual.loading": "Translating hidden notes & metadata…",
        "pdf_ai.bilingual.empty": "Translate embedded PDF sticky notes, comments, and metadata fields side-by-side.",
        "pdf_ai.bilingual.run_now": "Translate Hidden Notes",
        "pdf_ai.bilingual.none_found": "No translatable metadata fields or hidden comments found in this PDF.",
        "pdf_ai.bilingual.glossary_badge": "%lld glossary rule(s)",
        "pdf_ai.bilingual.original_label": "Original",
        "pdf_ai.bilingual.translated_label": "Translated (%@)",
        "pdf_ai.bilingual.copy_segment": "Copy bilingual pair",

        "pdf_ai.footer.copy_markdown": "Copy Bilingual Audit",
        "pdf_ai.footer.clearance_studio": "Clearance Memo…",
        "pdf_ai.feedback.applied_policy": "Applied AI recommended scrub policy",
        "pdf_ai.feedback.undone_policy": "Restored previous scrub policy",
        "pdf_ai.feedback.copied_markdown": "Copied Bilingual PDF Privacy Audit Markdown to clipboard",
        "pdf_ai.feedback.copied_segment": "Copied bilingual segment to clipboard",
        "pdf_ai.error.generic": "AI Privacy Auditor failed: %@",

        "pdf_ai.clearance.title": "Bilingual Clearance & Pushback Studio",
        "pdf_ai.clearance.subtitle": "Dual-guarded cover notes, clean-copy pushbacks & compliance memos",
        "pdf_ai.clearance.close": "Close",
        "pdf_ai.clearance.intent_heading": "Memo Intent",
        "pdf_ai.clearance.intent.clearance_cover_note": "Clearance Cover Note",
        "pdf_ai.clearance.intent.clearance_cover_note.desc": "Confirm sanitized PDF is attached with N traces stripped",
        "pdf_ai.clearance.intent.sender_clean_copy_request": "Request Clean Copy",
        "pdf_ai.clearance.intent.sender_clean_copy_request.desc": "Ask sender for a scrubbed version without leaking PII",
        "pdf_ai.clearance.intent.internal_compliance_memo": "Internal Compliance Memo",
        "pdf_ai.clearance.intent.internal_compliance_memo.desc": "Summarize audit findings & remediation for Legal/Security",

        "pdf_ai.clearance.tone_heading": "Tone",
        "pdf_ai.clearance.tone.formal_compliance": "Formal Compliance",
        "pdf_ai.clearance.tone.polite_partner": "Polite Partner",
        "pdf_ai.clearance.tone.internal_security": "Internal Security",

        "pdf_ai.clearance.language_heading": "Target Language",
        "pdf_ai.clearance.instruction_heading": "Additional Instructions (Optional)",
        "pdf_ai.clearance.instruction_placeholder": "e.g. Mention clause 4.2 deadline or NDA reference…",
        "pdf_ai.clearance.generate": "Generate Draft",
        "pdf_ai.clearance.regenerate": "Regenerate Draft",
        "pdf_ai.clearance.generating": "Drafting & verifying non-leak guard…",

        "pdf_ai.clearance.draft_heading": "Target Draft (%@)",
        "pdf_ai.clearance.recipient_label": "Recipient",
        "pdf_ai.clearance.recipient_placeholder": "recipient@company.com (optional for cover note)",
        "pdf_ai.clearance.subject_label": "Subject",
        "pdf_ai.clearance.body_label": "Message Body",
        "pdf_ai.clearance.back_heading": "Back-Translation Verification (%@)",
        "pdf_ai.clearance.back_hint": "Verify intent & tone before sending",

        "pdf_ai.clearance.guard_heading": "Evidence & Non-Leak Fact Guard",
        "pdf_ai.clearance.guard_clean": "Verified Clean",
        "pdf_ai.clearance.guard_attention": "Review Warnings",
        "pdf_ai.clearance.guard_preserved": "Preserved: %@",
        "pdf_ai.clearance.guard_missing": "Missing: %@",
        "pdf_ai.clearance.guard_leaked": "PII Leak Warning: %@",
        "pdf_ai.clearance.guard_external_safe": "Zero scrubbed PII leaked into external draft",

        "pdf_ai.clearance.copy_memo": "Copy Bilingual Memo",
        "pdf_ai.clearance.open_compose": "Open in Compose",
        "pdf_ai.clearance.copied": "Copied bilingual memo to clipboard",
        "pdf_ai.clearance.toast_compose": "Loaded PDF clearance draft into Compose",

        "pdf_ai.report.title": "AI Bilingual PDF Privacy Audit Report",
        "pdf_ai.report.verdict": "Clearance Verdict",
        "pdf_ai.report.score": "Exposure Score",
        "pdf_ai.report.summary": "Executive Diagnosis",
        "pdf_ai.report.findings": "Itemized Privacy Exposures",
        "pdf_ai.report.bilingual": "Bilingual Metadata & Hidden Notes",
        "pdf_ai.report.scrub_delta": "Scrub Delta Applied",
    ]

    public static let zhHansTable: [String: String] = [
        "pdf_ai.header.toggle": "AI 鉴证官",
        "pdf_ai.header.toggle_help": "打开 PDF 隐私 AI 风险鉴证官、隐藏批注双语翻译与合规清关工作室",

        "pdf_ai.drawer.title": "AI 隐私鉴证官",
        "pdf_ai.drawer.language_label": "目标输出语言",
        "pdf_ai.drawer.refresh_help": "重新运行 AI 审计（跳过缓存）",
        "pdf_ai.drawer.close_help": "收起 AI 鉴证官抽屉",

        "pdf_ai.tab.audit": "风险鉴证",
        "pdf_ai.tab.bilingual": "双语批注",

        "pdf_ai.badge.cached": "已缓存",
        "pdf_ai.badge.demo": "演示样本",
        "pdf_ai.badge.local": "本地启发式",
        "pdf_ai.badge.live": "云端 AI",

        "pdf_ai.ai_disabled.banner": "云端 AI 未开启 — 当前显示确定性本地风险审计。前往「设置 → AI」启用模型以获取深度语义评分与实时双语翻译。",
        "pdf_ai.ai_disabled.open_settings": "打开 AI 设置…",

        "pdf_ai.verdict.safe_to_share": "可安全外发",
        "pdf_ai.verdict.scrub_recommended": "建议脱敏后外发",
        "pdf_ai.verdict.do_not_share_unscrubbed": "严禁未脱敏直接外发",

        "pdf_ai.category.identity_leak": "身份信息泄露",
        "pdf_ai.category.hidden_commentary": "隐藏批注泄密",
        "pdf_ai.category.toolchain_fingerprint": "工具链指纹",
        "pdf_ai.category.timeline_trace": "时间线痕迹",
        "pdf_ai.category.external_link": "外部跳转链接",
        "pdf_ai.category.interactive_structure": "大纲与表单域",

        "pdf_ai.audit.loading": "正在审计元数据与隐藏批注风险…",
        "pdf_ai.audit.empty": "针对该 PDF 的元数据、便签批注与结构运行 AI 风险诊断。",
        "pdf_ai.audit.run_now": "运行 AI 风险鉴证",
        "pdf_ai.audit.retry": "重试",
        "pdf_ai.audit.score_label": "风险曝光分",
        "pdf_ai.audit.score_value": "%lld/100",
        "pdf_ai.audit.summary_heading": "合规摘要诊断",
        "pdf_ai.audit.policy_heading": "AI 推荐脱敏策略",
        "pdf_ai.audit.apply_policy": "一键应用策略",
        "pdf_ai.audit.policy_applied": "已同步",
        "pdf_ai.audit.undo_policy": "撤销应用",
        "pdf_ai.audit.findings_heading": "风险明细项（%lld）",
        "pdf_ai.audit.findings_empty": "未发现需要进一步处置的残留隐私风险。",
        "pdf_ai.audit.page_tag": "第 %lld 页",

        "pdf_ai.bilingual.loading": "正在批量翻译隐藏批注与元数据…",
        "pdf_ai.bilingual.empty": "双语对照翻译 PDF 内嵌便签批注、审阅评论与关键元数据。",
        "pdf_ai.bilingual.run_now": "双语翻译隐藏批注",
        "pdf_ai.bilingual.none_found": "该 PDF 中未包含可翻译的元数据文本或隐藏批注。",
        "pdf_ai.bilingual.glossary_badge": "已套用 %lld 条术语",
        "pdf_ai.bilingual.original_label": "原文",
        "pdf_ai.bilingual.translated_label": "译文（%@）",
        "pdf_ai.bilingual.copy_segment": "复制该条双语对照",

        "pdf_ai.footer.copy_markdown": "复制双语审计",
        "pdf_ai.footer.clearance_studio": "合规清关备忘…",
        "pdf_ai.feedback.applied_policy": "已应用 AI 推荐的 PDF 脱敏策略",
        "pdf_ai.feedback.undone_policy": "已撤销并恢复原脱敏策略",
        "pdf_ai.feedback.copied_markdown": "已复制双语 PDF 隐私审计 Markdown 到剪贴板",
        "pdf_ai.feedback.copied_segment": "已复制该条双语对照文本",
        "pdf_ai.error.generic": "AI 隐私鉴证执行失败：%@",

        "pdf_ai.clearance.title": "合规清关与退回沟通工作室",
        "pdf_ai.clearance.subtitle": "双重防泄露校验的跨语言外发清关函、干净版索取函与内部合规备忘",
        "pdf_ai.clearance.close": "关闭",
        "pdf_ai.clearance.intent_heading": "沟通意图",
        "pdf_ai.clearance.intent.clearance_cover_note": "脱敏外发清关函",
        "pdf_ai.clearance.intent.clearance_cover_note.desc": "随干净版 PDF 一并发送，说明已清理 N 项隐私痕迹",
        "pdf_ai.clearance.intent.sender_clean_copy_request": "索取干净版本",
        "pdf_ai.clearance.intent.sender_clean_copy_request.desc": "礼貌请发件人提供无批注与内部元数据的正式版（绝不回传敏感原文）",
        "pdf_ai.clearance.intent.internal_compliance_memo": "内部合规备忘录",
        "pdf_ai.clearance.intent.internal_compliance_memo.desc": "向法务或安全团队汇报本 PDF 的风险发现与脱敏结果",

        "pdf_ai.clearance.tone_heading": "行文语气",
        "pdf_ai.clearance.tone.formal_compliance": "正式合规",
        "pdf_ai.clearance.tone.polite_partner": "礼貌商务",
        "pdf_ai.clearance.tone.internal_security": "内部安全通报",

        "pdf_ai.clearance.language_heading": "目标语言",
        "pdf_ai.clearance.instruction_heading": "补充指令（可选）",
        "pdf_ai.clearance.instruction_placeholder": "例如：提醒对方核对第 4.2 条款或引用 NDA 编号…",
        "pdf_ai.clearance.generate": "生成双语草稿",
        "pdf_ai.clearance.regenerate": "重新生成",
        "pdf_ai.clearance.generating": "正在起草并执行双向防泄露核验…",

        "pdf_ai.clearance.draft_heading": "目标语言草稿（%@）",
        "pdf_ai.clearance.recipient_label": "收件人",
        "pdf_ai.clearance.recipient_placeholder": "recipient@company.com（清关附言可留空）",
        "pdf_ai.clearance.subject_label": "邮件主题",
        "pdf_ai.clearance.body_label": "邮件正文",
        "pdf_ai.clearance.back_heading": "母语回译核验（%@）",
        "pdf_ai.clearance.back_hint": "发送前核对真实语义与措辞分寸",

        "pdf_ai.clearance.guard_heading": "事实保全 & 防二次泄密双校验",
        "pdf_ai.clearance.guard_clean": "双校验通过",
        "pdf_ai.clearance.guard_attention": "存在核验告警",
        "pdf_ai.clearance.guard_preserved": "已保全：%@",
        "pdf_ai.clearance.guard_missing": "缺失事实：%@",
        "pdf_ai.clearance.guard_leaked": "敏感信息回漏告警：%@",
        "pdf_ai.clearance.guard_external_safe": "已确认外发草稿未回漏被脱敏的作者或批注原文",

        "pdf_ai.clearance.copy_memo": "复制双语备忘",
        "pdf_ai.clearance.open_compose": "转入撰写窗口",
        "pdf_ai.clearance.copied": "已复制双语清关备忘到剪贴板",
        "pdf_ai.clearance.toast_compose": "已将 PDF 合规清关草稿载入撰写窗口",

        "pdf_ai.report.title": "AI 双语 PDF 隐私风险审计报告",
        "pdf_ai.report.verdict": "清关结论",
        "pdf_ai.report.score": "风险曝光分",
        "pdf_ai.report.summary": "合规摘要诊断",
        "pdf_ai.report.findings": "风险明细清单",
        "pdf_ai.report.bilingual": "元数据与隐藏批注双语对照",
        "pdf_ai.report.scrub_delta": "本次脱敏清理结果",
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
