import Foundation
import PlumeModels

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Compose Quoted-Thread AI Bilingual Context Condenser & Clean-Reply Studio.
public enum ComposeQuoteAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "quote_ai.drawer.title": "AI Context Condenser",
        "quote_ai.drawer.multilingual_badge": "Multilingual",
        "quote_ai.drawer.est_savings_fmt": "~%lld%% shorter",
        "quote_ai.drawer.no_quote_hint": "Detect EN/JA/ZH reply chains automatically and condense them into a bilingual prior-context brief.",
        "quote_ai.drawer.load_demo_multilingual": "Load EN·JA·ZH Demo Thread",
        "quote_ai.drawer.facts_fmt": "%lld key facts",
        "quote_ai.drawer.depth_fmt": "Depth %lld",
        "quote_ai.drawer.disclaimer_tag": "Legal notice",
        "quote_ai.drawer.open_studio": "Open Bilingual Condenser Studio",
        "quote_ai.drawer.open_studio_help": "Condense the quoted tail into a bilingual context brief while keeping your fresh reply untouched",

        "quote_ai.mode.executive_recap.title": "Executive Recap",
        "quote_ai.mode.executive_recap.short": "Exec Recap",
        "quote_ai.mode.executive_recap.subtitle": "Distill nested replies into 3–5 chronological decision bullets",
        "quote_ai.mode.bilingual_handoff.title": "Bilingual Handoff",
        "quote_ai.mode.bilingual_handoff.short": "Bilingual",
        "quote_ai.mode.bilingual_handoff.subtitle": "Dual-language Prior Context Summary for cross-border CC onboarding",
        "quote_ai.mode.commitments_ledger.title": "Commitments Ledger",
        "quote_ai.mode.commitments_ledger.short": "Ledger",
        "quote_ai.mode.commitments_ledger.subtitle": "Preserve every confirmed amount, deadline, owner, and ticket ID",
        "quote_ai.mode.clean_with_bilingual_notice.title": "Clean + Bilingual Notice",
        "quote_ai.mode.clean_with_bilingual_notice.short": "Clean + Legal",
        "quote_ai.mode.clean_with_bilingual_notice.subtitle": "Condense thread noise and keep a crisp 1-line bilingual confidentiality footnote",

        "quote_ai.sheet.title": "Quoted-Thread AI Bilingual Condenser Studio",
        "quote_ai.sheet.subtitle": "Distill multilingual reply chains cleanly while locking your top reply and preserving hard facts",
        "quote_ai.sheet.target_lang": "Target Language",
        "quote_ai.sheet.regenerate": "Regenerate",
        "quote_ai.sheet.condensing": "Condensing…",
        "quote_ai.sheet.done": "Done",

        "quote_ai.badge.glossary_locked_fmt": "%lld glossary terms locked",
        "quote_ai.badge.glossary_none": "No glossary locks",
        "quote_ai.badge.cached": "Cached 6h",
        "quote_ai.badge.live_local_fmt": "Local AI · %@",
        "quote_ai.badge.live_cloud_fmt": "Cloud AI · %@",
        "quote_ai.badge.demo": "Demo Mode",
        "quote_ai.badge.local_fallback": "Local Extractive",

        "quote_ai.telemetry.title": "Thread Compression & Boundary Telemetry",
        "quote_ai.telemetry.chars_fmt": "%lld → %lld chars",
        "quote_ai.telemetry.reduction_fmt": "-%lld%% noise",
        "quote_ai.telemetry.langs_fmt": "Languages: %@",
        "quote_ai.telemetry.depth_fmt": "Max depth %lld",
        "quote_ai.telemetry.fresh_locked_fmt": "Top %lld lines locked",

        "quote_ai.fact_guard.none": "Fact Guard · No hard tokens",
        "quote_ai.fact_guard.passed_fmt": "Fact Guard · %lld/%lld preserved",
        "quote_ai.fact_guard.missing_fmt": "Fact Guard · %lld missing",
        "quote_ai.fact_guard.missing_list_prefix": "Missing tokens to verify: %@",

        "quote_ai.insights.headline_title": "Context Headline",
        "quote_ai.insights.decisions_title": "Confirmed Decisions",
        "quote_ai.insights.questions_title": "Open Questions / Next Actions",
        "quote_ai.insights.legal_title": "Distilled Bilingual Confidentiality Footnote",
        "quote_ai.insights.include_legal": "Include footnote",

        "quote_ai.editor.condensed_title": "Condensed Prior-Context Block (Editable)",
        "quote_ai.editor.parallel_title": "Parallel Bilingual Mirror (Editable)",
        "quote_ai.editor.include_parallel": "Include parallel mirror on apply",
        "quote_ai.editor.char_count_fmt": "%lld chars",

        "quote_ai.back.title": "Back-Translation Verification",
        "quote_ai.back.refresh": "Refresh Back-Translation",
        "quote_ai.back.loading": "Verifying meaning in your UI language…",
        "quote_ai.back.empty_hint": "Click Refresh Back-Translation to verify cross-language accuracy before sending.",

        "quote_ai.original.toggle_title_fmt": "Original Quoted Tail (%lld lines · %lld chars) — Protected Boundary Reference",

        "quote_ai.banner.privacy_title": "Cloud AI Blocked by Compose Privacy Lock",
        "quote_ai.banner.privacy_subtitle": "Disable 'Local-only AI for Compose' or switch to a local endpoint to run live Responses condensation.",
        "quote_ai.banner.disabled_title": "AI Assistant Not Enabled",
        "quote_ai.banner.disabled_subtitle": "Enable AI in Settings to run live Responses API condensation, or use local extractive condensation.",
        "quote_ai.banner.open_settings": "Open AI Settings",
        "quote_ai.error.prefix_fmt": "Condensation error: %@",

        "quote_ai.empty.title": "No Quoted Reply Tail Detected",
        "quote_ai.empty.subtitle": "Add or reply to an email thread (On ... wrote:, -----Original Message-----, or > quotes) to condense prior context.",
        "quote_ai.empty.load_demo": "Load Multilingual Demo Thread (EN · JA · ZH)",
        "quote_ai.loading": "Condensing multilingual reply chain…",

        "quote_ai.footer.boundary_note_fmt": "Top reply (%lld lines) stays 100%% untouched",
        "quote_ai.footer.undo": "Undo Replace",
        "quote_ai.footer.copy": "Copy Summary",
        "quote_ai.footer.copied": "Copied",
        "quote_ai.footer.apply": "Apply & Replace Quoted Tail",

        "quote_ai.tail.header_fmt": "----- Prior Context Summary (%@) -----",
        "quote_ai.tail.parallel_header": "[Parallel Bilingual Mirror]",
    ]

    public static let zhHansTable: [String: String] = [
        "quote_ai.drawer.title": "AI 语境浓缩工作室",
        "quote_ai.drawer.multilingual_badge": "多语种链",
        "quote_ai.drawer.est_savings_fmt": "可精简 ~%lld%%",
        "quote_ai.drawer.no_quote_hint": "自动识别英/日/中混杂引用链，浓缩为边界安全的双语前情提要。",
        "quote_ai.drawer.load_demo_multilingual": "载入英·日·中演示引用链",
        "quote_ai.drawer.facts_fmt": "%lld 项硬事实",
        "quote_ai.drawer.depth_fmt": "%lld 层嵌套",
        "quote_ai.drawer.disclaimer_tag": "含保密声明",
        "quote_ai.drawer.open_studio": "打开双语浓缩工作室",
        "quote_ai.drawer.open_studio_help": "在不触碰上方新写正文的前提下，将引用尾部浓缩为双语前情提要",

        "quote_ai.mode.executive_recap.title": "高管精简摘要",
        "quote_ai.mode.executive_recap.short": "高管摘要",
        "quote_ai.mode.executive_recap.subtitle": "将多层往来邮件压缩为 3–5 条按时间排列的决议与待决事项",
        "quote_ai.mode.bilingual_handoff.title": "双语交接摘要",
        "quote_ai.mode.bilingual_handoff.short": "双语交接",
        "quote_ai.mode.bilingual_handoff.subtitle": "生成目标语种 + 原语种对照前情提要，专治跨国转发与新抄送",
        "quote_ai.mode.commitments_ledger.title": "承诺与数字台账",
        "quote_ai.mode.commitments_ledger.short": "数字台账",
        "quote_ai.mode.commitments_ledger.subtitle": "逐字锁定已确认金额、日期、负责人与单号，彻底剥离寒暄",
        "quote_ai.mode.clean_with_bilingual_notice.title": "清爽保留双语声明",
        "quote_ai.mode.clean_with_bilingual_notice.short": "精简+双语声明",
        "quote_ai.mode.clean_with_bilingual_notice.subtitle": "浓缩长引用同时自动提炼 1 行规范双语保密脚注，不误删法务提示",

        "quote_ai.sheet.title": "写信引用链 AI 双语语境浓缩工作室",
        "quote_ai.sheet.subtitle": "锁死上方新回复正文，将底部多语种引用链浓缩为高保真双语前情提要",
        "quote_ai.sheet.target_lang": "目标输出语种",
        "quote_ai.sheet.regenerate": "重新浓缩",
        "quote_ai.sheet.condensing": "浓缩中…",
        "quote_ai.sheet.done": "完成",

        "quote_ai.badge.glossary_locked_fmt": "已锁定 %lld 条术语",
        "quote_ai.badge.glossary_none": "未启用术语锁",
        "quote_ai.badge.cached": "6h 缓存命中",
        "quote_ai.badge.live_local_fmt": "本地 AI · %@",
        "quote_ai.badge.live_cloud_fmt": "云端 AI · %@",
        "quote_ai.badge.demo": "演示模式",
        "quote_ai.badge.local_fallback": "本地提取浓缩",

        "quote_ai.telemetry.title": "引用压缩与边界保护遥测",
        "quote_ai.telemetry.chars_fmt": "%lld → %lld 字符",
        "quote_ai.telemetry.reduction_fmt": "降噪 -%lld%%",
        "quote_ai.telemetry.langs_fmt": "语种：%@",
        "quote_ai.telemetry.depth_fmt": "最大 %lld 层引用",
        "quote_ai.telemetry.fresh_locked_fmt": "上方 %lld 行已锁定",

        "quote_ai.fact_guard.none": "事实守卫 · 无硬数据",
        "quote_ai.fact_guard.passed_fmt": "事实守卫 · %lld/%lld 完整保留",
        "quote_ai.fact_guard.missing_fmt": "事实守卫 · 遗漏 %lld 项",
        "quote_ai.fact_guard.missing_list_prefix": "请核对可能遗漏的事实：%@",

        "quote_ai.insights.headline_title": "语境核心摘要",
        "quote_ai.insights.decisions_title": "已确认决议",
        "quote_ai.insights.questions_title": "待决问题 / 下一步",
        "quote_ai.insights.legal_title": "提炼后的双语保密脚注",
        "quote_ai.insights.include_legal": "应用时附带脚注",

        "quote_ai.editor.condensed_title": "浓缩前情提要块（可微调）",
        "quote_ai.editor.parallel_title": "双语平行对照块（可微调）",
        "quote_ai.editor.include_parallel": "应用时附带双语对照块",
        "quote_ai.editor.char_count_fmt": "%lld 字符",

        "quote_ai.back.title": "回译语义核验",
        "quote_ai.back.refresh": "刷新回译核验",
        "quote_ai.back.loading": "正在回译为界面语言以核验语义…",
        "quote_ai.back.empty_hint": "点击「刷新回译核验」，发信前确认跨语种前情提要无歧义。",

        "quote_ai.original.toggle_title_fmt": "原始引用尾部对照（%lld 行 · %lld 字符）— 边界已保护",

        "quote_ai.banner.privacy_title": "写信隐私锁已阻止云端 AI 请求",
        "quote_ai.banner.privacy_subtitle": "如需调用云端 Responses API 浓缩，请关闭「仅本地 AI 翻译」或切换为本地模型端点。",
        "quote_ai.banner.disabled_title": "尚未启用 AI 助手",
        "quote_ai.banner.disabled_subtitle": "在设置中开启 AI 后可调用 Responses API 深度浓缩，当前可使用本地提取浓缩。",
        "quote_ai.banner.open_settings": "打开 AI 设置",
        "quote_ai.error.prefix_fmt": "浓缩失败：%@",

        "quote_ai.empty.title": "未检测到回复引用链",
        "quote_ai.empty.subtitle": "当正文下方包含历史回复引用（如「在 ... 写道：」「-----原始邮件-----」或「>」引用）时，即可在此浓缩。",
        "quote_ai.empty.load_demo": "载入多语种演示引用链（英·日·中）",
        "quote_ai.loading": "正在解析并浓缩多语种引用链…",

        "quote_ai.footer.boundary_note_fmt": "顶部新回复（%lld 行）100%% 保持原样",
        "quote_ai.footer.undo": "撤销替换",
        "quote_ai.footer.copy": "复制摘要",
        "quote_ai.footer.copied": "已复制",
        "quote_ai.footer.apply": "应用并替换引用尾部",

        "quote_ai.tail.header_fmt": "----- 前情提要（%@）-----",
        "quote_ai.tail.parallel_header": "[双语对照摘要]",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: arguments)
    }
}
