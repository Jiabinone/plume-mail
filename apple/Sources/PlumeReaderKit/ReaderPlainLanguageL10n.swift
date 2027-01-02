import Foundation

/// 100%-symmetric EN / zh-Hans localization dictionary for the Reader AI Bilingual
/// Plain-Language Simplifier & Reading-Level Adapter Studio.
package enum ReaderPlainLanguageL10n: Sendable {
    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        // Capsule Trigger
        "plain.trigger.help": "Bilingual Plain-Language & Reading-Level Studio",
        "plain.trigger.help_dense": "Dense email detected — open Bilingual Plain-Language & Reading-Level Studio",

        // Sheet Header & Controls
        "plain.sheet.title": "Bilingual Plain-Language Studio",
        "plain.sheet.subtitle": "Adapt dense emails into 4 clarity tiers with Zero-Fact-Loss verification",
        "plain.sheet.close": "Close Plain-Language Studio",
        "plain.sheet.target_lang": "Output: %@",
        "plain.sheet.glossary_badge": "Glossary (%lld)",
        "plain.sheet.glossary_empty": "Glossary: 0",
        "plain.sheet.regenerate": "Regenerate",
        "plain.sheet.run_ai": "Simplify with AI",
        "plain.sheet.running_ai": "Simplifying…",

        // Origin Badges
        "plain.origin.ai": "AI Adapted",
        "plain.origin.demo": "Demo Sample",
        "plain.origin.local": "Local Audit",

        // Banners & Errors
        "plain.banner.demo": "Demo Mode — showing tier-calibrated bilingual simplification samples. Enable AI on real mail for live rewriting.",
        "plain.banner.ai_disabled": "AI is currently disabled — showing deterministic local readability & fact-anchor audit. Enable AI in Settings for live bilingual rewriting.",
        "plain.banner.privacy_blocked": "Privacy Lock active — cloud AI calls to %@ are paused because Local-Only translation/rewrite mode is enabled.",
        "plain.banner.open_settings": "Settings",
        "plain.error.empty_email": "This email has no readable body text to simplify.",
        "plain.error.ai_failed": "AI simplification failed (%@). Showing local audit fallback.",
        "plain.error.invalid_json": "AI response could not be parsed cleanly. Showing local audit fallback.",

        // Reading-Level Tiers
        "plain.tier.executive30s.title": "30-Sec Executive",
        "plain.tier.executive30s.subtitle": "BLUF headline + key bullets + decision callout",
        "plain.tier.executive30s.badge": "BLUF",
        "plain.tier.plainEveryday.title": "Plain Everyday",
        "plain.tier.plainEveryday.subtitle": "Short active-voice sentences without jargon",
        "plain.tier.plainEveryday.badge": "Clear",
        "plain.tier.languageLearner.title": "Graded Reader",
        "plain.tier.languageLearner.subtitle": "B1–B2 simplified prose + vocabulary cards",
        "plain.tier.languageLearner.badge": "B1–B2",
        "plain.tier.structuredTechnical.title": "Structured Tech",
        "plain.tier.structuredTechnical.subtitle": "Keeps exact terms while untangling clauses",
        "plain.tier.structuredTechnical.badge": "Exact",

        // Complexity Audit KPI Strip
        "plain.kpi.time_saved": "Time Saved",
        "plain.kpi.time_saved_value": "%llds (%llds → %llds)",
        "plain.kpi.sentence_len": "Avg Sentence",
        "plain.kpi.sentence_len_value": "%.0f → %.0f w",
        "plain.kpi.reduction": "Clarity Gain",
        "plain.kpi.reduction_value": "-%lld%%",
        "plain.kpi.facts": "Fact Guard",
        "plain.kpi.facts_value": "%lld%% (%lld/%lld)",
        "plain.kpi.facts_none": "100% (No #)",

        // Executive Brief Card
        "plain.exec.section": "Bottom-Line Brief",
        "plain.exec.decision_label": "Decision / Deadline",
        "plain.exec.readability_note": "Clarity Audit",

        // Zero-Fact-Loss Guard Card
        "plain.fact.section": "Zero-Fact-Loss Guard",
        "plain.fact.all_preserved": "All %lld extracted figures, dates & obligations preserved",
        "plain.fact.omitted_alert": "%lld source anchor(s) missing in simplified text — verify before sharing",
        "plain.fact.none_detected": "No numeric figures, percentages, currencies, or dates detected in source email.",
        "plain.fact.preserved": "Preserved",
        "plain.fact.omitted": "Omitted",
        "plain.fact.cat.currency": "Amount",
        "plain.fact.cat.percentage": "Rate",
        "plain.fact.cat.date": "Date",
        "plain.fact.cat.number": "Number",

        // Paragraph Deck
        "plain.para.section": "Original ↔ Simplified Bilingual Deck",
        "plain.para.index": "§%lld",
        "plain.para.original_label": "Original Source",
        "plain.para.simplified_label": "Simplified Output",
        "plain.para.gloss_label": "Bilingual Gloss",
        "plain.para.copy": "Copy Paragraph",
        "plain.para.copied": "Paragraph %lld copied",

        // Learner Vocabulary Cards
        "plain.vocab.section": "Vocabulary & Register Glosses",
        "plain.vocab.subtitle": "Lock key terms into your Glossary to keep future translations consistent",
        "plain.vocab.lock": "Lock to Glossary",
        "plain.vocab.locked": "Locked in Glossary",
        "plain.vocab.locked_toast": "Locked “%@” into Translation Glossary",
        "plain.vocab.example_prefix": "Context: ",

        // Local Baseline Copy
        "plain.local.headline": "Local Readability Pre-Audit Ready",
        "plain.local.decision": "Review the extracted anchors below, or enable AI to synthesize a %@ rewrite.",
        "plain.local.summary": "Detected %lld tokens across %lld paragraph(s) with %lld numeric/date anchor(s).",

        // Footer Actions
        "plain.footer.density": "%lld tokens · %lld paragraph(s)",
        "plain.footer.copy_brief": "Copy Bilingual Brief",
        "plain.footer.copied_brief": "Copied Markdown Bilingual Brief",
        "plain.footer.open_draft": "Open Draft with Brief",
        "plain.footer.opened_draft": "Opened Compose draft with simplified brief",

        // Markdown Export
        "plain.export.title": "Bilingual Plain-Language Brief",
        "plain.export.subject": "Subject",
        "plain.export.from": "From",
        "plain.export.tier": "Reading Tier",
        "plain.export.target": "Target Language",
        "plain.export.metrics": "Readability Metrics",
        "plain.export.facts": "Zero-Fact-Loss Guard",
        "plain.export.paragraphs": "Side-by-Side Simplification",
        "plain.export.vocab": "Key Vocabulary & Register",
    ]

    private static let zhHans: [String: String] = [
        // Capsule Trigger
        "plain.trigger.help": "双语降维精读与多难度改写工作室",
        "plain.trigger.help_dense": "检测到高密度长难邮件 — 打开双语降维精读与多难度改写工作室",

        // Sheet Header & Controls
        "plain.sheet.title": "双语降维精读与多难度改写工作室",
        "plain.sheet.subtitle": "将晦涩外文邮件一键改写为 4 级可读梯度，并校验关键事实零遗漏",
        "plain.sheet.close": "关闭降维精读工作室",
        "plain.sheet.target_lang": "输出语言：%@",
        "plain.sheet.glossary_badge": "术语表 (%lld)",
        "plain.sheet.glossary_empty": "术语表：0",
        "plain.sheet.regenerate": "重新生成",
        "plain.sheet.run_ai": "AI 降维改写",
        "plain.sheet.running_ai": "改写中…",

        // Origin Badges
        "plain.origin.ai": "AI 已改写",
        "plain.origin.demo": "演示样例",
        "plain.origin.local": "本地预检",

        // Banners & Errors
        "plain.banner.demo": "演示模式 — 展示 4 种阅读梯度的双语降维改写样例。在真实邮件中开启 AI 即可实时生成。",
        "plain.banner.ai_disabled": "AI 当前未开启 — 正在展示确定性本地可读性与关键事实锚点预检。前往设置开启 AI 后可执行实时改写。",
        "plain.banner.privacy_blocked": "隐私锁定已开启 — 因启用了“仅本地处理”模式，已拦截发往 %@ 的云端 AI 请求。",
        "plain.banner.open_settings": "前往设置",
        "plain.error.empty_email": "该邮件暂无可供改写的正文文本。",
        "plain.error.ai_failed": "AI 改写失败（%@），已回退至本地预检结果。",
        "plain.error.invalid_json": "AI 返回格式解析异常，已回退至本地预检结果。",

        // Reading-Level Tiers
        "plain.tier.executive30s.title": "30秒高管速览",
        "plain.tier.executive30s.subtitle": "核心结论前置 + 要点清单 + 决策/截止提示",
        "plain.tier.executive30s.badge": "BLUF",
        "plain.tier.plainEveryday.title": "日常大白话",
        "plain.tier.plainEveryday.subtitle": "拆解长难从句，用短句主动语态直白表达",
        "plain.tier.plainEveryday.badge": "通俗",
        "plain.tier.languageLearner.title": "分级双语精读",
        "plain.tier.languageLearner.subtitle": "CEFR B1–B2 简明改写 + 生词与语域卡片",
        "plain.tier.languageLearner.badge": "B1–B2",
        "plain.tier.structuredTechnical.title": "结构化专业版",
        "plain.tier.structuredTechnical.subtitle": "精确保留专业/法务术语，理顺条理层次",
        "plain.tier.structuredTechnical.badge": "精准",

        // Complexity Audit KPI Strip
        "plain.kpi.time_saved": "预计省时",
        "plain.kpi.time_saved_value": "%lld秒 (%lld秒 → %lld秒)",
        "plain.kpi.sentence_len": "平均句长",
        "plain.kpi.sentence_len_value": "%.0f → %.0f 词",
        "plain.kpi.reduction": "复杂度降幅",
        "plain.kpi.reduction_value": "-%lld%%",
        "plain.kpi.facts": "事实零遗漏",
        "plain.kpi.facts_value": "%lld%% (%lld/%lld)",
        "plain.kpi.facts_none": "100% (无数值)",

        // Executive Brief Card
        "plain.exec.section": "核心摘要（结论前置）",
        "plain.exec.decision_label": "关键决策 / 截止时间",
        "plain.exec.readability_note": "降维说明",

        // Zero-Fact-Loss Guard Card
        "plain.fact.section": "零事实遗漏守卫",
        "plain.fact.all_preserved": "已完整保留原文全部 %lld 处关键数字、日期与金额",
        "plain.fact.omitted_alert": "简化文本中缺失 %lld 处原文关键锚点 — 转发前请人工复核",
        "plain.fact.none_detected": "原文未检测到需要强守卫的数字、百分比、金额或日期锚点。",
        "plain.fact.preserved": "已保留",
        "plain.fact.omitted": "疑似遗漏",
        "plain.fact.cat.currency": "金额",
        "plain.fact.cat.percentage": "比例",
        "plain.fact.cat.date": "日期",
        "plain.fact.cat.number": "数值",

        // Paragraph Deck
        "plain.para.section": "原文 ↔ 降维双语对照",
        "plain.para.index": "第%lld段",
        "plain.para.original_label": "原文段落",
        "plain.para.simplified_label": "降维改写",
        "plain.para.gloss_label": "双语对照参考",
        "plain.para.copy": "复制本段",
        "plain.para.copied": "已复制第 %lld 段改写内容",

        // Learner Vocabulary Cards
        "plain.vocab.section": "重点词汇与语域注释",
        "plain.vocab.subtitle": "一键锁定进个人术语表，确保后续邮件翻译始终保持一致",
        "plain.vocab.lock": "锁定到术语表",
        "plain.vocab.locked": "已锁定在术语表",
        "plain.vocab.locked_toast": "已将“%@”锁定至翻译术语表",
        "plain.vocab.example_prefix": "原文语境：",

        // Local Baseline Copy
        "plain.local.headline": "本地可读性与事实锚点预检就绪",
        "plain.local.decision": "请先核对下方提取的关键事实锚点，或开启 AI 一键生成「%@」改写。",
        "plain.local.summary": "共检测到 %lld 个词元、%lld 个自然段，以及 %lld 处关键数字/日期锚点。",

        // Footer Actions
        "plain.footer.density": "%lld 词元 · %lld 段",
        "plain.footer.copy_brief": "复制双语简报",
        "plain.footer.copied_brief": "已复制 Markdown 双语简报",
        "plain.footer.open_draft": "生成转发/回复草稿",
        "plain.footer.opened_draft": "已将降维简报填入新邮件草稿",

        // Markdown Export
        "plain.export.title": "双语降维精读简报",
        "plain.export.subject": "邮件主题",
        "plain.export.from": "发件人",
        "plain.export.tier": "阅读难度层级",
        "plain.export.target": "目标语言",
        "plain.export.metrics": "可读性指标",
        "plain.export.facts": "零事实遗漏核验",
        "plain.export.paragraphs": "逐段双语降维对照",
        "plain.export.vocab": "核心词汇与术语注释",
    ]
}
