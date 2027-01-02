import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization table for Compose Live Streaming Translation,
/// Responses API Reasoning Trace, SQLite Glossary Compliance Audit & Streaming Back-Translation.
public enum ComposeStreamingTranslationL10n: Sendable {
    public static let enTable: [String: String] = [
        // Live status & controls
        "compose.stream_tr.status.streaming": "Streaming",
        "compose.stream_tr.status.thinking": "Thinking…",
        "compose.stream_tr.status.back_streaming": "Back-translating live…",
        "compose.stream_tr.status.stopped": "Stopped",
        "compose.stream_tr.stop": "Stop",
        "compose.stream_tr.stop.help": "Cancel live translation stream immediately",
        "compose.stream_tr.awaiting_tokens": "Calibrating register & waiting for first tokens…",

        // Telemetry badges
        "compose.stream_tr.telemetry.ttft": "TTFT %lldms",
        "compose.stream_tr.telemetry.elapsed_ms": "%lldms",
        "compose.stream_tr.telemetry.elapsed_s": "%.1fs",
        "compose.stream_tr.telemetry.speed": "%lld ch/s",
        "compose.stream_tr.telemetry.glossary": "Glossary %lld",

        // Collapsible reasoning trace
        "compose.stream_tr.reasoning.forward_title": "Cultural & Register Reasoning",
        "compose.stream_tr.reasoning.back_title": "Back-Translation Reasoning",
        "compose.stream_tr.reasoning.active": "Reasoning…",
        "compose.stream_tr.reasoning.chars": "%lld chars",

        // Glossary compliance strip & Quick-Save
        "compose.stream_tr.glossary.section": "Glossary Audit",
        "compose.stream_tr.glossary.honored_count": "%lld Locked OK",
        "compose.stream_tr.glossary.drifted_count": "%lld Drifted",
        "compose.stream_tr.glossary.locked_tag": "Locked",
        "compose.stream_tr.glossary.reenforce": "Re-enforce Glossary",
        "compose.stream_tr.glossary.reenforce.help": "Re-translate with strict glossary lock enforcement",
        "compose.stream_tr.glossary.save_cta": "Save Term",
        "compose.stream_tr.glossary.save_cta.help": "Lock a source ↔ target phrase pair into SQLite Glossary",
        "compose.stream_tr.glossary.popover.title": "Lock Phrase to Glossary",
        "compose.stream_tr.glossary.popover.source": "Source term (e.g. Plume Mail, SLA)",
        "compose.stream_tr.glossary.popover.target": "Target phrase (leave blank to keep original)",
        "compose.stream_tr.glossary.popover.keep_original": "Keep original term verbatim",
        "compose.stream_tr.glossary.popover.submit": "Save to Glossary",
        "compose.stream_tr.glossary.saved_feedback": "Saved “%@” to Glossary",
        "compose.stream_tr.glossary.no_matches_hint": "No glossary terms matched in this draft",

        // Back-translation fidelity verdicts
        "compose.stream_tr.verdict.exact": "Exact Fidelity",
        "compose.stream_tr.verdict.minor_nuance": "Minor Nuance",
        "compose.stream_tr.verdict.risky_drift": "Risky Drift",
        "compose.stream_tr.verdict.exact.help": "Numbers, dates, glossary terms, and tone align closely with your draft",
        "compose.stream_tr.verdict.minor_nuance.help": "Core facts match, with slight phrasing or emphasis differences",
        "compose.stream_tr.verdict.risky_drift.help": "Potential mismatch in facts, polarity, or locked glossary terms — review carefully",
    ]

    public static let zhHansTable: [String: String] = [
        // Live status & controls
        "compose.stream_tr.status.streaming": "流式翻译中",
        "compose.stream_tr.status.thinking": "思考中…",
        "compose.stream_tr.status.back_streaming": "实时回译核验中…",
        "compose.stream_tr.status.stopped": "已停止",
        "compose.stream_tr.stop": "停止",
        "compose.stream_tr.stop.help": "立即中止当前 AI 流式翻译",
        "compose.stream_tr.awaiting_tokens": "正在校准文化语气并等待首字输出…",

        // Telemetry badges
        "compose.stream_tr.telemetry.ttft": "首字 %lldms",
        "compose.stream_tr.telemetry.elapsed_ms": "%lldms",
        "compose.stream_tr.telemetry.elapsed_s": "%.1fs",
        "compose.stream_tr.telemetry.speed": "%lld 字/秒",
        "compose.stream_tr.telemetry.glossary": "术语库 %lld",

        // Collapsible reasoning trace
        "compose.stream_tr.reasoning.forward_title": "文化语气与术语思考轨迹",
        "compose.stream_tr.reasoning.back_title": "盲回译语义核验思考轨迹",
        "compose.stream_tr.reasoning.active": "思考中…",
        "compose.stream_tr.reasoning.chars": "%lld 字符",

        // Glossary compliance strip & Quick-Save
        "compose.stream_tr.glossary.section": "术语锁定审计",
        "compose.stream_tr.glossary.honored_count": "%lld 项已锁定",
        "compose.stream_tr.glossary.drifted_count": "%lld 项偏移",
        "compose.stream_tr.glossary.locked_tag": "原样锁定",
        "compose.stream_tr.glossary.reenforce": "强制锁定重译",
        "compose.stream_tr.glossary.reenforce.help": "按术语库严格约束重新流式翻译",
        "compose.stream_tr.glossary.save_cta": "存入术语库",
        "compose.stream_tr.glossary.save_cta.help": "将原文 ↔ 译文词对锁定到 SQLite 术语库",
        "compose.stream_tr.glossary.popover.title": "锁定词对到术语库",
        "compose.stream_tr.glossary.popover.source": "原文术语（如 Plume Mail、SLA）",
        "compose.stream_tr.glossary.popover.target": "固定译文（留空则保留原文）",
        "compose.stream_tr.glossary.popover.keep_original": "强制保留原文不翻译",
        "compose.stream_tr.glossary.popover.submit": "保存至术语库",
        "compose.stream_tr.glossary.saved_feedback": "已锁定「%@」到术语库",
        "compose.stream_tr.glossary.no_matches_hint": "当前草稿未命中已启用术语",

        // Back-translation fidelity verdicts
        "compose.stream_tr.verdict.exact": "语义精准一致",
        "compose.stream_tr.verdict.minor_nuance": "细微语气差异",
        "compose.stream_tr.verdict.risky_drift": "存在偏移风险",
        "compose.stream_tr.verdict.exact.help": "数字、日期、术语锁定与语气均与原草稿高度一致",
        "compose.stream_tr.verdict.minor_nuance.help": "核心事实一致，存在轻微表达或篇幅差异",
        "compose.stream_tr.verdict.risky_drift.help": "检测到事实项、否定语义或术语可能偏移，建议重点核对",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
