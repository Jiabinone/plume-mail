import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Ask My Inbox multi-turn conversational RAG, bilingual citation cards, and draft handoff.
public enum AskInboxConversationL10n: Sendable {
    public static let enTable: [String: String] = [
        "ask_chat.placeholder.follow_up": "Ask a follow-up (e.g., total amounts, translate clauses, draft reply)…",
        "ask_chat.action.new_chat": "New Chat",
        "ask_chat.action.new_chat_help": "Clear this conversation thread and start a fresh inquiry",
        "ask_chat.action.copy_summary": "Copy Summary",
        "ask_chat.action.copied": "Copied",
        "ask_chat.action.to_draft": "Turn into Draft",
        "ask_chat.action.to_draft_help": "Open a prefilled compose window from this answer",
        "ask_chat.action.retry": "Retry",
        "ask_chat.turn.badge": "Turn %d",
        "ask_chat.turn.thinking": "Searching local mailbox & synthesizing follow-up…",
        "ask_chat.turn.citations_toggle": "Cited Emails (%d)",
        "ask_chat.turn.citations_expand": "Show citations",
        "ask_chat.turn.citations_collapse": "Hide citations",
        "ask_chat.follow_ups.title": "Suggested Follow-Ups",
        "ask_chat.citation.translate": "Translate",
        "ask_chat.citation.translating": "Translating…",
        "ask_chat.citation.show_original": "Original",
        "ask_chat.citation.show_translation": "Bilingual",
        "ask_chat.citation.bilingual_label": "Translation",
        "ask_chat.citation.demo_badge": "Demo",
        "ask_chat.citation.retry_translate": "Retry",
        "ask_chat.citation.translate_help": "Toggle inline bilingual translation for this cited email",
        "ask_chat.citation.lang.zh": "ZH",
        "ask_chat.citation.lang.en": "EN",
        "ask_chat.citation.lang.ja": "JA",
        "ask_chat.citation.lang.ko": "KO",
        "ask_chat.citation.lang.fr": "FR",
        "ask_chat.citation.lang.de": "DE",
        "ask_chat.citation.lang.es": "ES",
        "ask_chat.markdown.question": "Question",
        "ask_chat.markdown.scope": "Scope",
        "ask_chat.markdown.answer": "Answer",
        "ask_chat.markdown.citations": "Cited Emails",
        "ask_chat.draft.subject_prefix": "Follow-up: %@",
        "ask_chat.draft.default_subject": "Follow-up on recent emails",
        "ask_chat.draft.greeting_named": "Hi %@,",
        "ask_chat.draft.greeting_generic": "Hello,",
        "ask_chat.draft.intro": "Following up regarding our recent correspondence. Here are the key points I noted:",
        "ask_chat.draft.references_heading": "Referenced emails:",
        "ask_chat.draft.closing": "Please let me know if anything needs clarification or adjustment.\n\nBest regards,",
    ]

    public static let zhHansTable: [String: String] = [
        "ask_chat.placeholder.follow_up": "继续追问（如：汇总费用、翻译关键条款、起草跟进邮件）…",
        "ask_chat.action.new_chat": "新对话",
        "ask_chat.action.new_chat_help": "清空当前多轮对话并开始新的邮箱提问",
        "ask_chat.action.copy_summary": "复制摘要",
        "ask_chat.action.copied": "已复制",
        "ask_chat.action.to_draft": "转为跟进草稿",
        "ask_chat.action.to_draft_help": "基于本轮回答预填主题与要点，打开撰写窗口",
        "ask_chat.action.retry": "重试",
        "ask_chat.turn.badge": "第 %d 轮",
        "ask_chat.turn.thinking": "正在检索本地邮箱并结合上下文分析…",
        "ask_chat.turn.citations_toggle": "引用邮件（%d）",
        "ask_chat.turn.citations_expand": "展开引用",
        "ask_chat.turn.citations_collapse": "收起引用",
        "ask_chat.follow_ups.title": "推荐追问",
        "ask_chat.citation.translate": "译文",
        "ask_chat.citation.translating": "翻译中…",
        "ask_chat.citation.show_original": "原文",
        "ask_chat.citation.show_translation": "双语对照",
        "ask_chat.citation.bilingual_label": "双语译文",
        "ask_chat.citation.demo_badge": "演示",
        "ask_chat.citation.retry_translate": "重试译文",
        "ask_chat.citation.translate_help": "在卡片内一键切换该引用邮件的双语译文",
        "ask_chat.citation.lang.zh": "中文",
        "ask_chat.citation.lang.en": "EN",
        "ask_chat.citation.lang.ja": "日文",
        "ask_chat.citation.lang.ko": "韩文",
        "ask_chat.citation.lang.fr": "FR",
        "ask_chat.citation.lang.de": "DE",
        "ask_chat.citation.lang.es": "ES",
        "ask_chat.markdown.question": "提问",
        "ask_chat.markdown.scope": "检索范围",
        "ask_chat.markdown.answer": "AI 回答",
        "ask_chat.markdown.citations": "引用邮件",
        "ask_chat.draft.subject_prefix": "跟进：%@",
        "ask_chat.draft.default_subject": "关于近期邮件事项的跟进",
        "ask_chat.draft.greeting_named": "%@ 你好，",
        "ask_chat.draft.greeting_generic": "你好，",
        "ask_chat.draft.intro": "就近期往来邮件中的关键事项与你进一步跟进，整理要点如下：",
        "ask_chat.draft.references_heading": "关联邮件参考：",
        "ask_chat.draft.closing": "如以上信息有需要补充或调整之处，欢迎随时回复。\n\n祝好，",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
