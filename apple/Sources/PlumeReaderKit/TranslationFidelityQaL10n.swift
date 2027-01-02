import Foundation

/// 100%-symmetric EN / zh-Hans localization dictionary for the Reader Translation Fidelity QA,
/// Blind Back-Translation & Omission/Drift Auditor Studio.
public enum TranslationFidelityQaL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        // Capsule Trigger
        "qa.trigger.help": "Translation Fidelity QA & Blind Back-Translation Studio",
        "qa.trigger.help_alert": "Translation Fidelity QA — potential omission, polarity, or numeric risk detected",

        // Sheet Header & Controls
        "qa.sheet.title": "Translation Fidelity QA & Back-Translation Auditor",
        "qa.sheet.subtitle": "Detect negation flips, omitted clauses, numeric drift & glossary gaps with surgical hot-patching",
        "qa.sheet.close": "Close QA Studio",
        "qa.sheet.mode.live": "Live AI QA",
        "qa.sheet.mode.demo": "Demo Sample",
        "qa.sheet.mode.local": "Local Pre-Audit",
        "qa.sheet.run_ai": "Run Deep AI QA",
        "qa.sheet.rerun_ai": "Re-run Deep QA",
        "qa.sheet.running_ai": "Auditing…",
        "qa.sheet.apply_all_critical": "Patch High-Risk Fixes",
        "qa.sheet.apply_all": "Apply All Fixes",
        "qa.sheet.copy_markdown": "Copy Audit Report",
        "qa.sheet.load_demo": "Preview Demo Audit",

        // Banners & No-Translation States
        "qa.banner.demo": "Demo audit active: preview blind back-translation and one-click hot-patching on realistic contract & SLA findings.",
        "qa.banner.ai_disabled": "AI is disabled — showing zero-token deterministic pre-checks. Enable AI in Settings for blind back-translation & deep semantic auditing.",
        "qa.banner.open_settings": "AI Settings",
        "qa.no_translation.title": "No Active Translation Yet",
        "qa.no_translation.subtitle": "Translate this email first so the QA Studio can verify negation polarity, numbers, and blind back-translation fidelity.",
        "qa.no_translation.action_translate": "Translate with AI & Start QA",
        "qa.no_translation.action_demo": "Load Demo Contract Audit",
        "qa.no_translation.translating": "Translating email…",
        "qa.error.ai_failed": "AI audit request failed (%@). Showing deterministic local pre-audit.",
        "qa.error.patch_not_matched": "Could not locate exact excerpt in current translation; patched matching paragraph instead.",

        // Score & Verdict
        "qa.score.title": "Fidelity Score",
        "qa.score.findings_count": "%lld findings",
        "qa.score.applied_count": "%lld patched",
        "qa.verdict.verified": "High Fidelity",
        "qa.verdict.review_recommended": "Review Recommended",
        "qa.verdict.critical_risk": "Critical Drift Risk",

        // Local 4-Tile Deterministic Pre-Audit
        "qa.local.section_title": "Zero-Token Local Pre-Audit",
        "qa.local.zero_token_badge": "Instant · Offline",
        "qa.local.numeric.title": "Numbers & Currencies",
        "qa.local.numeric.ok": "%lld matched · No drift",
        "qa.local.numeric.missing": "%lld missing: %@",
        "qa.local.polarity.title": "Negation & Exceptions",
        "qa.local.polarity.ok": "Polarity aligned",
        "qa.local.polarity.risk": "Check ¶%@",
        "qa.local.collapse.title": "Paragraph Completeness",
        "qa.local.collapse.ok": "No truncation",
        "qa.local.collapse.risk": "Short/omitted ¶%@",
        "qa.local.glossary.title": "Glossary Compliance",
        "qa.local.glossary.none": "No active rules hit",
        "qa.local.glossary.ok": "%lld rules landed",
        "qa.local.glossary.missed": "%lld missed: %@",

        // Severities & Categories
        "qa.severity.all": "All Severities",
        "qa.severity.critical": "Critical",
        "qa.severity.warning": "Warning",
        "qa.severity.info": "Info",
        "qa.category.all": "All Categories",
        "qa.category.polarity_flip": "Polarity Flip",
        "qa.category.omission": "Omission",
        "qa.category.numeric_drift": "Numeric Drift",
        "qa.category.modality_shift": "Modality Shift",
        "qa.category.glossary_drift": "Glossary Drift",

        // Finding Cards
        "qa.card.paragraph_badge": "¶%lld",
        "qa.card.source_excerpt": "Source Excerpt",
        "qa.card.current_translation": "Current Translation",
        "qa.card.blind_backtranslation": "Blind Back-Translation",
        "qa.card.blind_backtranslation_hint": "Literal re-translation back to source language exposes silent drift",
        "qa.card.suggested_fix": "Suggested Patch",
        "qa.card.apply_fix": "Apply Fix",
        "qa.card.applied_badge": "Patched",
        "qa.card.lock_glossary": "Lock Term",
        "qa.card.glossary_locked_badge": "Term Locked",
        "qa.empty.clean_title": "Translation Passes Fidelity Checks",
        "qa.empty.clean_subtitle": "No negation flips, omitted clauses, numeric mismatches, or glossary violations were found.",
        "qa.empty.filtered": "No findings match the active severity or category filter.",

        // Toasts
        "qa.toast.applied_single": "Patched ¶%lld in active translation",
        "qa.toast.applied_all": "Applied %lld fixes and updated translation cache",
        "qa.toast.copied_markdown": "Copied bilingual QA audit report (Markdown)",
        "qa.toast.glossary_locked": "Locked \"%@\" into Translation Glossary",
    ]

    private static let zhHans: [String: String] = [
        // Capsule Trigger
        "qa.trigger.help": "译文质量 AI 双语质检官与盲回译审计工作室",
        "qa.trigger.help_alert": "译文质检工作室 — 检测到潜在漏翻、否定极性或数值偏差风险",

        // Sheet Header & Controls
        "qa.sheet.title": "译文质量双语质检与盲回译审计工作室",
        "qa.sheet.subtitle": "识别否定漏翻、条款遗漏、串数偏差与术语漂移，支持盲回译核验与一键热修补",
        "qa.sheet.close": "关闭质检工作室",
        "qa.sheet.mode.live": "Live AI 质检",
        "qa.sheet.mode.demo": "演示模式",
        "qa.sheet.mode.local": "本地预检",
        "qa.sheet.run_ai": "开始深度 AI 质检",
        "qa.sheet.rerun_ai": "重新深度质检",
        "qa.sheet.running_ai": "质检核验中…",
        "qa.sheet.apply_all_critical": "一键修补高危项",
        "qa.sheet.apply_all": "一键应用全部修正",
        "qa.sheet.copy_markdown": "复制质检报告",
        "qa.sheet.load_demo": "预览演示审计",

        // Banners & No-Translation States
        "qa.banner.demo": "当前为演示质检模式：已加载高风险跨境合同与 SLA 译文缺陷样本，可直接体验盲回译对比与一键热修补。",
        "qa.banner.ai_disabled": "当前未开启 AI — 仅运行零 Token 本地确定性预检。前往设置开启 AI 即可执行盲回译与深度语义审计。",
        "qa.banner.open_settings": "AI 设置",
        "qa.no_translation.title": "当前邮件尚未生成译文",
        "qa.no_translation.subtitle": "请先翻译当前邮件，质检工作室将立即校验否定极性、数字金额并生成盲回译核验。",
        "qa.no_translation.action_translate": "先执行 AI 翻译并开始质检",
        "qa.no_translation.action_demo": "加载演示合同质检样本",
        "qa.no_translation.translating": "正在生成译文…",
        "qa.error.ai_failed": "AI 深度质检请求失败（%@），已回退展示本地确定性预检结果。",
        "qa.error.patch_not_matched": "未在译文中精确匹配到原摘录，已按段落安全替换并更新。",

        // Score & Verdict
        "qa.score.title": "译文可信度",
        "qa.score.findings_count": "%lld 项发现",
        "qa.score.applied_count": "已修补 %lld 项",
        "qa.verdict.verified": "高可信度",
        "qa.verdict.review_recommended": "建议复核",
        "qa.verdict.critical_risk": "存在高危失真",

        // Local 4-Tile Deterministic Pre-Audit
        "qa.local.section_title": "零 Token 本地确定性预检",
        "qa.local.zero_token_badge": "毫秒级 · 离线可用",
        "qa.local.numeric.title": "数字 / 金额 / 日期",
        "qa.local.numeric.ok": "已核对 %lld 项 · 无缺失",
        "qa.local.numeric.missing": "疑似缺失 %lld 项：%@",
        "qa.local.polarity.title": "否定与例外极性",
        "qa.local.polarity.ok": "极性完整保留",
        "qa.local.polarity.risk": "关注第 %@ 段",
        "qa.local.collapse.title": "段落完整度",
        "qa.local.collapse.ok": "无明显截断漏段",
        "qa.local.collapse.risk": "疑似过短/漏段 第 %@ 段",
        "qa.local.glossary.title": "术语词库落地",
        "qa.local.glossary.none": "未命中启用术语",
        "qa.local.glossary.ok": "%lld 项术语已落地",
        "qa.local.glossary.missed": "未严格落地 %lld 项：%@",

        // Severities & Categories
        "qa.severity.all": "全部严重度",
        "qa.severity.critical": "高危 Critical",
        "qa.severity.warning": "警告 Warning",
        "qa.severity.info": "提示 Info",
        "qa.category.all": "全部分类",
        "qa.category.polarity_flip": "否定/极性反转",
        "qa.category.omission": "漏翻/漏段",
        "qa.category.numeric_drift": "串数/金额日期偏差",
        "qa.category.modality_shift": "义务语气偏移",
        "qa.category.glossary_drift": "术语漂移",

        // Finding Cards
        "qa.card.paragraph_badge": "第 %lld 段",
        "qa.card.source_excerpt": "原文摘录",
        "qa.card.current_translation": "当前译文",
        "qa.card.blind_backtranslation": "盲回译核验",
        "qa.card.blind_backtranslation_hint": "将当前译文直译回源语，一眼暴露静默失真",
        "qa.card.suggested_fix": "建议修正译文",
        "qa.card.apply_fix": "应用此修正",
        "qa.card.applied_badge": "已应用",
        "qa.card.lock_glossary": "锁定术语",
        "qa.card.glossary_locked_badge": "术语已锁定",
        "qa.empty.clean_title": "译文通过高保真质检",
        "qa.empty.clean_subtitle": "未检出否定漏翻、条款遗漏、数字偏差或术语漂移风险。",
        "qa.empty.filtered": "当前筛选条件下暂无质检发现。",

        // Toasts
        "qa.toast.applied_single": "已热修补第 %lld 段译文",
        "qa.toast.applied_all": "已应用 %lld 项修正并更新译文缓存",
        "qa.toast.copied_markdown": "已复制双语质检核验报告（Markdown）",
        "qa.toast.glossary_locked": "已将「%@」锁定至术语词库",
    ]
}
