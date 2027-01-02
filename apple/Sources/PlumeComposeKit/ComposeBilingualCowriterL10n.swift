import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization catalog for Compose AI Streaming Bilingual Co-Writer
/// & Thread-Grounded Continuation Studio.
public enum ComposeBilingualCowriterL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar trigger
        "cowriter.toolbar.label": "Co-Writer",
        "cowriter.toolbar.help": "Streaming Bilingual Co-Writer & Thread-Grounded Continuation Studio",
        "cowriter.toolbar.accessibility": "Open Bilingual Streaming Co-Writer Studio",

        // Sheet header & status badges
        "cowriter.sheet.title": "Streaming Bilingual Co-Writer Studio",
        "cowriter.sheet.subtitle": "Stream thread-grounded next paragraphs with live reasoning, glossary locks, and native back-translation gloss",
        "cowriter.sheet.done": "Done",
        "cowriter.badge.voice_fmt": "Voice: %@",
        "cowriter.badge.glossary_fmt": "%lld Glossary",
        "cowriter.badge.glossary_none": "0 Glossary",
        "cowriter.badge.live_local_fmt": "Local AI · %@",
        "cowriter.badge.live_cloud_fmt": "Live AI · %@",
        "cowriter.badge.demo": "Demo Stream",
        "cowriter.badge.ai_off": "AI Off",

        // Grounding & controls
        "cowriter.grounding.draft_chars_fmt": "Draft: %lld chars",
        "cowriter.grounding.thread_linked": "Thread Grounded",
        "cowriter.grounding.no_thread": "Standalone Draft",
        "cowriter.grounding.recipient_fmt": "To: %@",
        "cowriter.grounding.load_sample": "Load Sample Draft",
        "cowriter.controls.target_lang": "Write In",
        "cowriter.controls.goal_label": "Continuation Goal",
        "cowriter.controls.intent_label": "Intent Nudge (Optional Native Hint)",
        "cowriter.controls.intent_placeholder": "What do you want to say next? (e.g. politely decline Wed, propose Fri 10:00 AM, confirm tax-inclusive PO)",
        "cowriter.controls.clear_intent": "Clear",

        // 4 Continuation Goals
        "cowriter.goal.continue_thought.title": "Finish Thought",
        "cowriter.goal.continue_thought.subtitle": "Continue current paragraph",
        "cowriter.goal.next_step_bridge.title": "Next Step & Timeline",
        "cowriter.goal.next_step_bridge.subtitle": "Propose owners & dates",
        "cowriter.goal.answer_open_question.title": "Answer Thread Point",
        "cowriter.goal.answer_open_question.subtitle": "Address open question",
        "cowriter.goal.cultural_closing.title": "Cultural Sign-Off",
        "cowriter.goal.cultural_closing.subtitle": "Natural closing bridge",

        // 3 Option Card Styles
        "cowriter.style.direct": "Smooth Direct Continuation",
        "cowriter.style.action_bridge": "Action & Timeline Bridge",
        "cowriter.style.warm_closing": "Warm Diplomatic Closing",

        // Actions & Telemetry
        "cowriter.action.stream": "Stream Continuations",
        "cowriter.action.restream": "Regenerate Stream",
        "cowriter.action.stop": "Stop",
        "cowriter.action.append": "Append to Draft",
        "cowriter.action.replace_last": "Replace Last Paragraph",
        "cowriter.action.copy": "Copy",
        "cowriter.action.copied": "Copied",
        "cowriter.action.undo_insert": "Undo Last Insert",
        "cowriter.action.open_settings": "Open AI Settings",
        "cowriter.hud.ttft": "TTFT",
        "cowriter.hud.elapsed": "Elapsed",
        "cowriter.hud.speed": "Speed",
        "cowriter.hud.glossary_fmt": "%lld Injected",

        // Reasoning Trace & Preview Cards
        "cowriter.reasoning.live": "Responses API Reasoning Live...",
        "cowriter.reasoning.title": "Responses API Reasoning Trace",
        "cowriter.reasoning.chars_fmt": "%lld chars",
        "cowriter.reasoning.expand": "Expand",
        "cowriter.reasoning.collapse": "Collapse",
        "cowriter.reasoning.copy": "Copy Trace",
        "cowriter.reasoning.copied": "Copied",
        "cowriter.preview.title": "Live Streaming Continuation Output",
        "cowriter.preview.streaming_badge": "Streaming",
        "cowriter.preview.notes_label": "Grounding Notes",

        // Option Card Labels
        "cowriter.card.back_gloss_title": "Native Back-Translation Gloss",
        "cowriter.card.rationale_title": "Nuance & Phrasing Note",
        "cowriter.card.preserved_terms_fmt": "Glossary: %@",
        "cowriter.card.preserved_numbers_fmt": "Facts: %@",
        "cowriter.card.streaming_placeholder": "Synthesizing continuation card...",

        // Banners, Empty & Status
        "cowriter.notice.privacy_title": "Cloud AI Blocked by Local-Only Privacy Mode",
        "cowriter.notice.privacy_subtitle": "Switch to a local AI endpoint or relax Compose Local-Only privacy settings to stream live continuations.",
        "cowriter.notice.ai_disabled_title": "AI Assistant Is Disabled",
        "cowriter.notice.ai_disabled_subtitle": "Enable AI in Settings to stream real Responses API continuations grounded in your draft, thread, and glossary.",
        "cowriter.empty.title": "Ready to Co-Write Your Next Paragraph",
        "cowriter.empty.subtitle": "Choose a target language and continuation goal, optionally type a quick intent nudge in your native language, and click Stream Continuations.",
        "cowriter.status.ready": "Ready",
        "cowriter.status.thinking": "Thinking...",
        "cowriter.status.streaming": "Streaming continuations...",
        "cowriter.status.canceled": "Stream stopped",
        "cowriter.status.completed": "3 continuations ready",
        "cowriter.status.inserted_fmt": "Inserted \"%@\" (signature preserved)",
        "cowriter.status.undone": "Restored pre-insert draft snapshot",
        "cowriter.toast.appended": "Appended continuation before signature",
        "cowriter.toast.replaced_last": "Replaced last paragraph before signature",
        "cowriter.toast.undone": "Restored draft prior to co-writer insert",
        "cowriter.toast.loaded_sample": "Loaded bilingual sample draft",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar trigger
        "cowriter.toolbar.label": "双语续写",
        "cowriter.toolbar.help": "写信 AI 流式双语续写与段落补全协作者工作室",
        "cowriter.toolbar.accessibility": "打开写信 AI 流式双语续写协作者工作室",

        // Sheet header & status badges
        "cowriter.sheet.title": "AI 流式双语续写与段落补全工作室",
        "cowriter.sheet.subtitle": "结合当前草稿、原邮件上下文、术语词库与写作风格 DNA，实时流式生成地道续写与母语反译",
        "cowriter.sheet.done": "完成",
        "cowriter.badge.voice_fmt": "文风：%@",
        "cowriter.badge.glossary_fmt": "%lld 条术语",
        "cowriter.badge.glossary_none": "0 条术语",
        "cowriter.badge.live_local_fmt": "本地 AI · %@",
        "cowriter.badge.live_cloud_fmt": "云端 AI · %@",
        "cowriter.badge.demo": "流式演示",
        "cowriter.badge.ai_off": "AI 未启用",

        // Grounding & controls
        "cowriter.grounding.draft_chars_fmt": "草稿：%lld 字",
        "cowriter.grounding.thread_linked": "已关联来信上下文",
        "cowriter.grounding.no_thread": "独立新邮件草稿",
        "cowriter.grounding.recipient_fmt": "收件人：%@",
        "cowriter.grounding.load_sample": "载入示例草稿",
        "cowriter.controls.target_lang": "续写语种",
        "cowriter.controls.goal_label": "续写意图模式",
        "cowriter.controls.intent_label": "中文意图提示（可选）",
        "cowriter.controls.intent_placeholder": "接下来想表达什么？（例如：婉拒周三，建议周五上午 10 点，确认报价含税）",
        "cowriter.controls.clear_intent": "清空",

        // 4 Continuation Goals
        "cowriter.goal.continue_thought.title": "顺承下文",
        "cowriter.goal.continue_thought.subtitle": "自然补全当前段落",
        "cowriter.goal.next_step_bridge.title": "下一步与排期",
        "cowriter.goal.next_step_bridge.subtitle": "推进负责人与时间",
        "cowriter.goal.answer_open_question.title": "回应来信要点",
        "cowriter.goal.answer_open_question.subtitle": "逐一解答未决问题",
        "cowriter.goal.cultural_closing.title": "地道礼貌收尾",
        "cowriter.goal.cultural_closing.subtitle": "顺滑衔接签名前结语",

        // 3 Option Card Styles
        "cowriter.style.direct": "自然承接续写",
        "cowriter.style.action_bridge": "下一步推进与确认",
        "cowriter.style.warm_closing": "地道礼貌收尾",

        // Actions & Telemetry
        "cowriter.action.stream": "流式生成续写",
        "cowriter.action.restream": "重新流式生成",
        "cowriter.action.stop": "停止",
        "cowriter.action.append": "追加到草稿",
        "cowriter.action.replace_last": "替换最后一段",
        "cowriter.action.copy": "复制",
        "cowriter.action.copied": "已复制",
        "cowriter.action.undo_insert": "撤销上次插入",
        "cowriter.action.open_settings": "打开 AI 设置",
        "cowriter.hud.ttft": "首字延迟",
        "cowriter.hud.elapsed": "耗时",
        "cowriter.hud.speed": "速率",
        "cowriter.hud.glossary_fmt": "已注入 %lld 条",

        // Reasoning Trace & Preview Cards
        "cowriter.reasoning.live": "Responses API 正在思考...",
        "cowriter.reasoning.title": "Responses API 推理轨迹",
        "cowriter.reasoning.chars_fmt": "%lld 字",
        "cowriter.reasoning.expand": "展开",
        "cowriter.reasoning.collapse": "收起",
        "cowriter.reasoning.copy": "复制轨迹",
        "cowriter.reasoning.copied": "已复制",
        "cowriter.preview.title": "实时流式生成预览",
        "cowriter.preview.streaming_badge": "流式输出中",
        "cowriter.preview.notes_label": "上下文锚点",

        // Option Card Labels
        "cowriter.card.back_gloss_title": "中文反译核对（Nuance Gloss）",
        "cowriter.card.rationale_title": "表达与分寸说明",
        "cowriter.card.preserved_terms_fmt": "锁定术语：%@",
        "cowriter.card.preserved_numbers_fmt": "保留事实：%@",
        "cowriter.card.streaming_placeholder": "正在流式组织续写段落...",

        // Banners, Empty & Status
        "cowriter.notice.privacy_title": "仅本地写信隐私模式已拦截云端 AI",
        "cowriter.notice.privacy_subtitle": "请切换为本地 AI 端点，或在隐私设置中放宽「仅本地翻译与写信」以启用实时流式续写。",
        "cowriter.notice.ai_disabled_title": "AI 助手尚未开启",
        "cowriter.notice.ai_disabled_subtitle": "请在设置中开启 AI，即可基于草稿、原邮件上下文与 SQLite 术语库实时流式生成续写方案。",
        "cowriter.empty.title": "随时为你流式接写下一段",
        "cowriter.empty.subtitle": "选择目标语言和续写意图，可选填一句中文想法，点击「流式生成续写」即可实时获得 3 组地道表达与反译。",
        "cowriter.status.ready": "就绪",
        "cowriter.status.thinking": "模型深度思考中...",
        "cowriter.status.streaming": "正在流式输出续写...",
        "cowriter.status.canceled": "已停止生成",
        "cowriter.status.completed": "已生成 3 组续写方案",
        "cowriter.status.inserted_fmt": "已插入「%@」（已无损保留签名）",
        "cowriter.status.undone": "已撤销插入并还原草稿快照",
        "cowriter.toast.appended": "已将续写段落追加到签名前",
        "cowriter.toast.replaced_last": "已替换最后一段并保留签名",
        "cowriter.toast.undone": "已撤销双语续写插入并还原草稿",
        "cowriter.toast.loaded_sample": "已载入双语演示草稿",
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
