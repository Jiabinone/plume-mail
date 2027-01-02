import Foundation
import PlumeModels

/// Symmetric EN + ZH-Hans localization tables for the Compose Subject Line AI Bilingual
/// Optimizer & Cross-Cultural A/B Studio (`subj_ai.*` keys).
public enum ComposeSubjectAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Trigger & Undo
        "subj_ai.trigger.label": "AI Subject",
        "subj_ai.trigger.help": "Open AI Bilingual Subject Optimizer & A/B Studio",
        "subj_ai.trigger.undo": "Undo",
        "subj_ai.trigger.undo_help": "Restore previous subject line",

        // Strategies
        "subj_ai.strategy.executive.title": "Executive",
        "subj_ai.strategy.executive.subtitle": "High-signal, decision-ready",
        "subj_ai.strategy.action_deadline.title": "Action & Deadline",
        "subj_ai.strategy.action_deadline.subtitle": "Clear ask & timing upfront",
        "subj_ai.strategy.warm_collaborative.title": "Warm Collaborative",
        "subj_ai.strategy.warm_collaborative.subtitle": "Polite, relationship-first",
        "subj_ai.strategy.bilingual_dual.title": "Bilingual Dual",
        "subj_ai.strategy.bilingual_dual.subtitle": "Side-by-side for mixed CC",

        // Length Bands
        "subj_ai.length.optimal": "Mobile Optimal",
        "subj_ai.length.acceptable": "Acceptable",
        "subj_ai.length.truncated": "May Truncate",
        "subj_ai.length.chars_fmt": "%lld chars",

        // Quick Hints
        "subj_ai.hint.highlight_deadline": "Highlight Deadline",
        "subj_ai.hint.softer_tone": "Softer Tone",
        "subj_ai.hint.shorter_mobile": "Shorter for Mobile",
        "subj_ai.hint.executive_cc": "Executive CC",

        // Audit Issues & Spam Safety
        "subj_ai.issue.empty": "Subject line is currently empty",
        "subj_ai.issue.truncated_fmt": "%lld chars exceeds 70-char mobile preview",
        "subj_ai.issue.acceptable_fmt": "%lld chars (≤ 52 ideal for mobile inbox)",
        "subj_ai.issue.all_caps": "Excessive ALL-CAPS may look urgent or spammy",
        "subj_ai.issue.punctuation": "Repeated punctuation (! / ?) reduces deliverability",
        "subj_ai.issue.spam_fmt": "Spam-trigger phrase: %@",
        "subj_ai.issue.missing_body_id": "Body contains key ID or amount not reflected in subject",
        "subj_ai.spam.clean": "Spam Safe",
        "subj_ai.spam.risk_fmt": "%lld Spam Risk",

        // Fact-Check
        "subj_ai.fact.verified_fmt": "Fact-Lock %lld/%lld",
        "subj_ai.fact.clean": "Fact-Lock Clean",
        "subj_ai.fact.unverified_fmt": "Verify number/ID: %@",
        "subj_ai.fact.missing_body_fmt": "Body facts: %@",

        // Sheet Header & Controls
        "subj_ai.sheet.title": "Subject Line Bilingual & A/B Studio",
        "subj_ai.sheet.subtitle": "Generate 4 cross-cultural subject variants with back-translation, mobile length check, and Fact-Guard.",
        "subj_ai.sheet.close": "Close",
        "subj_ai.sheet.target_lang": "Target",
        "subj_ai.sheet.dual_toggle": "Dual Language",
        "subj_ai.sheet.dual_secondary": "2nd",
        "subj_ai.sheet.regenerate": "Regenerate",
        "subj_ai.sheet.generating": "Generating…",
        "subj_ai.sheet.hint_placeholder": "Optional refinement (e.g., mention INV-2048, softer for Tokyo partner)…",
        "subj_ai.sheet.loading": "Crafting 4 bilingual subject variants & verifying facts…",

        // Badges & Banners
        "subj_ai.badge.demo": "Demo Mode",
        "subj_ai.badge.local_ai_fmt": "Local AI · %@",
        "subj_ai.badge.cloud_ai_fmt": "Cloud AI · %@",
        "subj_ai.badge.glossary_fmt": "%lld Glossary",
        "subj_ai.badge.elapsed_fmt": "%lld ms",
        "subj_ai.banner.privacy_title": "Cloud AI Blocked by Local-Only Privacy",
        "subj_ai.banner.privacy_subtitle": "Showing deterministic demo candidates. Switch to a local endpoint or adjust Settings → AI.",
        "subj_ai.banner.disabled_title": "AI Engine Not Configured",
        "subj_ai.banner.disabled_subtitle": "Enable an AI provider in Settings → AI for live cross-cultural subject generation.",
        "subj_ai.banner.open_settings": "AI Settings",
        "subj_ai.banner.error_fmt": "Generation failed: %@",

        // Diagnostic Strip & Empty State
        "subj_ai.audit.title": "Current Subject Audit",
        "subj_ai.audit.score_fmt": "Score %lld/100",
        "subj_ai.audit.empty_subject": "(Empty subject)",
        "subj_ai.audit.clean": "Ready to send · No formatting or spam warnings",
        "subj_ai.audit.restore": "Restore Previous",
        "subj_ai.empty.title": "Add a Subject or Draft Body to Optimize",
        "subj_ai.empty.subtitle": "Write a few lines in Compose or load a cross-border sample draft to compare 4 A/B subject lines.",
        "subj_ai.empty.load_demo": "Load Demo Sample",

        // Candidate Card Labels & Actions
        "subj_ai.card.back_translation": "Native Back-Translation",
        "subj_ai.card.cultural_note": "Cultural & Tone Rationale",
        "subj_ai.card.glossary_hit_fmt": "Glossary: %@",
        "subj_ai.card.copy": "Copy",
        "subj_ai.card.copied": "Copied",
        "subj_ai.card.apply": "Apply Subject",
        "subj_ai.card.applied_badge": "Active",

        // Footer
        "subj_ai.footer.detected_lang_fmt": "Detected body: %@",
        "subj_ai.footer.tip": "≤ 52 chars avoids truncation on iOS & mobile Gmail",
    ]

    public static let zhHansTable: [String: String] = [
        // Trigger & Undo
        "subj_ai.trigger.label": "AI 主题",
        "subj_ai.trigger.help": "打开 AI 双语主题行优化与跨文化 A/B 工作室",
        "subj_ai.trigger.undo": "撤销",
        "subj_ai.trigger.undo_help": "恢复上一版主题行",

        // Strategies
        "subj_ai.strategy.executive.title": "高管精简",
        "subj_ai.strategy.executive.subtitle": "直奔结论 · 高信息密度",
        "subj_ai.strategy.action_deadline.title": "行动与期限",
        "subj_ai.strategy.action_deadline.subtitle": "明确诉求 · 前置关键节点",
        "subj_ai.strategy.warm_collaborative.title": "温和协作",
        "subj_ai.strategy.warm_collaborative.subtitle": "礼貌缓冲 · 兼顾跨文化温度",
        "subj_ai.strategy.bilingual_dual.title": "双语并行",
        "subj_ai.strategy.bilingual_dual.subtitle": "双语对照 · 适配跨国抄送",

        // Length Bands
        "subj_ai.length.optimal": "移动端最佳",
        "subj_ai.length.acceptable": "长度适中",
        "subj_ai.length.truncated": "移动端可能截断",
        "subj_ai.length.chars_fmt": "%lld 字符",

        // Quick Hints
        "subj_ai.hint.highlight_deadline": "突出截止时间",
        "subj_ai.hint.softer_tone": "语气更柔和",
        "subj_ai.hint.shorter_mobile": "更短适配手机",
        "subj_ai.hint.executive_cc": "高管抄送视角",

        // Audit Issues & Spam Safety
        "subj_ai.issue.empty": "当前主题行为空",
        "subj_ai.issue.truncated_fmt": "%lld 字符超出移动端 70 字符预览上限",
        "subj_ai.issue.acceptable_fmt": "%lld 字符（移动端最佳 ≤ 52 字符）",
        "subj_ai.issue.all_caps": "过多全大写字母易触发垃圾邮件或压迫感",
        "subj_ai.issue.punctuation": "连续感叹号或问号（! / ?）会降低送达率",
        "subj_ai.issue.spam_fmt": "疑似垃圾邮件高频词：%@",
        "subj_ai.issue.missing_body_id": "正文包含关键编号或金额，主题可考虑点明",
        "subj_ai.spam.clean": "送达安全",
        "subj_ai.spam.risk_fmt": "%lld 项触发风险",

        // Fact-Check
        "subj_ai.fact.verified_fmt": "事实锁定 %lld/%lld",
        "subj_ai.fact.clean": "事实核验无误",
        "subj_ai.fact.unverified_fmt": "请核对未在正文出现的数值/编号：%@",
        "subj_ai.fact.missing_body_fmt": "正文关键事实：%@",

        // Sheet Header & Controls
        "subj_ai.sheet.title": "主题行 AI 双语优化与 A/B 工作室",
        "subj_ai.sheet.subtitle": "生成 4 种跨文化主题变体，内置母语回译核验、移动端长度评估与事实守卫。",
        "subj_ai.sheet.close": "关闭",
        "subj_ai.sheet.target_lang": "目标语言",
        "subj_ai.sheet.dual_toggle": "双语对照",
        "subj_ai.sheet.dual_secondary": "第二语",
        "subj_ai.sheet.regenerate": "重新生成",
        "subj_ai.sheet.generating": "生成中…",
        "subj_ai.sheet.hint_placeholder": "可选优化要求（如：保留 INV-2048 编号、对东京合作方更委婉）…",
        "subj_ai.sheet.loading": "正在生成 4 组双语主题变体并校验关键事实…",

        // Badges & Banners
        "subj_ai.badge.demo": "演示模式",
        "subj_ai.badge.local_ai_fmt": "本地 AI · %@",
        "subj_ai.badge.cloud_ai_fmt": "云端 AI · %@",
        "subj_ai.badge.glossary_fmt": "%lld 条术语锁定",
        "subj_ai.badge.elapsed_fmt": "%lld ms",
        "subj_ai.banner.privacy_title": "仅本地隐私策略已拦截云端 AI",
        "subj_ai.banner.privacy_subtitle": "当前展示本地离线演示方案；可切换本地模型或前往设置调整隐私策略。",
        "subj_ai.banner.disabled_title": "尚未启用 AI 引擎",
        "subj_ai.banner.disabled_subtitle": "请在「设置 → AI」启用模型以使用实时跨文化主题优化。",
        "subj_ai.banner.open_settings": "AI 设置",
        "subj_ai.banner.error_fmt": "生成失败：%@",

        // Diagnostic Strip & Empty State
        "subj_ai.audit.title": "当前主题诊断",
        "subj_ai.audit.score_fmt": "评分 %lld/100",
        "subj_ai.audit.empty_subject": "（未填写主题）",
        "subj_ai.audit.clean": "结构清晰 · 未检测到格式或垃圾邮件风险",
        "subj_ai.audit.restore": "恢复上一版",
        "subj_ai.empty.title": "输入主题或正文即可开始优化",
        "subj_ai.empty.subtitle": "请先在写信区输入几句正文，或加载跨境示例草稿生成 4 组 A/B 主题变体。",
        "subj_ai.empty.load_demo": "加载示例草稿",

        // Candidate Card Labels & Actions
        "subj_ai.card.back_translation": "母语回译核验",
        "subj_ai.card.cultural_note": "跨文化语境说明",
        "subj_ai.card.glossary_hit_fmt": "命中术语：%@",
        "subj_ai.card.copy": "复制",
        "subj_ai.card.copied": "已复制",
        "subj_ai.card.apply": "应用此主题",
        "subj_ai.card.applied_badge": "当前使用",

        // Footer
        "subj_ai.footer.detected_lang_fmt": "识别正文语种：%@",
        "subj_ai.footer.tip": "≤ 52 字符可在手机端完整显示不被截断",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? zhHansTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
