import Foundation

/// Symmetric EN / Simplified Chinese localization table for Structured Extraction live streaming,
/// reasoning trace disclosure, telemetry badges, and bilingual action workbench controls.
public enum AiStructuredFactsStreamL10n: Sendable {
    public static let enTable: [String: String] = [
        "facts.stream.status.thinking": "Thinking through email facts…",
        "facts.stream.status.extracting": "Extracting structured facts…",
        "facts.stream.status.complete": "Structured extraction complete",
        "facts.stream.status.canceled": "Extraction stopped",
        "facts.stream.stop": "Stop",
        "facts.stream.stop_help": "Cancel active streaming extraction",
        "facts.stream.reasoning_live": "Reasoning Trace (Live)",
        "facts.stream.reasoning_title": "Reasoning Trace",
        "facts.stream.reasoning_chars": "%lld chars",
        "facts.stream.reasoning_waiting": "Waiting for Responses API reasoning trace…",
        "facts.stream.ttft": "TTFT %lld ms",
        "facts.stream.elapsed": "%.1fs",
        "facts.stream.speed": "%.0f ch/s",
        "facts.stream.glossary": "Glossary %lld",
        "facts.stream.demo_badge": "Demo Stream",
        "facts.stream.detected_total": "%lld detected",
        "facts.stream.received_chars": "%lld chars",
        "facts.stream.count.commitments": "%lld Commitments",
        "facts.stream.count.deadlines": "%lld Deadlines",
        "facts.stream.count.costs": "%lld Costs",
        "facts.stream.count.clauses": "%lld Clauses",
        "facts.stream.count.tracking": "%lld IDs",
        "facts.stream.partial_brief": "Live Brief Preview",
        "facts.stream.canceled_partial": "Stream stopped before completion. Re-extract to run a fresh pass.",
        "facts.stream.actions.title": "Workbench Actions",
        "facts.stream.actions.batch_tasks": "Batch Add High-Priority (%lld)",
        "facts.stream.actions.batch_tasks_done": "High-Priority Tasks Added",
        "facts.stream.actions.batch_tasks_empty": "No High-Priority Items",
        "facts.stream.actions.batch_toast": "Added %lld high-priority task(s)",
        "facts.stream.actions.reply_menu": "Reply Confirming Facts",
        "facts.stream.actions.reply_bilingual": "Bilingual Confirmation (EN + 中文)",
        "facts.stream.actions.reply_localized": "Localized Confirmation",
        "facts.stream.actions.reply_toast": "Confirmation reply draft ready in Compose",
    ]

    public static let zhHansTable: [String: String] = [
        "facts.stream.status.thinking": "正在深度推理并梳理邮件要素…",
        "facts.stream.status.extracting": "正在流式提取结构化要素…",
        "facts.stream.status.complete": "结构化推理提取完成",
        "facts.stream.status.canceled": "已停止结构化提取",
        "facts.stream.stop": "停止",
        "facts.stream.stop_help": "立即取消当前流式提取",
        "facts.stream.reasoning_live": "推理过程（实时）",
        "facts.stream.reasoning_title": "AI 推理依据",
        "facts.stream.reasoning_chars": "%lld 字",
        "facts.stream.reasoning_waiting": "正在等待模型返回推理轨迹…",
        "facts.stream.ttft": "首字 %lld ms",
        "facts.stream.elapsed": "%.1fs",
        "facts.stream.speed": "%.0f 字/秒",
        "facts.stream.glossary": "术语库 %lld",
        "facts.stream.demo_badge": "演示流",
        "facts.stream.detected_total": "已识别 %lld 项",
        "facts.stream.received_chars": "已接收 %lld 字",
        "facts.stream.count.commitments": "%lld 项承诺",
        "facts.stream.count.deadlines": "%lld 个截止",
        "facts.stream.count.costs": "%lld 项费用",
        "facts.stream.count.clauses": "%lld 条条款",
        "facts.stream.count.tracking": "%lld 个单号",
        "facts.stream.partial_brief": "实时摘要预览",
        "facts.stream.canceled_partial": "提取已在完成前手动停止，可点击重新提取再次运行。",
        "facts.stream.actions.title": "一键行动台",
        "facts.stream.actions.batch_tasks": "批量转高优待办 (%lld)",
        "facts.stream.actions.batch_tasks_done": "高优待办已全部添加",
        "facts.stream.actions.batch_tasks_empty": "暂无高优待办项",
        "facts.stream.actions.batch_toast": "已批量添加 %lld 项高优待办",
        "facts.stream.actions.reply_menu": "回信确认要素",
        "facts.stream.actions.reply_bilingual": "双语对照确认函（EN + 中文）",
        "facts.stream.actions.reply_localized": "单语确认函（按提取语言）",
        "facts.stream.actions.reply_toast": "已生成事实确认回信草稿",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func resolvedLocaleCode(from code: String) -> String {
        AiStructuredFactsL10n.resolvedLocaleCode(from: code)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        if resolved == "zh-Hans", let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(
            format: string(key, localeCode: localeCode),
            locale: Locale(identifier: resolvedLocaleCode(from: localeCode)),
            arguments: args
        )
    }
}
