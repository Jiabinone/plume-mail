import Foundation
import PlumeModels

public enum ComposeClarityAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "clarity_ai.popover.cta_title": "AI Executive & Bilingual Studio",
        "clarity_ai.popover.cta_subtitle": "Cut fluff ~40%, soften cross-cultural tone, or mirror bilingually with Fact Guard.",
        "clarity_ai.popover.cta_button": "AI Clarity & Bilingual Rewriter",

        "clarity_ai.preset.executive_bluf.title": "Executive BLUF",
        "clarity_ai.preset.executive_bluf.subtitle": "Cut ~40% · Bottom-line up front",
        "clarity_ai.preset.cross_cultural_diplomacy.title": "Cultural Diplomacy",
        "clarity_ai.preset.cross_cultural_diplomacy.subtitle": "High-context polite business tone",
        "clarity_ai.preset.plain_global.title": "Plain Global",
        "clarity_ai.preset.plain_global.subtitle": "Clear prose · Zero idioms or jargon",
        "clarity_ai.preset.bilingual_mirror.title": "Bilingual Mirror",
        "clarity_ai.preset.bilingual_mirror.subtitle": "Tight primary + parallel translation",

        "clarity_ai.sheet.title": "AI Clarity & Bilingual Executive Studio",
        "clarity_ai.sheet.subtitle": "Rewrite for brevity, cross-cultural diplomacy, and bilingual clarity with deterministic Fact Guard.",
        "clarity_ai.sheet.target_lang": "Target language",
        "clarity_ai.sheet.regenerate": "Regenerate",
        "clarity_ai.sheet.rewriting": "Rewriting…",
        "clarity_ai.sheet.done": "Close",

        "clarity_ai.badge.live_local": "Local AI · %@",
        "clarity_ai.badge.live_cloud": "Cloud AI · %@",
        "clarity_ai.badge.demo": "Demo Studio",
        "clarity_ai.badge.cached": "Cached · 6h",
        "clarity_ai.badge.glossary_locked": "%lld Glossary Locked",
        "clarity_ai.badge.glossary_none": "0 Glossary Terms",

        "clarity_ai.privacy.blocked_title": "Cloud AI blocked by Local-Only Privacy",
        "clarity_ai.privacy.blocked_subtitle": "Showing deterministic offline preview. Allow cloud AI or configure a local endpoint in Settings → AI.",
        "clarity_ai.disabled.title": "AI Engine Not Configured",
        "clarity_ai.disabled.subtitle": "Enable an AI provider in Settings → AI for live Responses API rewrites, or preview offline demo mode.",
        "clarity_ai.disabled.open_settings": "AI Settings",
        "clarity_ai.empty.title": "Ready for Executive Clarity Rewrite",
        "clarity_ai.empty.subtitle": "Write a draft in Compose first, or load a sample executive draft to preview all 4 modes.",
        "clarity_ai.empty.load_demo": "Load Sample Draft",
        "clarity_ai.loading": "Structuring executive clarity & verifying facts…",
        "clarity_ai.error.prefix": "Rewrite failed: %@",

        "clarity_ai.telemetry.title": "Before → After Clarity Telemetry",
        "clarity_ai.telemetry.grade_transition": "%@ → %@",
        "clarity_ai.telemetry.volume_delta": "%lld%% volume",
        "clarity_ai.telemetry.volume_even": "0% change",
        "clarity_ai.telemetry.read_saved": "-%@ saved",
        "clarity_ai.telemetry.read_time_fmt": "%@ → %@",
        "clarity_ai.telemetry.words_cjk_fmt": "%lldw · %lld CJK",

        "clarity_ai.fact_guard.clean": "Fact Guard: %lld/%lld intact",
        "clarity_ai.fact_guard.none": "Fact Guard: Clean",
        "clarity_ai.fact_guard.warning": "Fact Guard: %lld missing",
        "clarity_ai.fact_guard.missing_prefix": "Verify missing tokens: %@",

        "clarity_ai.editor.subject_label": "Rewritten Subject",
        "clarity_ai.editor.subject_placeholder": "Concise subject line",
        "clarity_ai.editor.body_label": "Rewritten Body",
        "clarity_ai.editor.char_count": "%lld chars",

        "clarity_ai.insights.changes_title": "Clarity Improvements",
        "clarity_ai.insights.jargon_title": "Jargon & Idiom Notes",
        "clarity_ai.insights.cultural_tip_title": "Cross-Cultural Tip",

        "clarity_ai.bilingual.title": "Bilingual Parallel Mirror",
        "clarity_ai.bilingual.empty_hint": "Switch to Bilingual Mirror or another target language to generate a side-by-side executive translation.",
        "clarity_ai.back.title": "Back-Translation Verification",
        "clarity_ai.back.refresh": "Refresh Back-Translation",
        "clarity_ai.back.loading": "Verifying meaning in your native language…",
        "clarity_ai.back.empty_hint": "Click Refresh Back-Translation to double-check nuance before sending.",

        "clarity_ai.footer.signature_note": "Signature block preserved safely outside rewrite.",
        "clarity_ai.action.undo": "Undo Apply",
        "clarity_ai.action.copy": "Copy",
        "clarity_ai.action.copied": "Copied",
        "clarity_ai.action.insert_bilingual": "Insert Bilingual Parallel",
        "clarity_ai.action.apply": "Apply to Draft",
    ]

    public static let zhHansTable: [String: String] = [
        "clarity_ai.popover.cta_title": "AI 高管精简与双语润色工作台",
        "clarity_ai.popover.cta_subtitle": "一键精简 ~40% 冗余、调校跨文化商务礼仪，并用事实守卫校验数字与链接。",
        "clarity_ai.popover.cta_button": "AI 清晰度与双语改写",

        "clarity_ai.preset.executive_bluf.title": "高管结论先行",
        "clarity_ai.preset.executive_bluf.subtitle": "精简约 40% · 首句直给结论与诉求",
        "clarity_ai.preset.cross_cultural_diplomacy.title": "跨文化得体礼仪",
        "clarity_ai.preset.cross_cultural_diplomacy.subtitle": "高语境委婉得体 · 适配国际收件人",
        "clarity_ai.preset.plain_global.title": "简明国际商务",
        "clarity_ai.preset.plain_global.subtitle": "消除俚语长难句 · 非母语秒懂",
        "clarity_ai.preset.bilingual_mirror.title": "双语平行对照",
        "clarity_ai.preset.bilingual_mirror.subtitle": "精简主稿 + 目标语言平行译文",

        "clarity_ai.sheet.title": "AI 清晰度与双语高管改写工作台",
        "clarity_ai.sheet.subtitle": "面向高管扫读、跨文化外交礼仪与双语发信的结构化改写，内置事实完整性校验。",
        "clarity_ai.sheet.target_lang": "目标语言",
        "clarity_ai.sheet.regenerate": "重新改写",
        "clarity_ai.sheet.rewriting": "改写中…",
        "clarity_ai.sheet.done": "关闭",

        "clarity_ai.badge.live_local": "本地 AI · %@",
        "clarity_ai.badge.live_cloud": "云端 AI · %@",
        "clarity_ai.badge.demo": "演示工作台",
        "clarity_ai.badge.cached": "已缓存 · 6h",
        "clarity_ai.badge.glossary_locked": "已锁定 %lld 条术语",
        "clarity_ai.badge.glossary_none": "未启用术语表",

        "clarity_ai.privacy.blocked_title": "仅本地隐私策略已拦截云端 AI",
        "clarity_ai.privacy.blocked_subtitle": "当前仅展示离线示例；如需实时改写，请在「设置 → AI」切换本地模型或允许云端。",
        "clarity_ai.disabled.title": "尚未启用 AI 引擎",
        "clarity_ai.disabled.subtitle": "请在「设置 → AI」配置模型接口以启用 Responses API 实时改写，或使用演示数据预览。",
        "clarity_ai.disabled.open_settings": "AI 设置",
        "clarity_ai.empty.title": "准备就绪，等待草稿输入",
        "clarity_ai.empty.subtitle": "请先在写信窗口输入主题或正文，或加载示例高管草稿体验 4 种改写模式。",
        "clarity_ai.empty.load_demo": "加载示例草稿",
        "clarity_ai.loading": "正在重构高管简报结构并校验关键事实…",
        "clarity_ai.error.prefix": "改写失败：%@",

        "clarity_ai.telemetry.title": "改写前后可读性对比",
        "clarity_ai.telemetry.grade_transition": "%@ → %@",
        "clarity_ai.telemetry.volume_delta": "篇幅 %lld%%",
        "clarity_ai.telemetry.volume_even": "篇幅持平",
        "clarity_ai.telemetry.read_saved": "节省 %@",
        "clarity_ai.telemetry.read_time_fmt": "%@ → %@",
        "clarity_ai.telemetry.words_cjk_fmt": "%lld 词 · %lld 字",

        "clarity_ai.fact_guard.clean": "事实守卫：%lld/%lld 项完整",
        "clarity_ai.fact_guard.none": "事实守卫：完整",
        "clarity_ai.fact_guard.warning": "事实守卫：缺失 %lld 项",
        "clarity_ai.fact_guard.missing_prefix": "请核对可能遗漏的关键项：%@",

        "clarity_ai.editor.subject_label": "改写后主题",
        "clarity_ai.editor.subject_placeholder": "简明邮件主题",
        "clarity_ai.editor.body_label": "改写后正文",
        "clarity_ai.editor.char_count": "%lld 字符",

        "clarity_ai.insights.changes_title": "清晰度优化要点",
        "clarity_ai.insights.jargon_title": "术语与俚语替换说明",
        "clarity_ai.insights.cultural_tip_title": "跨文化沟通提示",

        "clarity_ai.bilingual.title": "双语平行对照稿",
        "clarity_ai.bilingual.empty_hint": "选择「双语平行对照」或切换其他目标语言，即可同步生成侧边对照译文。",
        "clarity_ai.back.title": "母语回译核验",
        "clarity_ai.back.refresh": "刷新回译核验",
        "clarity_ai.back.loading": "正在回译为您的母语以核对语气与原意…",
        "clarity_ai.back.empty_hint": "点击「刷新回译核验」，发送前确认跨语言语气与细节无偏差。",

        "clarity_ai.footer.signature_note": "签名档已安全隔离保留在改写范围之外。",
        "clarity_ai.action.undo": "撤销应用",
        "clarity_ai.action.copy": "复制",
        "clarity_ai.action.copied": "已复制",
        "clarity_ai.action.insert_bilingual": "插入双语平行版",
        "clarity_ai.action.apply": "应用到草稿",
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
