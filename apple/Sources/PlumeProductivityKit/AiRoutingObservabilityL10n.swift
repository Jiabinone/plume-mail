import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Multi-Scenario AI Routing & Responses API Observability Studio.
public enum AiRoutingObservabilityL10n: Sendable {
    public static let enTable: [String: String] = [
        // Scenarios
        "scenario.translation": "Translation",
        "scenario.translation.desc": "Email translation, side-by-side bilingual view, and streaming glossary translation.",
        "scenario.analysis": "Analysis",
        "scenario.analysis.desc": "Thread summaries, executive TL;DRs, and action-item extraction.",
        "scenario.compose": "Compose",
        "scenario.compose.desc": "Reply drafting, cross-language responses, and inline draft polishing.",
        "scenario.triage": "Triage",
        "scenario.triage.desc": "Message categorization and unread subscription digests.",
        "scenario.general": "General",
        "scenario.general.desc": "Connectivity probes and fallback requests.",

        // Recommended Presets
        "preset.section_title": "Recommended Routing Profiles",
        "preset.precision_translation.title": "Precision Bilingual Translation",
        "preset.precision_translation.subtitle": "Low temp 0.10 · deterministic terminology",
        "preset.deep_analysis.title": "Deep Reasoning Analysis",
        "preset.deep_analysis.subtitle": "High reasoning effort · richer thread synthesis",
        "preset.natural_compose.title": "Natural Cross-Language Compose",
        "preset.natural_compose.subtitle": "Balanced temp 0.55 · fluid tone & phrasing",
        "preset.fast_triage.title": "Fast Triage & Digest",
        "preset.fast_triage.subtitle": "Low reasoning · crisp low-latency sorting",
        "preset.applied_status": "Applied \"%1$@\" profile to %2$@.",

        // Settings Card
        "card.title": "Scenario Routing & Responses Telemetry",
        "card.footer": "Override model, temperature, reasoning effort, and output language per scenario while monitoring real-time Responses API token usage and latency.",
        "card.badge.responses_ratio": "Responses %1$lld%%",
        "card.badge.demo_seeded": "Demo Sample",
        "card.badge.idle": "Ready",
        "card.kpi.calls": "API Calls",
        "card.kpi.tokens": "Total Tokens",
        "card.kpi.reasoning_pill": "%1$@ reasoning",
        "card.kpi.est_spend": "Est. %1$@",
        "card.kpi.avg_latency": "Avg Latency",
        "card.kpi.p95_sub": "P95 %1$@",
        "card.kpi.routes": "Scenario Routes",
        "card.kpi.routes_value": "%1$lld / 4 active",
        "card.kpi.routes_global": "Using global",
        "card.action.open_studio": "Open Routing & Telemetry Studio",
        "card.action.refresh": "Refresh Telemetry",

        // Studio Sheet Chrome
        "studio.title": "AI Routing & Observability Studio",
        "studio.subtitle": "Per-scenario model tuning and real-time Responses API telemetry",
        "studio.tab.routing": "Scenario Routing",
        "studio.tab.telemetry": "Telemetry & Trace",
        "studio.done": "Done",

        // Routing Tab
        "routing.global_summary": "Global baseline: %1$@ · Reasoning: %2$@ · Output: %3$@",
        "routing.override_toggle": "Custom override",
        "routing.inheriting_global": "Inherits global AI settings verbatim (%1$@)",
        "routing.field.model": "Model",
        "routing.field.model_placeholder": "Inherit global (%1$@)",
        "routing.field.reasoning": "Reasoning Effort",
        "routing.field.temperature": "Temperature",
        "routing.field.temperature_custom": "Custom",
        "routing.field.temperature_inherit": "Default (0.20)",
        "routing.field.temperature_reasoning_note": "Ignored automatically when reasoning effort is active or using a reasoning model.",
        "routing.field.output_language": "Output Language",
        "routing.option.inherit_global": "Inherit Global",
        "routing.action.reset_all": "Reset All Routes",
        "routing.action.save": "Save Routing",
        "routing.status.saving": "Saving routing…",
        "routing.status.saved": "Scenario routing saved",
        "routing.status.unsaved": "Unsaved routing changes",
        "routing.status.reset": "Reset all scenario routes to global defaults",

        // Telemetry Tab
        "telemetry.demo_banner": "Showing realistic --demo sample traces. Live AI requests will automatically replace demo data.",
        "telemetry.kpi.calls_title": "Calls & Success",
        "telemetry.kpi.calls_sub": "%1$lld ok · %2$lld failed",
        "telemetry.kpi.tokens_title": "Token Footprint",
        "telemetry.kpi.tokens_in": "In %1$@",
        "telemetry.kpi.tokens_out": "Out %1$@",
        "telemetry.kpi.tokens_reason": "Reason %1$@",
        "telemetry.kpi.latency_title": "Latency",
        "telemetry.kpi.latency_p95": "P95 %1$@",
        "telemetry.kpi.protocol_title": "Protocol Mix",
        "telemetry.kpi.protocol_sub": "Resp %1$lld · Chat %2$lld · CLI %3$lld",
        "telemetry.filter.all_scenarios": "All Scenarios",
        "telemetry.filter.status_all": "All",
        "telemetry.filter.status_ok": "Succeeded",
        "telemetry.filter.status_error": "Errors",
        "telemetry.protocol.responses": "Responses",
        "telemetry.protocol.responses_stream": "Responses SSE",
        "telemetry.protocol.chat_completions": "Chat",
        "telemetry.protocol.chat_completions_stream": "Chat SSE",
        "telemetry.protocol.cli": "Local CLI",
        "telemetry.badge.sse_fallback": "SSE Fallback",
        "telemetry.badge.reasoning_chunks": "%1$lld thinking chunks",
        "telemetry.trace.no_tokens": "No token usage reported",
        "telemetry.trace.tokens_detail": "In %1$@ · Out %2$@",
        "telemetry.trace.tokens_reason_suffix": " · Reason %1$@",
        "telemetry.trace.error_hint": "Click to inspect error details",
        "telemetry.empty.title": "No AI traces yet",
        "telemetry.empty.subtitle": "Run a summary, translation, reply draft, or classification to inspect live Responses API tokens and latency.",
        "telemetry.empty.filtered_subtitle": "No traces match the active scenario or status filters.",
        "telemetry.action.refresh": "Refresh",
        "telemetry.action.copy_json": "Copy JSON Report",
        "telemetry.action.clear": "Clear Log",
        "telemetry.toast.copied_json": "Copied Sanitized Telemetry JSON",
        "telemetry.status.cleared": "Cleared %1$lld buffered trace entries",
        "telemetry.time.just_now": "just now",
        "telemetry.time.seconds_ago": "%1$llds ago",
        "telemetry.time.minutes_ago": "%1$lldm ago",
        "telemetry.time.hours_ago": "%1$lldh ago",
        "telemetry.time.days_ago": "%1$lldd ago",

        // Cost Estimation Studio
        "cost.section_title": "Per-Scenario Cost Estimation",
        "cost.total_label": "Est. Total",
        "cost.configure_rates": "Configure $/1M Rates",
        "cost.hide_rates": "Hide Rates",
        "cost.col.scenario": "Scenario",
        "cost.col.calls": "Calls",
        "cost.col.tokens": "Tokens (In / Out)",
        "cost.col.rate": "Rate ($/1M)",
        "cost.col.est_cost": "Est. Cost",
        "cost.badge.custom": "Custom",
        "cost.badge.auto": "Auto",
        "cost.editor.title": "Custom $/1M Token Rates by Scenario",
        "cost.editor.subtitle": "Leave blank to auto-match model defaults. Reasoning tokens are billed at the output rate.",
        "cost.editor.input_per_1m": "Input $/1M",
        "cost.editor.output_per_1m": "Output $/1M",
        "cost.editor.auto_placeholder": "Auto ($%1$@)",
        "cost.action.reset_defaults": "Reset Defaults",
        "cost.disclaimer": "Local estimates based on reported token telemetry and configured $/1M rates. Actual provider billing may vary.",
        "cost.unpriced_note": "%1$lld trace(s) had no token usage reported and are excluded from spend.",
        "cost.empty": "No priced telemetry traces yet.",
    ]

    public static let zhHansTable: [String: String] = [
        // Scenarios
        "scenario.translation": "邮件翻译",
        "scenario.translation.desc": "邮件全文翻译、双语对照与带术语表的流式翻译。",
        "scenario.analysis": "深度分析",
        "scenario.analysis.desc": "邮件线程摘要、高管速览与待办行动项提炼。",
        "scenario.compose": "撰写与润色",
        "scenario.compose.desc": "跨语言回复草稿生成与行内措辞润色。",
        "scenario.triage": "分类与简报",
        "scenario.triage.desc": "收件箱智能分类与未读订阅简报聚合。",
        "scenario.general": "通用",
        "scenario.general.desc": "连通性探测与默认兜底请求。",

        // Recommended Presets
        "preset.section_title": "一键推荐路由方案",
        "preset.precision_translation.title": "高精度双语翻译",
        "preset.precision_translation.subtitle": "低温 0.10 · 术语一致稳定",
        "preset.deep_analysis.title": "深度推理分析",
        "preset.deep_analysis.subtitle": "高推理力度 · 复杂线程综合研判",
        "preset.natural_compose.title": "自然跨语撰写",
        "preset.natural_compose.subtitle": "均衡温度 0.55 · 措辞地道流畅",
        "preset.fast_triage.title": "极速分流与简报",
        "preset.fast_triage.subtitle": "低推理开销 · 毫秒级快速归类",
        "preset.applied_status": "已为「%2$@」应用「%1$@」推荐配置。",

        // Settings Card
        "card.title": "多场景模型路由与 Responses 可观测性",
        "card.footer": "按翻译、分析、撰写、分流四大场景独立微调模型、温度、推理力度与输出语言，并实时观测 Responses API Token 消耗与延迟分布。",
        "card.badge.responses_ratio": "Responses %1$lld%%",
        "card.badge.demo_seeded": "演示数据",
        "card.badge.idle": "就绪",
        "card.kpi.calls": "调用次数",
        "card.kpi.tokens": "总 Token",
        "card.kpi.reasoning_pill": "推理 %1$@",
        "card.kpi.est_spend": "预估 %1$@",
        "card.kpi.avg_latency": "平均延迟",
        "card.kpi.p95_sub": "P95 %1$@",
        "card.kpi.routes": "场景路由",
        "card.kpi.routes_value": "已启用 %1$lld / 4",
        "card.kpi.routes_global": "跟随全局",
        "card.action.open_studio": "打开路由与可观测工坊",
        "card.action.refresh": "刷新遥测数据",

        // Studio Sheet Chrome
        "studio.title": "AI 路由与可观测工坊",
        "studio.subtitle": "多场景独立路由调优与 Responses API 实时链路观测",
        "studio.tab.routing": "场景路由",
        "studio.tab.telemetry": "遥测与调用追踪",
        "studio.done": "完成",

        // Routing Tab
        "routing.global_summary": "全局基线：%1$@ · 推理力度：%2$@ · 输出语言：%3$@",
        "routing.override_toggle": "独立覆写",
        "routing.inheriting_global": "完全继承全局 AI 配置（%1$@）",
        "routing.field.model": "模型",
        "routing.field.model_placeholder": "继承全局（%1$@）",
        "routing.field.reasoning": "推理力度",
        "routing.field.temperature": "温度",
        "routing.field.temperature_custom": "自定义",
        "routing.field.temperature_inherit": "默认 (0.20)",
        "routing.field.temperature_reasoning_note": "当启用推理力度或使用推理模型时，系统会自动省略温度参数。",
        "routing.field.output_language": "输出语言",
        "routing.option.inherit_global": "继承全局",
        "routing.action.reset_all": "重置全部路由",
        "routing.action.save": "保存路由配置",
        "routing.status.saving": "正在保存路由…",
        "routing.status.saved": "场景路由已保存",
        "routing.status.unsaved": "存在未保存的路由修改",
        "routing.status.reset": "已将全部场景路由重置为继承全局",

        // Telemetry Tab
        "telemetry.demo_banner": "当前展示 --demo 模式模拟链路数据；发起真实 AI 请求后将自动切换为实时遥测。",
        "telemetry.kpi.calls_title": "调用与成功率",
        "telemetry.kpi.calls_sub": "%1$lld 成功 · %2$lld 失败",
        "telemetry.kpi.tokens_title": "Token 消耗分布",
        "telemetry.kpi.tokens_in": "输入 %1$@",
        "telemetry.kpi.tokens_out": "输出 %1$@",
        "telemetry.kpi.tokens_reason": "推理 %1$@",
        "telemetry.kpi.latency_title": "响应延迟",
        "telemetry.kpi.latency_p95": "P95 %1$@",
        "telemetry.kpi.protocol_title": "协议占比",
        "telemetry.kpi.protocol_sub": "Resp %1$lld · Chat %2$lld · CLI %3$lld",
        "telemetry.filter.all_scenarios": "全部场景",
        "telemetry.filter.status_all": "全部状态",
        "telemetry.filter.status_ok": "仅成功",
        "telemetry.filter.status_error": "仅错误",
        "telemetry.protocol.responses": "Responses",
        "telemetry.protocol.responses_stream": "Responses 流式",
        "telemetry.protocol.chat_completions": "Chat",
        "telemetry.protocol.chat_completions_stream": "Chat 流式",
        "telemetry.protocol.cli": "本地 CLI",
        "telemetry.badge.sse_fallback": "SSE 兼容回退",
        "telemetry.badge.reasoning_chunks": "%1$lld 思考块",
        "telemetry.trace.no_tokens": "上游未返回 Token 统计",
        "telemetry.trace.tokens_detail": "输入 %1$@ · 输出 %2$@",
        "telemetry.trace.tokens_reason_suffix": " · 推理 %1$@",
        "telemetry.trace.error_hint": "点击展开错误详情",
        "telemetry.empty.title": "暂无 AI 调用记录",
        "telemetry.empty.subtitle": "触发一次邮件摘要、翻译、回复草稿或智能分类后，即可在此查看 Responses API Token 与延迟追踪。",
        "telemetry.empty.filtered_subtitle": "当前筛选条件下没有匹配的调用记录。",
        "telemetry.action.refresh": "刷新",
        "telemetry.action.copy_json": "复制 JSON 报告",
        "telemetry.action.clear": "清空记录",
        "telemetry.toast.copied_json": "已复制脱敏遥测 JSON",
        "telemetry.status.cleared": "已清空 %1$lld 条内存遥测记录",
        "telemetry.time.just_now": "刚刚",
        "telemetry.time.seconds_ago": "%1$lld 秒前",
        "telemetry.time.minutes_ago": "%1$lld 分钟前",
        "telemetry.time.hours_ago": "%1$lld 小时前",
        "telemetry.time.days_ago": "%1$lld 天前",

        // Cost Estimation Studio
        "cost.section_title": "分场景 Token 费用估算",
        "cost.total_label": "预估总费用",
        "cost.configure_rates": "配置 $/1M 单价",
        "cost.hide_rates": "收起单价",
        "cost.col.scenario": "场景",
        "cost.col.calls": "调用",
        "cost.col.tokens": "Token（输入 / 输出）",
        "cost.col.rate": "单价 ($/1M)",
        "cost.col.est_cost": "预估费用",
        "cost.badge.custom": "自定义",
        "cost.badge.auto": "自动",
        "cost.editor.title": "按场景自定义 $/1M Token 单价",
        "cost.editor.subtitle": "留空则按模型默认费率自动匹配；推理 Token 按输出单价计费。",
        "cost.editor.input_per_1m": "输入 $/1M",
        "cost.editor.output_per_1m": "输出 $/1M",
        "cost.editor.auto_placeholder": "自动 ($%1$@)",
        "cost.action.reset_defaults": "恢复默认单价",
        "cost.disclaimer": "费用为基于上报 Token 遥测与配置单价的本地估算，实际账单以服务商结算为准。",
        "cost.unpriced_note": "另有 %1$lld 条调用未上报 Token 用量，未计入费用估算。",
        "cost.empty": "暂无可计费的遥测记录。",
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
