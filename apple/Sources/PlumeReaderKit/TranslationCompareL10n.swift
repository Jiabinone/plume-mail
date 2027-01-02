import Foundation

/// 100%-symmetric EN / zh-Hans localization strings for the Reader Translation
/// Multi-Register Comparator, Cultural Nuance Decoder & Parallel Export Studio.
public enum TranslationCompareL10n: Sendable {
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
        "compare.trigger.help": "Compare Translation Registers, Cultural Nuance & Parallel Export",

        // Sheet Header & Sources
        "compare.title": "Register Compare & Nuance Studio",
        "compare.subtitle": "Side-by-side register diff, cultural subtext decoder, term-lock & bilingual export",
        "compare.close": "Close Compare Studio",
        "compare.target_lang": "Target",
        "compare.source.ai": "Live AI",
        "compare.source.local_fallback": "Local Baseline",

        // Controls Bar
        "compare.register_a": "Register A",
        "compare.register_b": "Register B",
        "compare.swap_registers": "Swap Register A and Register B",
        "compare.run_ai": "Run Live AI Compare",
        "compare.running_ai": "Comparing…",
        "compare.refresh_baseline": "Refresh Baseline",
        "compare.export_btn": "Export",
        "compare.export.include_nuance": "Include Cultural Nuance Notes",
        "compare.export.copy_table": "Copy Parallel Markdown Table",
        "compare.export.copy_interleaved": "Copy Interleaved Bilingual",
        "compare.export.copy_plain": "Copy Plain Text Dual",
        "compare.export.save_md": "Save Bilingual Markdown (.md)…",
        "compare.export.style.parallel_markdown_table": "Parallel Markdown Table",
        "compare.export.style.interleaved_blocks": "Interleaved Bilingual Blocks",
        "compare.export.style.plain_text_dual": "Plain Text Dual",

        // AI Disabled Banner & Errors
        "compare.ai_disabled.banner": "AI is currently off — showing deterministic register baseline & cue scan. Enable AI in Settings for live multi-register translation & nuance decoding.",
        "compare.ai_disabled.open_settings": "Open AI Settings",
        "compare.error.same_register": "Choose two different registers to compare nuanced phrasing.",
        "compare.error.empty_email": "This email has no translatable body text to compare.",
        "compare.error.live_failed": "Live AI compare failed (%@). Showing deterministic baseline.",

        // Tabs
        "compare.tab.register_diff": "Parallel Register Diff",
        "compare.tab.cultural_nuance": "Cultural Subtext & Nuance",

        // Register Diff View
        "compare.diff.only_changes": "Differences Only",
        "compare.diff.stats": "%lld / %lld segments differ",
        "compare.diff.apply_b": "Use %@ in Reader",
        "compare.diff.applied_toast": "Switched reader translation tone to %@",
        "compare.diff.subject_label": "Subject",
        "compare.diff.original_label": "Original",
        "compare.diff.segment_badge": "#%lld",
        "compare.diff.changed_badge": "Differs",
        "compare.diff.no_diffs": "Both registers render every paragraph identically for this email.",
        "compare.diff.show_all": "Show All Paragraphs",
        "compare.diff.empty": "No paragraphs available to compare.",

        // Cultural Nuance & Term-Lock View
        "compare.severity.info": "Subtext",
        "compare.severity.caution": "Caution",
        "compare.severity.critical": "High Risk",
        "compare.nuance.tone_readout": "Tone & Register Readout",
        "compare.nuance.subtext_title": "Cultural Subtext & Diplomatic Framing",
        "compare.nuance.hotspots_title": "Ambiguity & Pragmatic Hotspots",
        "compare.nuance.literal_label": "Literal",
        "compare.nuance.intent_label": "Pragmatic Intent",
        "compare.nuance.advice_label": "Reader Advice",
        "compare.nuance.empty_notes": "No high-risk idioms or diplomatic traps detected in this message.",
        "compare.terms.title": "Candidate Terms for Glossary Lock",
        "compare.terms.subtitle": "Lock domain names or clauses to enforce consistent translation across future passes",
        "compare.terms.keep_original": "Keep Original",
        "compare.terms.lock": "Lock Term",
        "compare.terms.locked": "Locked",
        "compare.terms.retranslate_btn": "Apply Glossary & Re-Translate Email",
        "compare.terms.locked_toast": "Locked \"%@\" into Glossary",
        "compare.terms.empty": "All key acronyms and proper terms in this email are already covered or none detected.",

        // Export & Toasts
        "compare.toast.copied_table": "Copied parallel Markdown table to clipboard",
        "compare.toast.copied_interleaved": "Copied interleaved bilingual draft to clipboard",
        "compare.toast.copied_plain": "Copied plain text dual draft to clipboard",
        "compare.toast.saved_file": "Saved bilingual export: %@",
        "compare.toast.save_failed": "Failed to save bilingual export: %@",
        "compare.export.meta.from": "From",
        "compare.export.meta.target": "Target Language",
        "compare.export.meta.registers": "Compared Registers",
        "compare.export.meta.subtext": "Cultural Subtext",
        "compare.export.meta.nuance_notes": "Cultural Nuance & Risk Notes",
    ]

    private static let zhHans: [String: String] = [
        // Capsule Trigger
        "compare.trigger.help": "多语体对照翻译、文化潜台词解码与双语平行导出",

        // Sheet Header & Sources
        "compare.title": "多语体对照与潜台词工作室",
        "compare.subtitle": "双语体逐段对照、文化潜台词与风险解码、术语快锁及双语平行导出",
        "compare.close": "关闭对照工作室",
        "compare.target_lang": "目标语",
        "compare.source.ai": "实时 AI",
        "compare.source.local_fallback": "本地基线",

        // Controls Bar
        "compare.register_a": "语体 A",
        "compare.register_b": "语体 B",
        "compare.swap_registers": "互换语体 A 与语体 B",
        "compare.run_ai": "运行实时 AI 对照",
        "compare.running_ai": "对照生成中…",
        "compare.refresh_baseline": "刷新本地基线",
        "compare.export_btn": "导出",
        "compare.export.include_nuance": "包含文化潜台词与风险批注",
        "compare.export.copy_table": "复制平行 Markdown 对照表",
        "compare.export.copy_interleaved": "复制交错双语正文",
        "compare.export.copy_plain": "复制纯文本双语稿",
        "compare.export.save_md": "保存为双语 Markdown (.md)…",
        "compare.export.style.parallel_markdown_table": "平行 Markdown 表格",
        "compare.export.style.interleaved_blocks": "交错双语段落",
        "compare.export.style.plain_text_dual": "纯文本双语对照",

        // AI Disabled Banner & Errors
        "compare.ai_disabled.banner": "当前未开启 AI —— 正展示本地确定性语体基线与风险词扫描；前往设置开启 AI 即可获取实时双语体译文与文化潜台词深度解码。",
        "compare.ai_disabled.open_settings": "打开 AI 设置",
        "compare.error.same_register": "请选择两种不同的语体进行细微措辞对比。",
        "compare.error.empty_email": "当前邮件没有可对照翻译的正文内容。",
        "compare.error.live_failed": "实时 AI 对照失败（%@），已回退至本地基线。",

        // Tabs
        "compare.tab.register_diff": "双语体逐段对照",
        "compare.tab.cultural_nuance": "文化潜台词与术语快锁",

        // Register Diff View
        "compare.diff.only_changes": "仅看差异段",
        "compare.diff.stats": "%lld / %lld 段存在显著措辞差异",
        "compare.diff.apply_b": "在阅读器中改用「%@」",
        "compare.diff.applied_toast": "已将阅读器翻译语体切换为「%@」",
        "compare.diff.subject_label": "主题",
        "compare.diff.original_label": "原文",
        "compare.diff.segment_badge": "第 %lld 段",
        "compare.diff.changed_badge": "存在差异",
        "compare.diff.no_diffs": "两种语体对该邮件各段落的译文表现一致。",
        "compare.diff.show_all": "显示全部段落",
        "compare.diff.empty": "暂无可供对照的邮件段落。",

        // Cultural Nuance & Term-Lock View
        "compare.severity.info": "潜台词",
        "compare.severity.caution": "需留意",
        "compare.severity.critical": "高风险",
        "compare.nuance.tone_readout": "语气与礼貌层级读数",
        "compare.nuance.subtext_title": "文化潜台词与外交辞令解码",
        "compare.nuance.hotspots_title": "歧义词句与实务风险点",
        "compare.nuance.literal_label": "字面直译",
        "compare.nuance.intent_label": "真实意图",
        "compare.nuance.advice_label": "阅读建议",
        "compare.nuance.empty_notes": "未在此邮件中检测到高风险惯用语或隐晦施压辞令。",
        "compare.terms.title": "候选术语一键入库锁定",
        "compare.terms.subtitle": "将关键专有名词或条款锁定到术语表，并在后续重译中强制统一",
        "compare.terms.keep_original": "保留原文",
        "compare.terms.lock": "锁定术语",
        "compare.terms.locked": "已锁定",
        "compare.terms.retranslate_btn": "应用术语表并重译邮件",
        "compare.terms.locked_toast": "已将“%@”锁定至术语表",
        "compare.terms.empty": "此邮件中的关键缩写与专有名词均已入库或暂无需额外锁定。",

        // Export & Toasts
        "compare.toast.copied_table": "已复制平行 Markdown 对照表到剪贴板",
        "compare.toast.copied_interleaved": "已复制交错双语正文到剪贴板",
        "compare.toast.copied_plain": "已复制纯文本双语稿到剪贴板",
        "compare.toast.saved_file": "已保存双语导出文件：%@",
        "compare.toast.save_failed": "保存双语导出文件失败：%@",
        "compare.export.meta.from": "发件人",
        "compare.export.meta.target": "目标语言",
        "compare.export.meta.registers": "对照语体",
        "compare.export.meta.subtext": "文化潜台词摘要",
        "compare.export.meta.nuance_notes": "文化潜台词与风险批注",
    ]
}
