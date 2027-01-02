import Foundation

/// Symmetric EN / Simplified Chinese localization table for Streaming Translation
/// Live Reasoning Trace & Glossary Fidelity Telemetry.
package enum TranslationStreamFidelityL10n: Sendable {
    package static let en: [String: String] = [
        "reasoning.live": "Reasoning…",
        "reasoning.live_with_duration": "Reasoning… · %@",
        "reasoning.thought_for": "Thought for %@",
        "reasoning.completed_title": "Reasoning Trace",
        "reasoning.section_title": "Responses API Reasoning Trace",
        "reasoning.waiting": "Streaming model reasoning tokens…",
        "reasoning.ttft": "TTFT %@",
        "reasoning.total_elapsed": "Total %@",
        "reasoning.chars": "%d chars",
        "reasoning.steps_chars": "%d steps · %d chars",

        "glossary.section_title": "Glossary Fidelity Audit",
        "glossary.verified_badge": "Glossary %d/%d Verified",
        "glossary.drift_badge": "Glossary %d/%d · %d Drift",
        "glossary.term_keep": "%@ · Keep",
        "glossary.term_map": "%@ → %@",
        "glossary.status.verified": "Verified in translation",
        "glossary.status.drifted": "Missing or drifted in translation",
        "glossary.drift_hint": "One or more locked glossary rules drifted. Re-translate to enforce strict terminology.",

        "action.expand": "Details",
        "action.collapse": "Hide",
        "action.copy": "Copy Trace",
        "action.copied": "Copied",
        "action.copy_help": "Copy Responses API reasoning trace to clipboard",
        "action.force_retranslate": "Force Glossary Re-Translate",
        "action.force_retranslate_compact": "Re-translate",
        "action.force_retranslate_help": "Bypass cache and re-translate with strict glossary constraints",
    ]

    package static let zhHans: [String: String] = [
        "reasoning.live": "思考中…",
        "reasoning.live_with_duration": "思考中… · %@",
        "reasoning.thought_for": "已思考 %@",
        "reasoning.completed_title": "思考轨迹",
        "reasoning.section_title": "Responses API 思考轨迹",
        "reasoning.waiting": "正在接收模型思考流…",
        "reasoning.ttft": "首字 %@",
        "reasoning.total_elapsed": "总耗时 %@",
        "reasoning.chars": "%d 字",
        "reasoning.steps_chars": "%d 步 · %d 字",

        "glossary.section_title": "术语命中审计",
        "glossary.verified_badge": "术语 %d/%d 全部命中",
        "glossary.drift_badge": "术语 %d/%d · %d 项偏移",
        "glossary.term_keep": "%@ · 保留原文",
        "glossary.term_map": "%@ → %@",
        "glossary.status.verified": "译文已准确命中",
        "glossary.status.drifted": "译文缺失或偏离约定",
        "glossary.drift_hint": "检测到锁定术语未按词库规范输出，可一键强制重译以严格对齐术语。",

        "action.expand": "详情",
        "action.collapse": "收起",
        "action.copy": "复制轨迹",
        "action.copied": "已复制",
        "action.copy_help": "复制 Responses API 实时思考轨迹到剪贴板",
        "action.force_retranslate": "强制按术语重译",
        "action.force_retranslate_compact": "强制重译",
        "action.force_retranslate_help": "跳过缓存并按当前专业术语词库重新流式翻译",
    ]

    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
