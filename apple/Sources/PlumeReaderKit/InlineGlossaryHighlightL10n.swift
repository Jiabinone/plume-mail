import Foundation

/// Bilingual EN / ZH-Hans localization table (100% key parity) for Reader Inline Glossary Highlights
/// and the Interactive Term Inspector & Live Refiner Studio.
public enum InlineGlossaryHighlightL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        if resolvedLocaleCode(from: localeCode) == "zh-Hans", let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        format(key, localeCode: localeCode, arguments: args)
    }

    public static func format(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: arguments)
    }

    public static var enKeys: Set<String> { Set(en.keys) }
    public static var zhHansKeys: Set<String> { Set(zhHans.keys) }

    private static let en: [String: String] = [
        "toggle.label": "Terms",
        "toggle.help.on": "Hide inline glossary term highlights",
        "toggle.help.off": "Show inline glossary term highlights",
        "toggle.drift_badge": "%lld drift",

        "status.matchedTarget": "Compliant",
        "status.preservedOriginal": "Preserved",
        "status.drift": "Drift Detected",
        "status.matchedTarget.desc": "Translation strictly matches the locked glossary target.",
        "status.preservedOriginal.desc": "Original proper noun or acronym is preserved verbatim.",
        "status.drift.desc": "Source term appears in the email, but the locked rule was missed or rewritten.",

        "ribbon.title": "Glossary Highlights",
        "ribbon.hits_summary": "%lld term hits",
        "ribbon.hits_with_drift": "%1$lld term hits · %2$lld drift",
        "ribbon.drift_pill": "%lld drift",
        "ribbon.demo_badge": "Demo",
        "ribbon.prev_help": "Jump to previous highlighted occurrence",
        "ribbon.next_help": "Jump to next highlighted occurrence",
        "ribbon.hide": "Hide",
        "ribbon.empty": "No glossary rules matched this message.",

        "inspector.title": "Glossary Term Inspector",
        "inspector.subtitle": "Audit compliance, stream contextual paragraph fixes, or tune glossary rules live.",
        "inspector.close": "Close inspector",
        "inspector.source_label": "Source Term",
        "inspector.expected_label": "Locked Rule",
        "inspector.preserve_badge": "Keep Original",
        "inspector.locked_target_badge": "Locked Target",
        "inspector.note_label": "Domain Note",
        "inspector.occurrences": "%lld hits in message",
        "inspector.jump_prev": "Prev",
        "inspector.jump_next": "Next",
        "inspector.paragraph_badge": "Paragraph #%lld",
        "inspector.source_excerpt": "Original Context",
        "inspector.translated_excerpt": "Current Translation",
        "inspector.no_translation_excerpt": "No translated paragraph yet — run AI refinement below to generate a compliant translation.",
        "inspector.demo_badge": "Demo Term",

        "refiner.title": "AI Context & Paragraph Refiner",
        "refiner.start_btn": "Explain & Refine Paragraph",
        "refiner.retry_btn": "Re-run Refiner",
        "refiner.stop_btn": "Stop",
        "refiner.streaming_hint": "Streaming contextual explanation and glossary-compliant paragraph…",
        "refiner.empty_hint": "Run live streaming AI to explain how this term functions here and rewrite the paragraph with strict glossary compliance.",
        "refiner.reasoning.live": "Thinking live…",
        "refiner.reasoning.title": "Reasoning trace",
        "refiner.reasoning.chars": "%lld chars",
        "refiner.telemetry.ttft": "TTFT %lldms",
        "refiner.telemetry.cps": "%.0f ch/s",
        "refiner.telemetry.glossary": "%lld rules injected",
        "refiner.usage_label": "Contextual Usage Note",
        "refiner.revised_label": "Glossary-Compliant Paragraph",
        "refiner.apply_btn": "Apply Fix to Current Translation",
        "refiner.applied_toast": "Updated paragraph #%lld and saved to translation cache",
        "refiner.canceled_hint": "Streaming stopped. Partial output kept.",
        "refiner.ai_disabled_hint": "Enable AI in Settings to stream live paragraph refinement.",
        "refiner.open_settings": "Open AI Settings",
        "refiner.copy_revised": "Copy",
        "refiner.copied": "Copied",
        "refiner.demo_stream_badge": "Demo Stream",
        "refiner.live_stream_badge": "Live Stream",

        "editor.toggle_title": "Edit Glossary Rule Live",
        "editor.target_label": "Target Translation",
        "editor.target_placeholder": "Enter locked translation (e.g. Service Level Agreement (SLA))",
        "editor.preserve_toggle": "Keep original term verbatim",
        "editor.note_label": "Context Note",
        "editor.note_placeholder": "Optional domain note or usage constraint…",
        "editor.save_btn": "Save Rule",
        "editor.disable_btn": "Disable Rule",
        "editor.saved_toast": "Saved glossary rule for \"%@\"",
        "editor.disabled_toast": "Disabled glossary rule for \"%@\"",
        "editor.empty_target_hint": "Enter a target translation or enable \"Keep original term verbatim\".",
    ]

    private static let zhHans: [String: String] = [
        "toggle.label": "术语高亮",
        "toggle.help.on": "隐藏正文中的行内术语高亮",
        "toggle.help.off": "显示正文中的行内术语高亮",
        "toggle.drift_badge": "%lld 处漂移",

        "status.matchedTarget": "已遵守",
        "status.preservedOriginal": "原文保留",
        "status.drift": "检测到漂移",
        "status.matchedTarget.desc": "当前译文严格命中了词库锁定的目标译法。",
        "status.preservedOriginal.desc": "该专有名词或品牌缩写已按规则完整保留原文。",
        "status.drift.desc": "原文命中该锁定术语，但译文中未出现锁定译法或保留原词，建议精校。",

        "ribbon.title": "行内术语标注",
        "ribbon.hits_summary": "%lld 项术语命中",
        "ribbon.hits_with_drift": "%1$lld 项术语命中 · %2$lld 处漂移",
        "ribbon.drift_pill": "%lld 处漂移",
        "ribbon.demo_badge": "演示",
        "ribbon.prev_help": "定位到正文中上一处命中",
        "ribbon.next_help": "定位到正文中下一处命中",
        "ribbon.hide": "隐藏",
        "ribbon.empty": "当前邮件未命中已启用的术语规则。",

        "inspector.title": "术语检查与段落精校",
        "inspector.subtitle": "核查术语合规状态、流式精校所在段落并写回译文，或即时微调词库规则。",
        "inspector.close": "关闭术语检查器",
        "inspector.source_label": "源术语",
        "inspector.expected_label": "锁定规则",
        "inspector.preserve_badge": "保留原文",
        "inspector.locked_target_badge": "锁定译法",
        "inspector.note_label": "领域备注",
        "inspector.occurrences": "本邮件出现 %lld 次",
        "inspector.jump_prev": "上一处",
        "inspector.jump_next": "下一处",
        "inspector.paragraph_badge": "第 %lld 段",
        "inspector.source_excerpt": "原文所在段落",
        "inspector.translated_excerpt": "当前译文段落",
        "inspector.no_translation_excerpt": "当前暂无该段译文，可点击下方「AI 语境解析与段落精校」流式生成合规译文。",
        "inspector.demo_badge": "演示词条",

        "refiner.title": "AI 语境解析与段落精校",
        "refiner.start_btn": "解析并精校段落",
        "refiner.retry_btn": "重新精校",
        "refiner.stop_btn": "停止",
        "refiner.streaming_hint": "正在流式输出语境解析与严格遵守词库的修正段落…",
        "refiner.empty_hint": "点击启动实时流式精校，解析该术语在当前邮件语境中的用法并生成严格合规的修正段落。",
        "refiner.reasoning.live": "深度思考中…",
        "refiner.reasoning.title": "思考轨迹",
        "refiner.reasoning.chars": "%lld 字",
        "refiner.telemetry.ttft": "首字 %lldms",
        "refiner.telemetry.cps": "%.0f 字/秒",
        "refiner.telemetry.glossary": "已注入 %lld 条词库",
        "refiner.usage_label": "双语语境用法说明",
        "refiner.revised_label": "术语合规修正段落",
        "refiner.apply_btn": "应用修正到当前译文",
        "refiner.applied_toast": "已更新第 %lld 段译文并写入本地缓存",
        "refiner.canceled_hint": "已停止生成，保留当前已输出内容。",
        "refiner.ai_disabled_hint": "请在「设置 → AI」启用模型后使用实时流式精校。",
        "refiner.open_settings": "打开 AI 设置",
        "refiner.copy_revised": "复制",
        "refiner.copied": "已复制",
        "refiner.demo_stream_badge": "演示流",
        "refiner.live_stream_badge": "实时流",

        "editor.toggle_title": "即时微调术语规则",
        "editor.target_label": "锁定目标译法",
        "editor.target_placeholder": "输入强制目标译法（如 服务级别协议 (SLA)）",
        "editor.preserve_toggle": "保留原文（不翻译）",
        "editor.note_label": "领域备注",
        "editor.note_placeholder": "可选：补充适用语境或行业说明…",
        "editor.save_btn": "保存规则",
        "editor.disable_btn": "停用此规则",
        "editor.saved_toast": "已更新「%@」术语规则并同步词库",
        "editor.disabled_toast": "已停用「%@」术语规则",
        "editor.empty_target_hint": "请输入目标译法，或开启「保留原文」。",
    ]
}
