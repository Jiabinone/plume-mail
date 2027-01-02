import Foundation

/// Symmetric EN / ZH-Hans localization strings for the Live Bilingual Streaming Workbench
/// (`ai.complete_text_stream`).
public enum AiStreamingWorkbenchL10n {
    public static func resolvedLocaleCode(from raw: String) -> String {
        raw.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private static let en: [String: String] = [
        // Settings Card
        "card.title": "Live Streaming Reasoning Workbench",
        "card.footer": "Test Responses API token streaming, collapsible thinking traces, and automatic SQLite glossary injection before sending or automating prompts.",
        "card.badge.demo": "Demo Stream",
        "card.badge.cli": "CLI Fallback",
        "card.kpi.reasoning": "Thinking Trace",
        "card.kpi.reasoning_val": "Live SSE",
        "card.kpi.glossary": "SQLite Glossary",
        "card.kpi.glossary_val": "Auto-Inject",
        "card.kpi.cancel": "Stream Control",
        "card.kpi.cancel_val": "Instant Stop",
        "card.action.open": "Open Streaming Workbench",
        "card.action.quick_glossary": "Glossary Translate Probe",

        // Sheet Header & Banners
        "sheet.title": "AI Bilingual Streaming Workbench",
        "sheet.subtitle": "Real-time Responses API completion with live thinking traces, SQLite glossary locking, and compose handoff.",
        "sheet.badge.live": "Live Stream",
        "sheet.badge.demo": "Demo Stream",
        "sheet.ai_disabled_banner": "AI Assistant is currently disabled. Enable an endpoint in Settings -> AI, or test realistic streaming in Demo Mode.",

        // Presets
        "preset.section": "Bilingual Presets",
        "preset.bilingual_glossary_translate.title": "Glossary-Locked Translate",
        "preset.bilingual_glossary_translate.subtitle": "Preserve brand names & force locked terminology",
        "preset.executive_cross_cultural_rewrite.title": "Executive Rewrite",
        "preset.executive_cross_cultural_rewrite.subtitle": "Reframe rough notes into diplomatic bilingual prose",
        "preset.contract_plain_breakdown.title": "Contract Clause Decoder",
        "preset.contract_plain_breakdown.subtitle": "Explain legal clauses, risks, and action points plainly",
        "preset.structured_json_extract.title": "JSON Fact Extractor",
        "preset.structured_json_extract.subtitle": "Stream strict schema-locked JSON without code fences",
        "preset.responses_reasoning_probe.title": "Reasoning Trace Probe",
        "preset.responses_reasoning_probe.subtitle": "Stress-test multi-step thinking & TTFT throughput",

        // Scenarios
        "scenario.label": "Scenario",
        "scenario.translation": "Translation",
        "scenario.compose": "Compose",
        "scenario.analysis": "Analysis",
        "scenario.triage": "Triage",
        "scenario.general": "General",

        // Controls
        "controls.output_language": "Output Language",
        "controls.format": "Format",
        "controls.format.text": "Text",
        "controls.format.json": "JSON",
        "controls.inject_glossary": "Inject SQLite Glossary",
        "controls.glossary_matched": "%d matched",
        "controls.glossary_pool": "%d stored",
        "controls.glossary_off": "Glossary off",
        "controls.glossary_preview_title": "Auto-injected terminology preview",

        // Editors
        "editor.prompt.label": "Prompt",
        "editor.prompt.placeholder": "Enter a bilingual prompt, email excerpt, or clause to stream…",
        "editor.prompt.chars": "%d chars",
        "editor.system.toggle": "System Instruction (Optional)",
        "editor.system.placeholder": "Optional system role, tone rubric, or JSON schema constraints…",

        // Actions & Telemetry HUD
        "action.run": "Stream Run",
        "action.stop": "Stop Stream",
        "action.copy_output": "Copy Output",
        "action.copied": "Copied",
        "action.send_compose": "Send to Compose",
        "action.clear": "Clear",
        "action.done": "Done",
        "hud.ttft": "TTFT",
        "hud.elapsed": "Elapsed",
        "hud.speed": "Speed",
        "hud.glossary": "Glossary",
        "hud.mode": "Mode",
        "hud.glossary_terms": "%d terms",
        "hud.mode.live": "Live",
        "hud.mode.demo": "Demo",
        "hud.status.ready": "Ready to stream",
        "hud.status.streaming": "Streaming deltas…",
        "hud.status.thinking": "Model is reasoning…",
        "hud.status.canceled": "Stream stopped",
        "hud.status.completed": "Completed",

        // Reasoning Disclosure
        "reasoning.live": "Thinking live…",
        "reasoning.title": "Responses API Thinking Trace",
        "reasoning.chars": "%d chars",
        "reasoning.expand": "Show",
        "reasoning.collapse": "Hide",
        "reasoning.copy": "Copy",
        "reasoning.copied": "Copied",
        "reasoning.waiting": "Waiting for reasoning deltas…",

        // Output Canvas & Toasts
        "output.title": "Live Streaming Output",
        "output.empty": "Pick a bilingual preset above or write your own prompt, then click Stream Run (⌘↩) to watch tokens and thinking traces stream live.",
        "output.canceled_note": "Stopped early — partial output preserved.",
        "toast.sent_to_compose": "Streaming output sent to Compose",
    ]

    private static let zhHans: [String: String] = [
        // Settings Card
        "card.title": "AI 双语实时流式实验室",
        "card.footer": "实时验证 Responses API 增量流式输出、可折叠思考轨迹与 SQLite 专业术语自动注入，并支持一键带入撰写窗口。",
        "card.badge.demo": "演示流式",
        "card.badge.cli": "本地 CLI",
        "card.kpi.reasoning": "思考轨迹",
        "card.kpi.reasoning_val": "实时 SSE",
        "card.kpi.glossary": "SQLite 词库",
        "card.kpi.glossary_val": "自动注入",
        "card.kpi.cancel": "流式控制",
        "card.kpi.cancel_val": "即时中止",
        "card.action.open": "打开流式实验室",
        "card.action.quick_glossary": "术语翻译探测",

        // Sheet Header & Banners
        "sheet.title": "AI 双语实时流式实验室",
        "sheet.subtitle": "基于 Responses API 的通用实时流式推理，支持思考链追踪、SQLite 术语锁定与撰写交接。",
        "sheet.badge.live": "实时接口",
        "sheet.badge.demo": "演示流式",
        "sheet.ai_disabled_banner": "当前尚未启用 AI 助手。请在「设置 → AI 助手」配置接口，或在演示模式下体验实时流式输出。",

        // Presets
        "preset.section": "双语场景预设",
        "preset.bilingual_glossary_translate.title": "术语锁定双语翻译",
        "preset.bilingual_glossary_translate.subtitle": "保留品牌专名并强制统一词库译法",
        "preset.executive_cross_cultural_rewrite.title": "跨文化高管润色",
        "preset.executive_cross_cultural_rewrite.subtitle": "将口语草稿改写为得体的双语商务表达",
        "preset.contract_plain_breakdown.title": "合同条款白话拆解",
        "preset.contract_plain_breakdown.subtitle": "用清晰要点解读法律条款、风险与行动项",
        "preset.structured_json_extract.title": "结构化 JSON 抽取",
        "preset.structured_json_extract.subtitle": "流式输出严格无围栏 JSON 关键事实",
        "preset.responses_reasoning_probe.title": "自由推理链探测",
        "preset.responses_reasoning_probe.subtitle": "实测多步思考轨迹、首字延迟与吞吐速度",

        // Scenarios
        "scenario.label": "路由场景",
        "scenario.translation": "翻译",
        "scenario.compose": "撰写",
        "scenario.analysis": "分析",
        "scenario.triage": "分拣",
        "scenario.general": "通用",

        // Controls
        "controls.output_language": "输出语言",
        "controls.format": "输出格式",
        "controls.format.text": "纯文本",
        "controls.format.json": "JSON",
        "controls.inject_glossary": "注入 SQLite 术语词库",
        "controls.glossary_matched": "命中 %d 条",
        "controls.glossary_pool": "词库 %d 条",
        "controls.glossary_off": "未注入词库",
        "controls.glossary_preview_title": "即将自动注入的匹配术语预览",

        // Editors
        "editor.prompt.label": "提示词",
        "editor.prompt.placeholder": "输入双语提示词、邮件片段或待拆解条款…",
        "editor.prompt.chars": "%d 字符",
        "editor.system.toggle": "系统指令（可选）",
        "editor.system.placeholder": "可选的系统角色设定、语气规范或 JSON 字段要求…",

        // Actions & Telemetry HUD
        "action.run": "流式运行",
        "action.stop": "停止流式",
        "action.copy_output": "复制结果",
        "action.copied": "已复制",
        "action.send_compose": "发送到撰写",
        "action.clear": "清空",
        "action.done": "完成",
        "hud.ttft": "首字延迟",
        "hud.elapsed": "总耗时",
        "hud.speed": "速率",
        "hud.glossary": "术语注入",
        "hud.mode": "通道",
        "hud.glossary_terms": "%d 条",
        "hud.mode.live": "真实",
        "hud.mode.demo": "演示",
        "hud.status.ready": "就绪，点击开始流式推理",
        "hud.status.streaming": "正在增量接收正文…",
        "hud.status.thinking": "模型正在深度思考…",
        "hud.status.canceled": "已手动中止流式生成",
        "hud.status.completed": "流式生成已完成",

        // Reasoning Disclosure
        "reasoning.live": "实时思考中…",
        "reasoning.title": "Responses API 思考轨迹",
        "reasoning.chars": "%d 字符",
        "reasoning.expand": "展开",
        "reasoning.collapse": "收起",
        "reasoning.copy": "复制",
        "reasoning.copied": "已复制",
        "reasoning.waiting": "等待接收思考增量…",

        // Output Canvas & Toasts
        "output.title": "实时流式输出",
        "output.empty": "选择上方双语预设或输入自定义提示词，点击「流式运行」(⌘↩) 即可实时观察思考轨迹与增量正文。",
        "output.canceled_note": "已提前中止，当前已接收内容已保留。",
        "toast.sent_to_compose": "已将流式结果发送到撰写窗口",
    ]
}
