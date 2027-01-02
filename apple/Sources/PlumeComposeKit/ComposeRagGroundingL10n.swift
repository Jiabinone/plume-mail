import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization catalog for Compose Cross-Inbox Bilingual RAG Grounding
/// & Prior-Commitment Copilot Studio.
public enum ComposeRagGroundingL10n: Sendable {
    public static let enTable: [String: String] = [
        // Polish Menu Entry
        "rag.menu.open": "Cross-Inbox RAG Grounding & Audit...",

        // Studio Sheet Header & Badges
        "rag.sheet.title": "Cross-Inbox RAG Grounding Copilot",
        "rag.sheet.subtitle": "Recall cross-language email history, audit prior commitments, and stream cited bilingual replies",
        "rag.sheet.done": "Done",
        "rag.badge.demo": "Demo Mode",
        "rag.badge.local_ai_fmt": "Local AI · %@",
        "rag.badge.cloud_ai_fmt": "Live AI · %@",
        "rag.badge.ai_off": "AI Off",
        "rag.badge.glossary_fmt": "%lld Glossary",
        "rag.badge.glossary_none": "0 Glossary",

        // Draft Context Summary Bar
        "rag.context.to_fmt": "To: %@",
        "rag.context.to_none": "No recipient yet",
        "rag.context.subject_fmt": "Subject: %@",
        "rag.context.subject_none": "(No subject)",
        "rag.context.pinned_fmt": "%lld/%lld Pinned",
        "rag.context.load_demo_draft": "Load Demo Conflict Draft",

        // Tabs
        "rag.tab.evidence": "Evidence & Quotes",
        "rag.tab.consistency_audit": "Consistency Audit",
        "rag.tab.grounded_draft": "Grounded Bilingual Draft",

        // Smart Query Chips
        "rag.chip.recipient_fmt": "History with %@",
        "rag.chip.topic_fmt": "Topic: %@",
        "rag.chip.pricing": "Quotes & Pricing",
        "rag.chip.deadlines": "Delivery & Deadlines",
        "rag.chip.recent": "Recent Commitments",

        // Evidence Search & Cards (Tab 1)
        "rag.evidence.search_placeholder": "Search inbox in any language (e.g. quote, SLA, delivery date, Kenji)...",
        "rag.evidence.search_button": "Recall",
        "rag.evidence.clear_search": "Clear",
        "rag.evidence.searching": "Searching cross-inbox threads...",
        "rag.evidence.ai_recall_summary": "Cross-Inbox Recall Summary",
        "rag.evidence.pinned_header_fmt": "Pinned %lld of %lld authoritative sources for audit & drafting",
        "rag.evidence.empty_title": "No Matching Historical Emails Found",
        "rag.evidence.empty_subtitle": "Try another keyword or click a smart query chip above to recall cross-language inbox context.",
        "rag.evidence.pin": "Pin",
        "rag.evidence.pinned": "Pinned",
        "rag.evidence.translate_verify": "Translate & Verify",
        "rag.evidence.translating": "Translating...",
        "rag.evidence.translated_badge": "Bilingual Check",
        "rag.evidence.insert_quote": "Insert Quote",
        "rag.evidence.insert_bilingual_quote": "Insert Bilingual Quote",
        "rag.evidence.reason_recipient": "Matches recipient / organization",
        "rag.evidence.reason_facts": "Contains figures, dates, or SLA terms",
        "rag.evidence.reason_semantic": "Cross-inbox semantic match",
        "rag.evidence.reason_subject": "Related thread subject",
        "rag.evidence.reason_recent": "Recent inbox correspondence",

        // Stream Panel & Reasoning Trace
        "rag.stream.reasoning_live": "Responses API Reasoning Live...",
        "rag.stream.reasoning_title": "Responses API Reasoning Trace",
        "rag.stream.reasoning_chars_fmt": "%lld chars",
        "rag.stream.expand": "Expand",
        "rag.stream.collapse": "Collapse",
        "rag.stream.copy_trace": "Copy Trace",
        "rag.stream.copied": "Copied",
        "rag.stream.status_live": "Streaming",
        "rag.stream.status_done": "Completed",
        "rag.stream.status_canceled": "Stopped",
        "rag.stream.hud_ttft_fmt": "TTFT %lldms",
        "rag.stream.hud_speed_fmt": "%.0f ch/s",
        "rag.stream.hud_elapsed_fmt": "%.1fs",
        "rag.stream.hud_glossary_fmt": "%lld terms injected",
        "rag.stream.stop": "Stop",
        "rag.stream.retry": "Retry",
        "rag.stream.streaming_placeholder": "Streaming real-time response...",

        // Consistency Audit (Tab 2)
        "rag.audit.intro": "Compare your current draft against pinned historical emails to catch price, date, or SLA contradictions before sending.",
        "rag.audit.run": "Stream Consistency Audit",
        "rag.audit.rerun": "Re-run Audit",
        "rag.audit.no_pinned_title": "Pin at least 1 evidence card first",
        "rag.audit.no_pinned_subtitle": "Go to Evidence & Quotes and pin 1–5 historical emails to audit your draft against them.",
        "rag.audit.empty_title": "Ready to Audit Prior Commitments",
        "rag.audit.empty_subtitle": "Click Stream Consistency Audit to check numbers, dates, scope, and unaddressed promises in real time.",
        "rag.audit.append_fix": "Append Suggested Fix",
        "rag.audit.copy_report": "Copy Audit",
        "rag.audit.go_evidence": "Select Evidence",

        // Grounded Bilingual Draft (Tab 3)
        "rag.draft.target_lang": "Target Language",
        "rag.draft.tone": "Cultural Tone",
        "rag.draft.intent": "Writing Intent",
        "rag.draft.custom_note_label": "Extra Instruction (Optional)",
        "rag.draft.custom_note_placeholder": "e.g. Acknowledge the $11,500 commitment and confirm Jan 15 UAT milestone...",
        "rag.draft.back_translation_toggle": "Include native back-translation check",
        "rag.draft.generate": "Stream Grounded Draft",
        "rag.draft.regenerate": "Regenerate Draft",
        "rag.draft.empty_title": "Ready to Stream Evidence-Grounded Draft",
        "rag.draft.empty_subtitle": "Choose target language, tone, and intent to draft an idiomatic bilingual paragraph anchored in your pinned history.",
        "rag.draft.target_section": "Grounded Target Draft",
        "rag.draft.back_translation_section": "Native Back-Translation Verification",
        "rag.draft.cited_sources_fmt": "Cited: %@",
        "rag.draft.insert_end": "Insert at End",
        "rag.draft.replace_body": "Replace Draft Body",
        "rag.draft.copy_draft": "Copy Draft",

        // Intents
        "rag.intent.confirm_with_citation": "Confirm with Citation",
        "rag.intent.clarify_change": "Clarify Change Politely",
        "rag.intent.align_milestones": "Align Milestones",
        "rag.intent.answer_with_history": "Answer Using History",

        // Tones
        "rag.tone.professional": "Professional",
        "rag.tone.warm": "Warm",
        "rag.tone.executive": "Executive",
        "rag.tone.concise": "Concise",

        // Privacy / AI Disabled Notices & Footer Actions
        "rag.notice.privacy_title": "Cloud AI Blocked by Local-Only Privacy Mode",
        "rag.notice.privacy_subtitle": "Switch to a local AI endpoint or relax Local-Only Compose Privacy to stream live audits and drafts.",
        "rag.notice.ai_disabled_title": "AI Assistant Is Disabled",
        "rag.notice.ai_disabled_subtitle": "Enable AI in Settings to stream real Responses API audits and bilingual drafts.",
        "rag.action.open_ai_settings": "Open AI Settings",
        "rag.action.undo_last": "Undo Last Insert",

        // Quotes & Toasts
        "rag.quote.header_fmt": "On %@, %@ wrote (%@):",
        "rag.quote.translation_prefix": "[Translation] ",
        "rag.toast.inserted_end": "Inserted grounded content before signature",
        "rag.toast.replaced_body": "Replaced draft body (signature preserved)",
        "rag.toast.inserted_quote": "Inserted historical quote into draft",
        "rag.toast.undone": "Undid last RAG Copilot insertion",
        "rag.toast.pin_limit_fmt": "You can pin up to %lld evidence cards at a time",
        "rag.toast.loaded_demo_draft": "Loaded demo draft with prior-commitment mismatch",
        "rag.status.inserted": "Applied to draft (signature preserved)",
        "rag.status.undone": "Restored previous draft snapshot",
    ]

    public static let zhHansTable: [String: String] = [
        // Polish Menu Entry
        "rag.menu.open": "跨邮箱上下文溯源与核验...",

        // Studio Sheet Header & Badges
        "rag.sheet.title": "跨邮箱上下文溯源与核验副驾",
        "rag.sheet.subtitle": "跨语种检索历史往来邮件，流式审计承诺冲突，并基于权威证据生成地道双语段落",
        "rag.sheet.done": "完成",
        "rag.badge.demo": "演示模式",
        "rag.badge.local_ai_fmt": "本地 AI · %@",
        "rag.badge.cloud_ai_fmt": "实时 AI · %@",
        "rag.badge.ai_off": "AI 未开启",
        "rag.badge.glossary_fmt": "%lld 条术语",
        "rag.badge.glossary_none": "0 条术语",

        // Draft Context Summary Bar
        "rag.context.to_fmt": "收件人：%@",
        "rag.context.to_none": "暂未填写收件人",
        "rag.context.subject_fmt": "主题：%@",
        "rag.context.subject_none": "（无主题）",
        "rag.context.pinned_fmt": "已固定 %lld/%lld 条证据",
        "rag.context.load_demo_draft": "载入演示冲突草稿",

        // Tabs
        "rag.tab.evidence": "跨邮箱证据与引用",
        "rag.tab.consistency_audit": "历史承诺一致性审计",
        "rag.tab.grounded_draft": "基于证据流式起草",

        // Smart Query Chips
        "rag.chip.recipient_fmt": "与 %@ 的往来",
        "rag.chip.topic_fmt": "议题：%@",
        "rag.chip.pricing": "报价与金额",
        "rag.chip.deadlines": "交付与截止日",
        "rag.chip.recent": "近期历史承诺",

        // Evidence Search & Cards (Tab 1)
        "rag.evidence.search_placeholder": "跨语种检索全邮箱（如：报价、SLA、交付日期、Kenji）...",
        "rag.evidence.search_button": "检索",
        "rag.evidence.clear_search": "清空",
        "rag.evidence.searching": "正在跨邮箱检索历史会话...",
        "rag.evidence.ai_recall_summary": "跨邮箱语义召回摘要",
        "rag.evidence.pinned_header_fmt": "已固定 %lld / %lld 条权威证据用于后续核验与起草",
        "rag.evidence.empty_title": "未检索到匹配的历史邮件",
        "rag.evidence.empty_subtitle": "可更换中/英/日文关键词，或点击上方智能检索芯片快速召回历史往来证据。",
        "rag.evidence.pin": "固定",
        "rag.evidence.pinned": "已固定",
        "rag.evidence.translate_verify": "译文核验",
        "rag.evidence.translating": "翻译中...",
        "rag.evidence.translated_badge": "双语核验",
        "rag.evidence.insert_quote": "插入引用",
        "rag.evidence.insert_bilingual_quote": "插入双语引用",
        "rag.evidence.reason_recipient": "匹配当前收件人/组织域名",
        "rag.evidence.reason_facts": "包含报价、日期或 SLA 关键事实",
        "rag.evidence.reason_semantic": "跨邮箱语义高度相关",
        "rag.evidence.reason_subject": "与当前草稿主题关联",
        "rag.evidence.reason_recent": "近期历史往来邮件",

        // Stream Panel & Reasoning Trace
        "rag.stream.reasoning_live": "Responses API 实时思考中...",
        "rag.stream.reasoning_title": "Responses API 思考过程",
        "rag.stream.reasoning_chars_fmt": "%lld 字符",
        "rag.stream.expand": "展开",
        "rag.stream.collapse": "收起",
        "rag.stream.copy_trace": "复制思考",
        "rag.stream.copied": "已复制",
        "rag.stream.status_live": "流式输出中",
        "rag.stream.status_done": "已完成",
        "rag.stream.status_canceled": "已停止",
        "rag.stream.hud_ttft_fmt": "首字 %lldms",
        "rag.stream.hud_speed_fmt": "%.0f 字/秒",
        "rag.stream.hud_elapsed_fmt": "%.1f秒",
        "rag.stream.hud_glossary_fmt": "已注入 %lld 条术语",
        "rag.stream.stop": "停止",
        "rag.stream.retry": "重试",
        "rag.stream.streaming_placeholder": "正在实时接收流式输出...",

        // Consistency Audit (Tab 2)
        "rag.audit.intro": "将当前草稿与已固定历史证据实时逐条比对，发信前精准拦截金额、日期、交付范围冲突与漏提承诺。",
        "rag.audit.run": "开始流式一致性审计",
        "rag.audit.rerun": "重新审计",
        "rag.audit.no_pinned_title": "请先固定至少 1 条历史证据",
        "rag.audit.no_pinned_subtitle": "前往「跨邮箱证据与引用」勾选固定 1–5 条历史邮件，作为承诺一致性审计的权威依据。",
        "rag.audit.empty_title": "随时核验历史承诺一致性",
        "rag.audit.empty_subtitle": "点击「开始流式一致性审计」，实时核查草稿中的报价、截止日、范围与遗漏承诺并给出修正建议句。",
        "rag.audit.append_fix": "追加建议修正句",
        "rag.audit.copy_report": "复制审计报告",
        "rag.audit.go_evidence": "去选证据",

        // Grounded Bilingual Draft (Tab 3)
        "rag.draft.target_lang": "目标语言",
        "rag.draft.tone": "文化语气",
        "rag.draft.intent": "写作意图",
        "rag.draft.custom_note_label": "补充写作说明（可选）",
        "rag.draft.custom_note_placeholder": "例如：确认维持 $11,500 报价并对齐 1 月 15 日 UAT 冻结节点...",
        "rag.draft.back_translation_toggle": "附带母语回译核验段",
        "rag.draft.generate": "流式生成双语段落",
        "rag.draft.regenerate": "重新流式生成",
        "rag.draft.empty_title": "基于权威历史证据流式起草",
        "rag.draft.empty_subtitle": "选择目标语种、文化语气与写作意图，结合已固定历史邮件实时生成可溯源的地道外语段落与母语回译。",
        "rag.draft.target_section": "可插入目标语段落",
        "rag.draft.back_translation_section": "母语回译核验",
        "rag.draft.cited_sources_fmt": "已溯源：%@",
        "rag.draft.insert_end": "插入正文末尾",
        "rag.draft.replace_body": "替换草稿正文",
        "rag.draft.copy_draft": "复制段落",

        // Intents
        "rag.intent.confirm_with_citation": "引用历史并确认",
        "rag.intent.clarify_change": "礼貌澄清变更",
        "rag.intent.align_milestones": "对齐交付里程碑",
        "rag.intent.answer_with_history": "依据往来直接答复",

        // Tones
        "rag.tone.professional": "专业商务",
        "rag.tone.warm": "温和亲切",
        "rag.tone.executive": "高管精炼",
        "rag.tone.concise": "直截了当",

        // Privacy / AI Disabled Notices & Footer Actions
        "rag.notice.privacy_title": "仅本地写信隐私模式已拦截云端 AI",
        "rag.notice.privacy_subtitle": "请切换为本地 AI 端点，或在隐私设置中放宽「仅本地翻译与写信」以启用流式审计与起草。",
        "rag.notice.ai_disabled_title": "AI 助手尚未开启",
        "rag.notice.ai_disabled_subtitle": "请在设置中开启 AI，即可通过 Responses API 实时流式审计承诺冲突并起草双语段落。",
        "rag.action.open_ai_settings": "打开 AI 设置",
        "rag.action.undo_last": "撤销上次插入",

        // Quotes & Toasts
        "rag.quote.header_fmt": "%@，%@ 在《%@》中提到：",
        "rag.quote.translation_prefix": "[译文] ",
        "rag.toast.inserted_end": "已将溯源内容插入签名前",
        "rag.toast.replaced_body": "已替换草稿正文并保留签名",
        "rag.toast.inserted_quote": "已将历史邮件引用插入正文",
        "rag.toast.undone": "已撤销上次插入并还原草稿",
        "rag.toast.pin_limit_fmt": "最多可同时固定 %lld 条历史证据",
        "rag.toast.loaded_demo_draft": "已载入含报价/日期冲突的演示草稿",
        "rag.status.inserted": "已写入草稿（已无损保留签名）",
        "rag.status.undone": "已撤销上次插入并恢复草稿快照",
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
