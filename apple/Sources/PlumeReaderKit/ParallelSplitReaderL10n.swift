import Foundation

/// Complete EN / ZH-Hans symmetric localization catalog for the Side-by-Side Bilingual Split Studio.
public enum ParallelSplitReaderL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static let allKeys: [String] = Array(enTable.keys).sorted()

    public static let enTable: [String: String] = [
        "split.menu.open": "Side-by-Side Split Reader…",
        "split.title": "Side-by-Side Bilingual Split Studio",
        "split.subtitle": "Synchronized paragraph alignment, streaming sentence nuance audit & live register rewrite.",
        "split.close": "Close Split Studio",
        "split.demo_badge": "Demo Studio",
        "split.kpi.paragraphs": "%lld paragraphs",
        "split.kpi.edited": "%lld edited",
        "split.kpi.filtered": "%lld/%lld matched",

        "split.ratio.label": "Columns",
        "split.ratio.40_60": "40/60 Target Focus",
        "split.ratio.50_50": "50/50 Balanced",
        "split.ratio.60_40": "60/40 Source Focus",

        "split.scale.decrease": "Decrease reading text size",
        "split.scale.increase": "Increase reading text size",
        "split.scale.label": "%lld%%",

        "split.glossary.toggle": "Glossary",
        "split.glossary.toggle_help": "Highlight matched terminology glossary rules inline on both columns",
        "split.search.placeholder": "Search original or translated paragraphs…",
        "split.search.clear": "Clear search",
        "split.nav.prev": "Previous paragraph",
        "split.nav.next": "Next paragraph",
        "split.drawer.toggle": "Inspector",
        "split.drawer.toggle_help": "Toggle sentence alignment & register rewrite drawer",

        "split.column.original": "Original",
        "split.column.translated": "Translated",
        "split.column.auto_lang": "AUTO",
        "split.translate_all_btn": "Translate All",
        "split.translating_btn": "Translating…",
        "split.untranslated_banner": "This message has not been translated yet. Run AI full translation or inspect source paragraphs below.",

        "split.row.badge": "¶%lld",
        "split.row.edited": "Edited",
        "split.row.empty_translation": "Not translated yet — click Translate All or stream a single-paragraph rewrite.",
        "split.row.align_btn": "Align Sentences",
        "split.row.rewrite_btn": "Style Rewrite",

        "split.empty.title": "No Readable Paragraphs",
        "split.empty.subtitle": "This email does not contain extractable body paragraphs.",
        "split.empty_search.title": "No Matching Paragraphs",
        "split.empty_search.subtitle": "Try another keyword in original or translated text, or clear the search filter.",
        "split.empty_search.clear_btn": "Clear Filter",

        "split.export.menu": "Export",
        "split.export.markdown_table": "Copy Markdown Parallel Table",
        "split.export.tsv": "Copy TSV Dual-Column",
        "split.export.copied_markdown": "Copied Markdown parallel table (%lld rows)",
        "split.export.copied_tsv": "Copied TSV dual-column (%lld rows)",

        "split.drawer.mode.align": "Sentence Alignment",
        "split.drawer.mode.rewrite": "Style Rewrite",
        "split.drawer.select_hint": "Select any paragraph ¶k on the left to inspect sentence-level alignment or stream a register rewrite.",
        "split.drawer.paragraph_heading": "Paragraph ¶%lld",

        "split.align.start_btn": "Align Sentences",
        "split.align.rerun_btn": "Re-Analyze",
        "split.align.stop_btn": "Stop",
        "split.align.empty_hint": "Click Align Sentences to stream sentence-by-sentence mapping, conditional/number checks, and omission risk.",
        "split.align.streaming_hint": "Streaming sentence-level alignment…",
        "split.align.canceled_hint": "Streaming stopped (partial output retained).",
        "split.align.summary_label": "Alignment Summary",
        "split.align.sentence_badge": "S%lld",
        "split.align.source_label": "Source",
        "split.align.target_label": "Translation",
        "split.align.nuance_label": "Nuance Check",

        "split.risk.none": "Exact Match",
        "split.risk.minor": "Minor Shift",
        "split.risk.attention": "Omission Risk",

        "split.register.literal": "Literal",
        "split.register.literal.desc": "Clause-faithful verification keeping numbers, dates & qualifiers exact",
        "split.register.executive": "Executive",
        "split.register.executive.desc": "Concise, decisive boardroom-ready business phrasing",
        "split.register.plain": "Plain",
        "split.register.plain.desc": "Clear, approachable phrasing without jargon overload",
        "split.register.diplomatic": "Diplomatic",
        "split.register.diplomatic.desc": "Polite, relationship-safe tone preserving softeners & hedging",

        "split.rewrite.presets_label": "Register Preset",
        "split.rewrite.instruction_label": "Optional Instruction",
        "split.rewrite.instruction_placeholder": "e.g. Keep SLA numbers verbatim, soften deadline request…",
        "split.rewrite.start_btn": "Stream Rewrite",
        "split.rewrite.rerun_btn": "Re-Stream",
        "split.rewrite.stop_btn": "Stop",
        "split.rewrite.preview_label": "Streamed Candidate",
        "split.rewrite.empty_hint": "Pick a register preset above and click Stream Rewrite to generate an alternative translation for ¶%lld.",
        "split.rewrite.apply_btn": "Apply to Reader & Cache",
        "split.rewrite.revert_btn": "Revert",

        "split.telemetry.reasoning_live": "Model Reasoning (streaming…)",
        "split.telemetry.reasoning_title": "Model Reasoning",
        "split.telemetry.reasoning_chars": "%lld chars",
        "split.telemetry.ttft": "TTFT %lldms",
        "split.telemetry.cps": "%.1f ch/s",
        "split.telemetry.glossary": "%lld glossary",
        "split.telemetry.demo_stream": "Demo Stream",
        "split.telemetry.live_stream": "Live Stream",

        "split.ai_disabled.hint": "AI streaming is currently disabled in Settings. Enable AI or use --demo mode.",
        "split.ai_disabled.open_settings": "AI Settings",

        "split.toast.applied": "Applied ¶%lld rewrite to Reader & SQLite cache",
        "split.toast.reverted": "Reverted ¶%lld to previous translation",
    ]

    public static let zhHansTable: [String: String] = [
        "split.menu.open": "双栏对照精读…",
        "split.title": "双栏同步对照精读工作室",
        "split.subtitle": "逐段左右并行对齐、流式句级漏翻与语感核验、单段语体实时改译写回缓存。",
        "split.close": "关闭精读工作室",
        "split.demo_badge": "演示模式",
        "split.kpi.paragraphs": "共 %lld 段",
        "split.kpi.edited": "已改写 %lld 段",
        "split.kpi.filtered": "命中 %lld/%lld 段",

        "split.ratio.label": "栏宽比",
        "split.ratio.40_60": "40/60 译文优先",
        "split.ratio.50_50": "50/50 均分对照",
        "split.ratio.60_40": "60/40 原文优先",

        "split.scale.decrease": "缩小精读字号",
        "split.scale.increase": "放大精读字号",
        "split.scale.label": "%lld%%",

        "split.glossary.toggle": "术语高亮",
        "split.glossary.toggle_help": "在左右双栏内同时高亮命中的术语词库规则",
        "split.search.placeholder": "搜索原文或译文段落关键词…",
        "split.search.clear": "清空搜索",
        "split.nav.prev": "上一段",
        "split.nav.next": "下一段",
        "split.drawer.toggle": "精析抽屉",
        "split.drawer.toggle_help": "展开或收起句级对齐与语体改译侧栏",

        "split.column.original": "原文",
        "split.column.translated": "译文",
        "split.column.auto_lang": "自动识别",
        "split.translate_all_btn": "立即全文翻译",
        "split.translating_btn": "翻译中…",
        "split.untranslated_banner": "当前邮件尚未翻译，可点击右侧按钮触发 AI 全文翻译，或先逐段流式精译。",

        "split.row.badge": "¶%lld",
        "split.row.edited": "已精修",
        "split.row.empty_translation": "暂无译文 — 可点击上方“立即全文翻译”或对本段进行流式语体改译。",
        "split.row.align_btn": "句级精析",
        "split.row.rewrite_btn": "语体改译",

        "split.empty.title": "暂无可对照段落",
        "split.empty.subtitle": "当前邮件未提取到可分页对照的正文段落。",
        "split.empty_search.title": "没有匹配的段落",
        "split.empty_search.subtitle": "请尝试更换原文/译文关键词，或清空搜索筛选。",
        "split.empty_search.clear_btn": "清空筛选",

        "split.export.menu": "导出对照",
        "split.export.markdown_table": "复制 Markdown 平行表格",
        "split.export.tsv": "复制 TSV 双栏文本",
        "split.export.copied_markdown": "已复制 Markdown 平行对照表（%lld 行）",
        "split.export.copied_tsv": "已复制 TSV 双栏数据（%lld 行）",

        "split.drawer.mode.align": "句级对齐精析",
        "split.drawer.mode.rewrite": "流式语体改译",
        "split.drawer.select_hint": "点击左侧任意段落 ¶k，即可开展流式句级漏翻核查或单段语体改译。",
        "split.drawer.paragraph_heading": "第 ¶%lld 段",

        "split.align.start_btn": "句级对照精析",
        "split.align.rerun_btn": "重新分析",
        "split.align.stop_btn": "停止",
        "split.align.empty_hint": "点击“句级对照精析”，通过流式推理逐句拆解条件句、数字日期与语气委婉词的漏翻风险。",
        "split.align.streaming_hint": "正在流式生成句级对齐分析…",
        "split.align.canceled_hint": "已停止生成（保留当前流式输出）。",
        "split.align.summary_label": "段落对齐总评",
        "split.align.sentence_badge": "第 %lld 句",
        "split.align.source_label": "原句",
        "split.align.target_label": "译句",
        "split.align.nuance_label": "语义与漏翻核查",

        "split.risk.none": "完整对应",
        "split.risk.minor": "细微差异",
        "split.risk.attention": "漏译风险",

        "split.register.literal": "直译核验",
        "split.register.literal.desc": "逐句贴合原文结构，严格锁定条件从句、数字与限定词",
        "split.register.executive": "商务精炼",
        "split.register.executive.desc": "简练有力的高管/客户往来专业表达",
        "split.register.plain": "通俗易懂",
        "split.register.plain.desc": "清晰直白、去晦涩化，便于快速扫读决策",
        "split.register.diplomatic": "委婉得体",
        "split.register.diplomatic.desc": "保留礼貌缓冲、协商余地与高情商敬语分寸",

        "split.rewrite.presets_label": "目标语体",
        "split.rewrite.instruction_label": "补充改译要求（可选）",
        "split.rewrite.instruction_placeholder": "例如：保留 SLA 英文缩写，把截止日期催促改得更委婉…",
        "split.rewrite.start_btn": "流式改译",
        "split.rewrite.rerun_btn": "重新生成",
        "split.rewrite.stop_btn": "停止",
        "split.rewrite.preview_label": "流式改译结果",
        "split.rewrite.empty_hint": "选择目标语体后点击“流式改译”，即可针对 ¶%lld 实时生成候选译文。",
        "split.rewrite.apply_btn": "应用并写入缓存",
        "split.rewrite.revert_btn": "恢复原译文",

        "split.telemetry.reasoning_live": "模型思考过程（推理中…）",
        "split.telemetry.reasoning_title": "模型思考过程",
        "split.telemetry.reasoning_chars": "%lld 字",
        "split.telemetry.ttft": "首字 %lldms",
        "split.telemetry.cps": "%.1f 字/秒",
        "split.telemetry.glossary": "词库 %lld 条",
        "split.telemetry.demo_stream": "演示流",
        "split.telemetry.live_stream": "实时流",

        "split.ai_disabled.hint": "AI 尚未启用，请在设置中配置模型或使用 --demo 演示模式体验。",
        "split.ai_disabled.open_settings": "前往设置",

        "split.toast.applied": "已将第 ¶%lld 段改译写回阅读器与本地缓存",
        "split.toast.reverted": "已恢复第 ¶%lld 段原始译文",
    ]
}
