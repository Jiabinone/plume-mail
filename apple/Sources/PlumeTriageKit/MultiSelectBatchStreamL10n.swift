import Foundation

/// Symmetric English and Simplified Chinese localization table for the
/// Multi-Select AI Batch Live Streaming & Reasoning Workbench (`ai.batch_analyze_stream`).
public enum MultiSelectBatchStreamL10n: Sendable {
    public static let enTable: [String: String] = [
        "batch.stream.live_badge": "Live Streaming",
        "batch.stream.thinking_badge": "Reasoning…",
        "batch.stream.completed_badge": "Stream Complete",
        "batch.stream.stopped_badge": "Stopped",
        "batch.stream.stop_button": "Stop",
        "batch.stream.stop_help": "Stop live AI batch analysis",
        "batch.stream.ttft_ms": "TTFT %lld ms",
        "batch.stream.elapsed_s": "%.1fs",
        "batch.stream.glossary_locked": "%lld glossary terms",
        "batch.stream.analyzed_emails": "%lld emails",
        "batch.stream.reasoning.title": "Model Reasoning",
        "batch.stream.reasoning.active": "Thinking…",
        "batch.stream.reasoning.done": "Completed",
        "batch.stream.reasoning.expand_help": "Show model reasoning trace",
        "batch.stream.reasoning.collapse_help": "Hide model reasoning trace",
        "batch.stream.preview.title": "Live Executive Synthesis",
        "batch.stream.preview.waiting": "Connecting to real-time reasoning stream…",
        "batch.stream.preview.hydrating": "Streaming executive brief — comparison matrix & priority triage will populate automatically.",
        "batch.stream.toast.stopped": "Stopped live AI batch analysis",
    ]

    public static let zhHansTable: [String: String] = [
        "batch.stream.live_badge": "实时流式研判",
        "batch.stream.thinking_badge": "深度思考中…",
        "batch.stream.completed_badge": "流式研判完成",
        "batch.stream.stopped_badge": "已停止生成",
        "batch.stream.stop_button": "停止生成",
        "batch.stream.stop_help": "立即中断当前批量 AI 实时推理",
        "batch.stream.ttft_ms": "首字 %lld ms",
        "batch.stream.elapsed_s": "%.1fs",
        "batch.stream.glossary_locked": "已锁定 %lld 条术语",
        "batch.stream.analyzed_emails": "%lld 封邮件",
        "batch.stream.reasoning.title": "模型思考过程",
        "batch.stream.reasoning.active": "思考中…",
        "batch.stream.reasoning.done": "已完成",
        "batch.stream.reasoning.expand_help": "展开模型思考轨迹",
        "batch.stream.reasoning.collapse_help": "收起模型思考轨迹",
        "batch.stream.preview.title": "实时流式研判摘要",
        "batch.stream.preview.waiting": "正在连接实时流式推理引擎…",
        "batch.stream.preview.hydrating": "正在流式生成双语摘要 — 完成后将自动装配结构化对比矩阵与优先级分拣卡片。",
        "batch.stream.toast.stopped": "已停止批量 AI 实时分析",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
