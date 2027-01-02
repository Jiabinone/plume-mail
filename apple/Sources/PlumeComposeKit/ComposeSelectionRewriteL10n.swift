import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization catalog for the Compose Inline Selection & Span-Level
/// AI Bilingual Rewrite Studio.
public enum ComposeSelectionRewriteL10n: Sendable {
    public static let enTable: [String: String] = [
        // Polish Menu & Studio Header
        "sel_rw.menu.open": "Selection & Span Bilingual Rewrite...",
        "sel_rw.sheet.title": "Selection & Span Bilingual Rewrite Studio",
        "sel_rw.sheet.subtitle": "Target a highlighted selection or paragraph span with streaming AI rewrite, word diff, and blind back-translation",
        "sel_rw.sheet.done": "Done",

        // Badges
        "sel_rw.badge.demo": "Demo Mode",
        "sel_rw.badge.local_ai_fmt": "Local AI · %@",
        "sel_rw.badge.cloud_ai_fmt": "Live AI · %@",
        "sel_rw.badge.ai_off": "AI Off",
        "sel_rw.badge.glossary_fmt": "%lld Glossary",
        "sel_rw.badge.glossary_none": "0 Glossary",

        // Left Rail: Spans & Surrounding Context
        "sel_rw.rail.title": "Target Selection & Spans",
        "sel_rw.rail.count_fmt": "%lld spans",
        "sel_rw.rail.refresh": "Recapture",
        "sel_rw.rail.empty_title": "Draft Body Is Empty",
        "sel_rw.rail.empty_subtitle": "Type in the compose editor, highlight any phrase, or load a bilingual demo draft below.",
        "sel_rw.rail.load_demo": "Load Bilingual Demo Draft",
        "sel_rw.rail.context_title": "Surrounding Context (Read-Only)",
        "sel_rw.rail.context_prev": "Before",
        "sel_rw.rail.context_next": "After",
        "sel_rw.rail.context_none": "At draft boundary",
        "sel_rw.span.active_selection": "Editor Selection",
        "sel_rw.span.paragraph_fmt": "¶%lld",
        "sel_rw.span.range_fmt": "UTF-16 %lld+%lld",
        "sel_rw.lang.unknown": "AUTO",

        // Rewrite Actions
        "sel_rw.action.translate": "Translate Span",
        "sel_rw.action.translate.desc": "Turn native-language note into idiomatic target prose",
        "sel_rw.action.native_polish": "Native Polish",
        "sel_rw.action.native_polish.desc": "Remove L1 interference while preserving facts",
        "sel_rw.action.soften": "Diplomatic Soften",
        "sel_rw.action.soften.desc": "Soften blunt urgency without losing commitments",
        "sel_rw.action.tighten": "Executive Tighten",
        "sel_rw.action.tighten.desc": "Cut filler by ~35% with sharp clarity",
        "sel_rw.action.expand": "Expand Notes",
        "sel_rw.action.expand.desc": "Turn shorthand bullets into a polished paragraph",

        // Controls
        "sel_rw.controls.action_label": "Rewrite Mode",
        "sel_rw.controls.target_lang": "Target Language",
        "sel_rw.controls.instruction_label": "Micro-Instruction (Optional)",
        "sel_rw.controls.instruction_placeholder": "e.g. Keep Jan 20 UAT date and $11,500 verbatim, sound reassuring...",
        "sel_rw.controls.stream": "Stream Rewrite",
        "sel_rw.controls.restream": "Re-stream",

        // Notices
        "sel_rw.notice.privacy_title": "Cloud AI Blocked by Local-Only Privacy Mode",
        "sel_rw.notice.privacy_subtitle": "Switch to a local AI endpoint or relax Local-Only Compose Privacy to run live streaming rewrites.",
        "sel_rw.notice.ai_disabled_title": "AI Assistant Is Disabled",
        "sel_rw.notice.ai_disabled_subtitle": "Enable AI in Settings to stream real Responses API span rewrites and reasoning traces.",
        "sel_rw.action.open_ai_settings": "Open AI Settings",

        // Stream HUD & Reasoning Trace
        "sel_rw.stream.status_live": "Streaming",
        "sel_rw.stream.status_done": "Completed",
        "sel_rw.stream.status_canceled": "Stopped",
        "sel_rw.stream.hud_ttft_fmt": "TTFT %lldms",
        "sel_rw.stream.hud_speed_fmt": "%.0f ch/s",
        "sel_rw.stream.hud_elapsed_fmt": "%.1fs",
        "sel_rw.stream.hud_glossary_fmt": "%lld terms injected",
        "sel_rw.stream.stop": "Stop",
        "sel_rw.stream.retry": "Retry",
        "sel_rw.stream.reasoning_live": "Responses API Reasoning Live...",
        "sel_rw.stream.reasoning_title": "Model Reasoning",
        "sel_rw.stream.reasoning_chars_fmt": "%lld chars",
        "sel_rw.stream.expand": "Expand",
        "sel_rw.stream.collapse": "Collapse",
        "sel_rw.stream.copy_trace": "Copy Trace",
        "sel_rw.stream.copied": "Copied",
        "sel_rw.stream.streaming_placeholder": "Streaming targeted span rewrite...",

        // Diff, Back-Translation & Guard
        "sel_rw.diff.empty_title": "Select a Span & Stream a Targeted Rewrite",
        "sel_rw.diff.empty_subtitle": "Only the chosen selection or paragraph will be replaced in-place; the rest of your email and signature stay untouched.",
        "sel_rw.diff.original_label": "Original Span",
        "sel_rw.diff.candidate_label": "Rewritten Candidate",
        "sel_rw.diff.mode_clean": "Clean",
        "sel_rw.diff.mode_diff": "Word Diff",
        "sel_rw.diff.delta_even": "0% words",
        "sel_rw.diff.delta_fmt": "%@%lld%% words",
        "sel_rw.diff.back_translation_title": "Blind Back-Translation Verification",
        "sel_rw.diff.rationale_title": "Rewrite Rationale",
        "sel_rw.diff.glossary_matched_fmt": "Glossary locked: %@",
        "sel_rw.guard.clean_fmt": "Fact & Glossary Guard: %lld verified",
        "sel_rw.guard.clean_none": "Fact & Glossary Guard: Clean",
        "sel_rw.guard.warning_fmt": "Fact & Glossary Guard: %lld check(s)",
        "sel_rw.guard.cat.number": "Number",
        "sel_rw.guard.cat.date": "Date",
        "sel_rw.guard.cat.currency": "Currency",
        "sel_rw.guard.cat.percentage": "Percent",
        "sel_rw.guard.cat.url": "URL",
        "sel_rw.guard.cat.email": "Email",
        "sel_rw.guard.cat.glossary": "Glossary",
        "sel_rw.guard.detail.preserved": "Preserved",
        "sel_rw.guard.detail.missing": "Check wording or missing token",

        // Footer & Toasts
        "sel_rw.footer.replace_span": "Replace Span in Draft",
        "sel_rw.footer.undo_replace": "Undo Last Replace",
        "sel_rw.footer.copy_rewrite": "Copy Rewrite",
        "sel_rw.status.replaced": "Replaced selected span in draft (signature preserved)",
        "sel_rw.status.undone": "Restored draft prior to last span replacement",
        "sel_rw.status.replace_mismatch": "Draft changed underneath this span — recapture spans before replacing.",
        "sel_rw.toast.replaced": "Replaced target span in draft",
        "sel_rw.toast.undone": "Undid last span replacement",
        "sel_rw.toast.loaded_demo": "Loaded bilingual demo draft with mixed-language spans",
        "sel_rw.toast.recaptured": "Refreshed editor selection and paragraph spans",
    ]

    public static let zhHansTable: [String: String] = [
        // Polish Menu & Studio Header
        "sel_rw.menu.open": "局部选区流式双语改写...",
        "sel_rw.sheet.title": "写信局部选区 / 段落双语改写工作室",
        "sel_rw.sheet.subtitle": "精准锁定当前选中文本或单个自然段，流式输出改写、词级 Diff、盲回译与原地无损替换",
        "sel_rw.sheet.done": "完成",

        // Badges
        "sel_rw.badge.demo": "演示模式",
        "sel_rw.badge.local_ai_fmt": "本地 AI · %@",
        "sel_rw.badge.cloud_ai_fmt": "实时 AI · %@",
        "sel_rw.badge.ai_off": "AI 未开启",
        "sel_rw.badge.glossary_fmt": "%lld 条术语",
        "sel_rw.badge.glossary_none": "0 条术语",

        // Left Rail: Spans & Surrounding Context
        "sel_rw.rail.title": "目标选区与段落列表",
        "sel_rw.rail.count_fmt": "%lld 段",
        "sel_rw.rail.refresh": "重新捕获",
        "sel_rw.rail.empty_title": "草稿正文为空",
        "sel_rw.rail.empty_subtitle": "请先在写信窗口输入内容、划选局部句子，或一键载入双语混合演示草稿。",
        "sel_rw.rail.load_demo": "载入双语演示草稿",
        "sel_rw.rail.context_title": "前后文语境（仅作上下文参考）",
        "sel_rw.rail.context_prev": "上文",
        "sel_rw.rail.context_next": "下文",
        "sel_rw.rail.context_none": "位于草稿边界",
        "sel_rw.span.active_selection": "当前编辑器选区",
        "sel_rw.span.paragraph_fmt": "第 %lld 段",
        "sel_rw.span.range_fmt": "UTF-16 %lld+%lld",
        "sel_rw.lang.unknown": "自动",

        // Rewrite Actions
        "sel_rw.action.translate": "局部翻译",
        "sel_rw.action.translate.desc": "将穿插的母语粗稿译为贴合上下文的地道外语",
        "sel_rw.action.native_polish": "地道润色",
        "sel_rw.action.native_polish.desc": "消除中式/生硬直译腔，保留精确数字与专名",
        "sel_rw.action.soften": "外交降噪",
        "sel_rw.action.soften.desc": "柔化生硬催促语气，兼顾礼貌与核心诉求",
        "sel_rw.action.tighten": "高管精简",
        "sel_rw.action.tighten.desc": "压缩约 35% 冗余表述，突出结论与时间线",
        "sel_rw.action.expand": "母语速记扩写",
        "sel_rw.action.expand.desc": "将母语要点或提纲扩写为可直接发送的完整段落",

        // Controls
        "sel_rw.controls.action_label": "改写模式",
        "sel_rw.controls.target_lang": "目标语种",
        "sel_rw.controls.instruction_label": "微调指令（可选）",
        "sel_rw.controls.instruction_placeholder": "例如：保留 1月20日 与 $11,500 原样，语气更从容安抚...",
        "sel_rw.controls.stream": "流式改写",
        "sel_rw.controls.restream": "重新流式生成",

        // Notices
        "sel_rw.notice.privacy_title": "仅本地隐私模式已拦截云端 AI",
        "sel_rw.notice.privacy_subtitle": "请切换为本地 AI 端点，或在隐私设置中放宽「仅本地写信」限制以启用实时流式改写。",
        "sel_rw.notice.ai_disabled_title": "AI 助手尚未开启",
        "sel_rw.notice.ai_disabled_subtitle": "请在设置中开启 AI，即可通过 Responses API 实时流式改写选区并查看模型思考过程。",
        "sel_rw.action.open_ai_settings": "打开 AI 设置",

        // Stream HUD & Reasoning Trace
        "sel_rw.stream.status_live": "流式生成中",
        "sel_rw.stream.status_done": "已完成",
        "sel_rw.stream.status_canceled": "已停止",
        "sel_rw.stream.hud_ttft_fmt": "首字 %lldms",
        "sel_rw.stream.hud_speed_fmt": "%.0f 字/秒",
        "sel_rw.stream.hud_elapsed_fmt": "%.1fs",
        "sel_rw.stream.hud_glossary_fmt": "已注入 %lld 条术语",
        "sel_rw.stream.stop": "停止",
        "sel_rw.stream.retry": "重试",
        "sel_rw.stream.reasoning_live": "模型思考过程实时输出中...",
        "sel_rw.stream.reasoning_title": "模型思考过程",
        "sel_rw.stream.reasoning_chars_fmt": "%lld 字",
        "sel_rw.stream.expand": "展开",
        "sel_rw.stream.collapse": "收起",
        "sel_rw.stream.copy_trace": "复制思考过程",
        "sel_rw.stream.copied": "已复制",
        "sel_rw.stream.streaming_placeholder": "正在结合前后文流式改写选定片段...",

        // Diff, Back-Translation & Guard
        "sel_rw.diff.empty_title": "选择选区或段落，启动局部流式改写",
        "sel_rw.diff.empty_subtitle": "仅原地替换所选局部范围，邮件其余已定稿段落与末尾签名均保持完全不动。",
        "sel_rw.diff.original_label": "原片段",
        "sel_rw.diff.candidate_label": "改写候选",
        "sel_rw.diff.mode_clean": "纯净预览",
        "sel_rw.diff.mode_diff": "词级 Diff",
        "sel_rw.diff.delta_even": "字数持平",
        "sel_rw.diff.delta_fmt": "%@%lld%% 字数",
        "sel_rw.diff.back_translation_title": "盲回译核验",
        "sel_rw.diff.rationale_title": "改写说明",
        "sel_rw.diff.glossary_matched_fmt": "已锁术语：%@",
        "sel_rw.guard.clean_fmt": "事实与术语守卫：%lld 项已保真",
        "sel_rw.guard.clean_none": "事实与术语守卫：无异常",
        "sel_rw.guard.warning_fmt": "事实与术语守卫：%lld 项需核对",
        "sel_rw.guard.cat.number": "数字",
        "sel_rw.guard.cat.date": "日期",
        "sel_rw.guard.cat.currency": "金额",
        "sel_rw.guard.cat.percentage": "百分比",
        "sel_rw.guard.cat.url": "链接",
        "sel_rw.guard.cat.email": "邮箱",
        "sel_rw.guard.cat.glossary": "术语库",
        "sel_rw.guard.detail.preserved": "完整保留",
        "sel_rw.guard.detail.missing": "请核对措辞或缺失项",

        // Footer & Toasts
        "sel_rw.footer.replace_span": "原地替换选区",
        "sel_rw.footer.undo_replace": "撤销上次替换",
        "sel_rw.footer.copy_rewrite": "复制改写结果",
        "sel_rw.status.replaced": "已原地精准替换选定片段（签名已无损保留）",
        "sel_rw.status.undone": "已恢复替换前的草稿快照",
        "sel_rw.status.replace_mismatch": "草稿内容在打开后已发生变化，请重新捕获选区后再替换。",
        "sel_rw.toast.replaced": "已原地替换选中段落",
        "sel_rw.toast.undone": "已撤销上次选区替换",
        "sel_rw.toast.loaded_demo": "已载入中英混写演示草稿",
        "sel_rw.toast.recaptured": "已重新捕获编辑器选区与自然段",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let table = isZh ? zhHansTable : enTable
        if let hit = table[key] {
            return hit
        }
        if let fallback = enTable[key] {
            return fallback
        }
        return key
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
