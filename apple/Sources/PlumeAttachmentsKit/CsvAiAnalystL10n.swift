import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the CSV / TSV Bilingual AI Data Analyst & Natural-Language Q&A Studio.
public enum CsvAiAnalystL10n: Sendable {
    public static let enTable: [String: String] = [
        "csv_ai.badge.live": "Live AI",
        "csv_ai.badge.demo": "Demo AI",
        "csv_ai.badge.cached": "Cached",
        "csv_ai.badge.ai_off": "AI Disabled",

        "csv_ai.controls.language": "Output Language",
        "csv_ai.controls.analyze": "Analyze Dataset",
        "csv_ai.controls.reanalyze": "Re-analyze",
        "csv_ai.controls.translate_headers": "Translate Headers",
        "csv_ai.controls.retranslate_headers": "Retranslate Headers",
        "csv_ai.controls.bilingual_headers": "Bilingual Grid Headers",
        "csv_ai.controls.copy_brief": "Copy Bilingual Brief",

        "csv_ai.brief.title": "Executive Insight & Anomaly Scan",
        "csv_ai.brief.loading": "Analyzing schema, numeric totals, and row anomalies…",
        "csv_ai.brief.empty_title": "AI Dataset Analyst Ready",
        "csv_ai.brief.empty_subtitle": "Generate a grounded executive brief, inspect numeric metrics, flag row anomalies, and translate column headers for quick email replies.",
        "csv_ai.brief.summary": "Executive Summary",
        "csv_ai.brief.insights": "Key Insights",
        "csv_ai.brief.anomalies": "Anomalies & Data Quality Flags",
        "csv_ai.brief.no_anomalies": "No anomalies or quality issues detected in this dataset.",
        "csv_ai.brief.next_actions": "Recommended Next Actions",
        "csv_ai.brief.jump_row": "Row %lld",

        "csv_ai.severity.info": "Info",
        "csv_ai.severity.caution": "Caution",
        "csv_ai.severity.high": "High",

        "csv_ai.headers.title": "Bilingual Schema Translation",
        "csv_ai.headers.subtitle": "%lld columns mapped for side-by-side grid display",
        "csv_ai.headers.loading": "Translating %lld column headers…",
        "csv_ai.headers.empty": "Click \"Translate Headers\" to map foreign column titles into your target language and preview them directly inside the Data Grid.",
        "csv_ai.headers.col_index": "#",
        "csv_ai.headers.col_original": "Original Header",
        "csv_ai.headers.col_type": "Type",
        "csv_ai.headers.col_translated": "Translated Header",
        "csv_ai.headers.col_sample": "Sample Value",

        "csv_ai.qa.title": "Ask This CSV",
        "csv_ai.qa.subtitle": "Natural-language Q&A grounded in column stats and sampled rows",
        "csv_ai.qa.quick_prompts": "Suggested Questions",
        "csv_ai.qa.clear": "Clear",
        "csv_ai.qa.empty": "Ask about totals, top vendors, anomalies, missing cells, or draft a bilingual reply summary.",
        "csv_ai.qa.thinking": "Computing grounded answer from table digest…",
        "csv_ai.qa.placeholder": "Ask about totals, outliers, row values, or reply takeaways…",
        "csv_ai.qa.send": "Ask",
        "csv_ai.qa.copy_answer": "Copy Answer",
        "csv_ai.qa.cited_rows": "Cited Rows:",
        "csv_ai.qa.calc_note": "Calculation Note",

        "csv_ai.disabled.title": "AI Assistant Is Turned Off",
        "csv_ai.disabled.body": "Enable an OpenAI-compatible Responses endpoint or local CLI in Settings → AI to run live CSV analysis, bilingual header translation, and natural-language Q&A.",
        "csv_ai.disabled.open_settings": "Open AI Settings",

        "csv_ai.toast.brief_copied": "Copied bilingual executive brief to clipboard",
        "csv_ai.toast.answer_copied": "Copied Q&A answer to clipboard",
        "csv_ai.toast.headers_translated": "Translated %lld column headers",
        "csv_ai.error.generic": "AI request failed: %@",
        "csv_ai.action.retry": "Retry",
    ]

    public static let zhHansTable: [String: String] = [
        "csv_ai.badge.live": "实时 AI",
        "csv_ai.badge.demo": "演示 AI",
        "csv_ai.badge.cached": "已缓存",
        "csv_ai.badge.ai_off": "未启用 AI",

        "csv_ai.controls.language": "输出语言",
        "csv_ai.controls.analyze": "分析数据集",
        "csv_ai.controls.reanalyze": "重新分析",
        "csv_ai.controls.translate_headers": "翻译表头",
        "csv_ai.controls.retranslate_headers": "重译表头",
        "csv_ai.controls.bilingual_headers": "网格双语表头",
        "csv_ai.controls.copy_brief": "复制双语简报",

        "csv_ai.brief.title": "智能摘要与异常扫描",
        "csv_ai.brief.loading": "正在分析表结构、数值汇总与行级异常…",
        "csv_ai.brief.empty_title": "AI 数据分析师已就绪",
        "csv_ai.brief.empty_subtitle": "一键提炼数据集核心结论、核对数值汇总、定位异常行并生成双语表头，直接用于邮件回复。",
        "csv_ai.brief.summary": "核心结论",
        "csv_ai.brief.insights": "关键洞察",
        "csv_ai.brief.anomalies": "异常与数据质量提示",
        "csv_ai.brief.no_anomalies": "未在该数据集中发现明显的异常行或数据质量问题。",
        "csv_ai.brief.next_actions": "建议后续行动",
        "csv_ai.brief.jump_row": "第 %lld 行",

        "csv_ai.severity.info": "提示",
        "csv_ai.severity.caution": "需留意",
        "csv_ai.severity.high": "高危",

        "csv_ai.headers.title": "双语表头映射",
        "csv_ai.headers.subtitle": "已映射 %lld 列，可在数据网格中双行对照展示",
        "csv_ai.headers.loading": "正在翻译 %lld 个列标题…",
        "csv_ai.headers.empty": "点击“翻译表头”即可将外语列名翻译为目标语言，并在“数据网格”标签页中双行展示。",
        "csv_ai.headers.col_index": "#",
        "csv_ai.headers.col_original": "原始列名",
        "csv_ai.headers.col_type": "类型",
        "csv_ai.headers.col_translated": "译文列名",
        "csv_ai.headers.col_sample": "样本值",

        "csv_ai.qa.title": "向此表格提问",
        "csv_ai.qa.subtitle": "基于列统计指标与采样行数据的自然语言追问",
        "csv_ai.qa.quick_prompts": "推荐提问",
        "csv_ai.qa.clear": "清空",
        "csv_ai.qa.empty": "可追问总额与极值、异常数据行、空值分布，或直接整理用于回复发件人的双语要点。",
        "csv_ai.qa.thinking": "正在基于表格摘要推算并核对引用行…",
        "csv_ai.qa.placeholder": "询问总额汇总、异常行原因或整理回复摘要…",
        "csv_ai.qa.send": "提问",
        "csv_ai.qa.copy_answer": "复制回答",
        "csv_ai.qa.cited_rows": "引用数据行：",
        "csv_ai.qa.calc_note": "计算口径说明",

        "csv_ai.disabled.title": "AI 助手尚未启用",
        "csv_ai.disabled.body": "在「设置 → AI 助手」中配置 Responses API 接口或本地 CLI 后，即可实时分析 CSV 数据、翻译双语表头并多轮追问。",
        "csv_ai.disabled.open_settings": "打开 AI 设置",

        "csv_ai.toast.brief_copied": "已复制双语分析简报到剪贴板",
        "csv_ai.toast.answer_copied": "已复制问答结果到剪贴板",
        "csv_ai.toast.headers_translated": "已翻译 %lld 个列标题",
        "csv_ai.error.generic": "AI 请求失败：%@",
        "csv_ai.action.retry": "重试",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
