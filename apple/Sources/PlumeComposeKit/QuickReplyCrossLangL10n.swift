import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization dictionary for Quick Reply Cross-Language AI Assistant.
public enum QuickReplyCrossLangL10n: Sendable {
    public static let enTable: [String: String] = [
        // Tones
        "quick_reply.ai.tone.concise": "Concise",
        "quick_reply.ai.tone.concise.sub": "Crisp & direct in 2–4 sentences",
        "quick_reply.ai.tone.warm": "Warm",
        "quick_reply.ai.tone.warm.sub": "Friendly & collaborative tone",
        "quick_reply.ai.tone.formal": "Formal",
        "quick_reply.ai.tone.formal.sub": "Polished & courteous business register",
        "quick_reply.ai.tone.executive": "Executive",
        "quick_reply.ai.tone.executive.sub": "Decisive, high-clarity summary",

        // Quick AI intent presets
        "quick_reply.ai.intent.confirm_accept": "Confirm & Agree",
        "quick_reply.ai.intent.confirm_accept.help": "Draft a reply confirming agreement in the target language",
        "quick_reply.ai.intent.polite_decline": "Polite Decline",
        "quick_reply.ai.intent.polite_decline.help": "Draft a tactful, polite refusal in the target language",
        "quick_reply.ai.intent.ask_details": "Ask Details",
        "quick_reply.ai.intent.ask_details.help": "Draft a reply asking clarifying questions in the target language",
        "quick_reply.ai.intent.propose_next_step": "Next Step",
        "quick_reply.ai.intent.propose_next_step.help": "Draft a reply proposing the next action in the target language",

        // Assistant bar
        "quick_reply.ai.sender_badge.match": "Sender: %@ · Match",
        "quick_reply.ai.sender_badge.override": "Sender: %@ → %@",
        "quick_reply.ai.menu.match_sender": "Match Sender Language (%@)",
        "quick_reply.ai.menu.target_section": "Reply Language",
        "quick_reply.ai.menu.tone_section": "Business Tone",
        "quick_reply.ai.cta.draft": "AI Draft",
        "quick_reply.ai.cta.note_to_target": "Note → %@",
        "quick_reply.ai.cta.draft_help": "Generate a %@ reply from your note or thread context (⌥⌘G)",
        "quick_reply.ai.cta.translate_only": "Translate Draft",
        "quick_reply.ai.cta.translate_only_help": "Translate your current draft directly into %@ without rewriting intent",
        "quick_reply.ai.cta.generating": "Drafting in %@...",
        "quick_reply.ai.cta.streaming": "Streaming %@...",
        "quick_reply.ai.cta.stop": "Stop",
        "quick_reply.ai.cta.stop_help": "Stop AI streaming and keep the partial draft",
        "quick_reply.ai.cta.undo_note": "Undo to Note",
        "quick_reply.ai.cta.undo_note_help": "Restore your original note before AI generation",
        "quick_reply.ai.collapsed_badge": "AI · %@",
        "quick_reply.ai.collapsed_badge_help": "Open quick reply with auto-matched language (%@)",

        // Back-translation & factual integrity strip
        "quick_reply.ai.back.title": "Back-Translation · %@ → %@",
        "quick_reply.ai.back.demo_badge": "Demo",
        "quick_reply.ai.back.loading": "Back-translating into %@ to verify meaning...",
        "quick_reply.ai.back.facts_ok": "Facts Verified",
        "quick_reply.ai.back.facts_ok_help": "All numbers, dates, amounts, URLs, and emails are preserved",
        "quick_reply.ai.back.facts_warn": "Check %lld",
        "quick_reply.ai.back.facts_warn_detail": "Verify items not matched verbatim: %@",
        "quick_reply.ai.back.retry_tone": "Tone",
        "quick_reply.ai.back.retry_tone_help": "Regenerate reply in a different business tone",
        "quick_reply.ai.back.retry": "Retry",
        "quick_reply.ai.back.expand": "Show",
        "quick_reply.ai.back.collapse": "Hide",
        "quick_reply.ai.back.same_language_hint": "Generated directly in %@ (matches your UI language).",

        // Errors & guards
        "quick_reply.ai.error.empty_translate": "Write a draft first before translating.",
        "quick_reply.ai.error.not_configured": "Enable AI Assistant in Settings → AI Assistant to generate live cross-language replies.",
        "quick_reply.ai.error.local_only": "Cloud AI is blocked by Privacy Settings (Local-Only AI Mode).",
        "quick_reply.ai.error.failed": "AI draft failed: %@",
        "quick_reply.ai.error.back_failed": "Back-translation failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Tones
        "quick_reply.ai.tone.concise": "简洁",
        "quick_reply.ai.tone.concise.sub": "2–4 句直击要点，干练不拖沓",
        "quick_reply.ai.tone.warm": "礼貌友好",
        "quick_reply.ai.tone.warm.sub": "亲和自然，适合日常协作沟通",
        "quick_reply.ai.tone.formal": "正式商务",
        "quick_reply.ai.tone.formal.sub": "得体克制，含规范称呼与落款",
        "quick_reply.ai.tone.executive": "高管直达",
        "quick_reply.ai.tone.executive.sub": "果断明确，突出结论与下一步",

        // Quick AI intent presets
        "quick_reply.ai.intent.confirm_accept": "确认收到并同意",
        "quick_reply.ai.intent.confirm_accept.help": "用目标语种生成确认收到并同意方案的回复",
        "quick_reply.ai.intent.polite_decline": "礼貌婉拒",
        "quick_reply.ai.intent.polite_decline.help": "用目标语种生成委婉得体的拒绝或延后回复",
        "quick_reply.ai.intent.ask_details": "询问更多细节",
        "quick_reply.ai.intent.ask_details.help": "用目标语种生成礼貌追问关键细节的回复",
        "quick_reply.ai.intent.propose_next_step": "推进下一步",
        "quick_reply.ai.intent.propose_next_step.help": "用目标语种生成推进后续行动节点的回复",

        // Assistant bar
        "quick_reply.ai.sender_badge.match": "对方语言：%@ · 匹配回复",
        "quick_reply.ai.sender_badge.override": "对方：%@ → 回复：%@",
        "quick_reply.ai.menu.match_sender": "匹配对方语种（%@）",
        "quick_reply.ai.menu.target_section": "回复目标语言",
        "quick_reply.ai.menu.tone_section": "商务语气",
        "quick_reply.ai.cta.draft": "AI 跨语生成",
        "quick_reply.ai.cta.note_to_target": "母语意图 → %@",
        "quick_reply.ai.cta.draft_help": "根据母语要点或原邮件上下文生成 %@ 回复（⌥⌘G）",
        "quick_reply.ai.cta.translate_only": "直译草稿",
        "quick_reply.ai.cta.translate_only_help": "保留现有草稿结构与原意，直接译为 %@",
        "quick_reply.ai.cta.generating": "正在生成 %@...",
        "quick_reply.ai.cta.streaming": "正在流式生成 %@...",
        "quick_reply.ai.cta.stop": "停止",
        "quick_reply.ai.cta.stop_help": "停止 AI 流式生成并保留已生成内容",
        "quick_reply.ai.cta.undo_note": "恢复母语原稿",
        "quick_reply.ai.cta.undo_note_help": "撤销 AI 生成，恢复触发前的母语草稿",
        "quick_reply.ai.collapsed_badge": "AI · %@",
        "quick_reply.ai.collapsed_badge_help": "展开快速回复（已自动匹配对方语种：%@）",

        // Back-translation & factual integrity strip
        "quick_reply.ai.back.title": "回译核验 · %@ → %@",
        "quick_reply.ai.back.demo_badge": "演示",
        "quick_reply.ai.back.loading": "正在回译为%@以核验语义...",
        "quick_reply.ai.back.facts_ok": "事实一致",
        "quick_reply.ai.back.facts_ok_help": "阿拉伯数字、日期、金额、邮箱与网址均已完整保留",
        "quick_reply.ai.back.facts_warn": "待核对 %lld 项",
        "quick_reply.ai.back.facts_warn_detail": "未逐字匹配的事实项：%@",
        "quick_reply.ai.back.retry_tone": "换语气",
        "quick_reply.ai.back.retry_tone_help": "切换商务语气并重新生成回复",
        "quick_reply.ai.back.retry": "重试",
        "quick_reply.ai.back.expand": "展开",
        "quick_reply.ai.back.collapse": "隐藏",
        "quick_reply.ai.back.same_language_hint": "已直接生成%@回复（与当前界面语言一致）。",

        // Errors & guards
        "quick_reply.ai.error.empty_translate": "请先输入草稿内容再执行直译。",
        "quick_reply.ai.error.not_configured": "请前往「设置 → AI 助手」启用并配置模型端点后使用实时跨语生成。",
        "quick_reply.ai.error.local_only": "当前已开启「仅本地 AI」隐私限制，已拦截云端请求。",
        "quick_reply.ai.error.failed": "AI 生成失败：%@",
        "quick_reply.ai.error.back_failed": "回译核验失败：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
