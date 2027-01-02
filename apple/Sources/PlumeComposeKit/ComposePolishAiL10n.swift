import Foundation
import PlumeModels

public enum ComposePolishAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.polish_studio.menu.open": "Compare Styles & Diff Studio…",
        "compose.polish_studio.preview.compare_3": "Compare 3 Styles",

        "polish_studio.diff.mode.clean": "Clean",
        "polish_studio.diff.mode.diff": "Diff",
        "polish_studio.diff.delta.even": "0% words",
        "polish_studio.diff.delta.fmt": "%@%lld%% words",
        "polish_studio.diff.streaming_hint": "Diff & Fact-Guard ready when streaming completes",

        "polish_studio.fact_guard.all_preserved": "All %lld facts preserved",
        "polish_studio.fact_guard.clean_none": "Fact-Guard: Clean",
        "polish_studio.fact_guard.warning_fmt": "%lld facts changed/missing",
        "polish_studio.fact_guard.missing_detail": "Verify missing or altered facts:",
        "polish_studio.fact_guard.preserved_detail": "Preserved facts:",

        "polish_studio.fact_kind.number": "Number",
        "polish_studio.fact_kind.currency": "Currency",
        "polish_studio.fact_kind.date": "Date",
        "polish_studio.fact_kind.percentage": "Percent",
        "polish_studio.fact_kind.email": "Email",
        "polish_studio.fact_kind.url": "URL",

        "polish_studio.constraint.under_120_words": "Under 120 words",
        "polish_studio.constraint.preserve_bullets": "Keep bullet structure",
        "polish_studio.constraint.add_clear_cta": "Add clear CTA",
        "polish_studio.constraint.soften_pushback": "Soften pushback",
        "polish_studio.constraint.preserve_exact_numbers": "Preserve exact numbers",

        "polish_studio.target.keep_original": "Keep Original",
        "polish_studio.target.label": "Output Language",

        "polish_studio.variant.executive_concise.title": "Executive Concise",
        "polish_studio.variant.executive_concise.subtitle": "Tight, high-signal, bottom-line first",
        "polish_studio.variant.warm_diplomatic.title": "Warm Diplomatic",
        "polish_studio.variant.warm_diplomatic.subtitle": "Collaborative, respectful, relationship-safe",
        "polish_studio.variant.firm_and_clear.title": "Firm & Clear",
        "polish_studio.variant.firm_and_clear.subtitle": "Direct boundaries with crisp accountability",

        "polish_studio.sheet.title": "AI Polish Diff & Bilingual Variants Studio",
        "polish_studio.sheet.subtitle": "Compare 3 tailored tones with word-level diff, Fact-Guard audit, and native back-gloss.",
        "polish_studio.sheet.include_subject": "Include Subject",
        "polish_studio.sheet.generate": "Generate 3 Styles",
        "polish_studio.sheet.regenerate": "Regenerate",
        "polish_studio.sheet.generating": "Generating…",
        "polish_studio.sheet.close": "Close",
        "polish_studio.sheet.custom_placeholder": "Optional extra instruction (e.g., sound upbeat for Q3 kickoff, keep USD)…",
        "polish_studio.sheet.constraints_label": "Constraints",
        "polish_studio.sheet.loading": "Crafting 3 tone variants & auditing critical facts…",
        "polish_studio.sheet.elapsed_ms": "%lld ms",

        "polish_studio.badge.demo": "Demo Studio",
        "polish_studio.badge.local_ai": "Local AI · %@",
        "polish_studio.badge.cloud_ai": "Cloud AI · %@",
        "polish_studio.badge.glossary_locked": "%lld Glossary Locked",

        "polish_studio.banner.privacy_title": "Cloud AI blocked by Local-Only Privacy",
        "polish_studio.banner.privacy_subtitle": "Showing deterministic offline demo variants. Switch to a local endpoint or adjust Settings → Privacy.",
        "polish_studio.banner.disabled_title": "AI Engine Not Configured",
        "polish_studio.banner.disabled_subtitle": "Enable an AI provider in Settings → AI for live multi-variant generation.",
        "polish_studio.banner.open_settings": "AI Settings",
        "polish_studio.banner.error_prefix": "Generation failed: %@",

        "polish_studio.empty.title": "Start with a Draft to Compare 3 Polish Styles",
        "polish_studio.empty.subtitle": "Type a subject or body in Compose, or load a sample bilingual draft with dates & figures.",
        "polish_studio.empty.load_demo": "Load Sample Draft",

        "polish_studio.card.subject_label": "Subject",
        "polish_studio.card.rationale_label": "Tone Rationale",
        "polish_studio.card.back_gloss_title": "Native Back-Gloss Verification",
        "polish_studio.card.back_gloss_subtitle": "Verify exact nuance in your language before sending",

        "polish_studio.footer.signature_note": "Email signature preserved safely outside AI edits.",
        "polish_studio.action.apply_both": "Apply Subject + Body",
        "polish_studio.action.apply_body": "Body Only",
        "polish_studio.action.apply_subject": "Subject Only",
        "polish_studio.action.copy": "Copy",
        "polish_studio.action.copied": "Copied",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.polish_studio.menu.open": "多风格对比与词级 Diff 工作室…",
        "compose.polish_studio.preview.compare_3": "对比 3 种风格",

        "polish_studio.diff.mode.clean": "纯净",
        "polish_studio.diff.mode.diff": "对比 Diff",
        "polish_studio.diff.delta.even": "字数持平",
        "polish_studio.diff.delta.fmt": "%@%lld%% 篇幅",
        "polish_studio.diff.streaming_hint": "流式生成结束后自动启用词级 Diff 与事实守卫",

        "polish_studio.fact_guard.all_preserved": "全部 %lld 项关键事实完整保留",
        "polish_studio.fact_guard.clean_none": "事实守卫：完整",
        "polish_studio.fact_guard.warning_fmt": "%lld 项关键事实变动或缺失",
        "polish_studio.fact_guard.missing_detail": "请核对以下变动的数字、日期或链接：",
        "polish_studio.fact_guard.preserved_detail": "已核验保留的关键事实：",

        "polish_studio.fact_kind.number": "数字",
        "polish_studio.fact_kind.currency": "金额",
        "polish_studio.fact_kind.date": "日期",
        "polish_studio.fact_kind.percentage": "百分比",
        "polish_studio.fact_kind.email": "邮箱",
        "polish_studio.fact_kind.url": "链接",

        "polish_studio.constraint.under_120_words": "控制在 120 词内",
        "polish_studio.constraint.preserve_bullets": "保留列表结构",
        "polish_studio.constraint.add_clear_cta": "补充明确下一步",
        "polish_studio.constraint.soften_pushback": "委婉缓冲拒绝",
        "polish_studio.constraint.preserve_exact_numbers": "严格保留数字日期",

        "polish_studio.target.keep_original": "保持原文语言",
        "polish_studio.target.label": "输出语言",

        "polish_studio.variant.executive_concise.title": "高管精炼",
        "polish_studio.variant.executive_concise.subtitle": "结论前置 · 极简高信息密度",
        "polish_studio.variant.warm_diplomatic.title": "温和得体",
        "polish_studio.variant.warm_diplomatic.subtitle": "协作礼貌 · 兼顾关系温度",
        "polish_studio.variant.firm_and_clear.title": "坚定明确",
        "polish_studio.variant.firm_and_clear.subtitle": "边界清晰 · 明确责任与节点",

        "polish_studio.sheet.title": "AI 润色 Diff 对比与跨语种工作室",
        "polish_studio.sheet.subtitle": "一次生成 3 种商务风格，支持词级 Diff 标色、事实守卫核验与母语回译对照。",
        "polish_studio.sheet.include_subject": "同时润色主题",
        "polish_studio.sheet.generate": "生成 3 种风格",
        "polish_studio.sheet.regenerate": "重新生成",
        "polish_studio.sheet.generating": "生成中…",
        "polish_studio.sheet.close": "关闭",
        "polish_studio.sheet.custom_placeholder": "可选补充指令（如：保持美元币种、语气更积极…）",
        "polish_studio.sheet.constraints_label": "约束条件",
        "polish_studio.sheet.loading": "正在生成 3 种风格并逐项校验数字、日期与链接…",
        "polish_studio.sheet.elapsed_ms": "%lld ms",

        "polish_studio.badge.demo": "演示工作室",
        "polish_studio.badge.local_ai": "本地 AI · %@",
        "polish_studio.badge.cloud_ai": "云端 AI · %@",
        "polish_studio.badge.glossary_locked": "锁定 %lld 条术语",

        "polish_studio.banner.privacy_title": "仅本地隐私策略已拦截云端 AI",
        "polish_studio.banner.privacy_subtitle": "当前展示离线演示对比结果；可在「设置 → 隐私」或「设置 → AI」切换本地模型。",
        "polish_studio.banner.disabled_title": "尚未配置 AI 引擎",
        "polish_studio.banner.disabled_subtitle": "请在「设置 → AI」启用模型以使用实时多风格跨语种润色。",
        "polish_studio.banner.open_settings": "AI 设置",
        "polish_studio.banner.error_prefix": "生成失败：%@",

        "polish_studio.empty.title": "输入草稿即可对比 3 种润色风格",
        "polish_studio.empty.subtitle": "请先在写信窗口输入主题或正文，或加载含日期与金额的示例草稿。",
        "polish_studio.empty.load_demo": "加载示例草稿",

        "polish_studio.card.subject_label": "润色后主题",
        "polish_studio.card.rationale_label": "风格调整说明",
        "polish_studio.card.back_gloss_title": "母语语义回译核验",
        "polish_studio.card.back_gloss_subtitle": "发送前确认跨语种表达与真实原意一致",

        "polish_studio.footer.signature_note": "邮件签名档已安全隔离保留，不会被改写。",
        "polish_studio.action.apply_both": "应用主题 + 正文",
        "polish_studio.action.apply_body": "仅应用正文",
        "polish_studio.action.apply_subject": "仅应用主题",
        "polish_studio.action.copy": "复制",
        "polish_studio.action.copied": "已复制",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
