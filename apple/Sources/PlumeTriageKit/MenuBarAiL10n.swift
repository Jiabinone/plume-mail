import Foundation

/// Symmetric English and Simplified Chinese localization dictionary for Menu Bar AI
/// bilingual inline translation, micro-digest strip, and quick cross-language reply studio.
public enum MenuBarAiL10n: Sendable {
    public static let en: [String: String] = [
        // Header Triggers & Feedback
        "menubar.ai.translate.toggle": "Bilingual",
        "menubar.ai.translate.help": "Translate foreign-language subjects inline in the Menu Bar",
        "menubar.ai.translate.active_help": "Hide inline subject translations",
        "menubar.ai.translate.feedback_ready": "Translated %lld subjects",
        "menubar.ai.translate.feedback_none": "No foreign subjects to translate",
        "menubar.ai.translate.feedback_off": "Inline translation hidden",
        "menubar.ai.translate.feedback_ai_needed": "Enable AI in Settings to translate live mail",

        "menubar.ai.digest.trigger": "AI Digest",
        "menubar.ai.digest.help": "Generate an AI unread priority digest",
        "menubar.ai.digest.active_help": "Hide AI Digest",

        // Target Language Labels
        "menubar.ai.lang.auto": "Auto",
        "menubar.ai.lang.ZH": "Chinese (ZH)",
        "menubar.ai.lang.EN": "English (EN)",
        "menubar.ai.lang.JA": "Japanese (JA)",
        "menubar.ai.lang.KO": "Korean (KO)",
        "menubar.ai.lang.DE": "German (DE)",
        "menubar.ai.lang.FR": "French (FR)",
        "menubar.ai.lang.ES": "Spanish (ES)",

        // Digest Strip
        "menubar.ai.digest.title": "AI Micro-Digest",
        "menubar.ai.digest.demo_badge": "Demo",
        "menubar.ai.digest.offline_badge": "Local",
        "menubar.ai.digest.urgent_count": "%lld urgent",
        "menubar.ai.digest.loading": "Summarizing unread messages...",
        "menubar.ai.digest.refresh_help": "Refresh AI Digest",
        "menubar.ai.digest.dismiss_help": "Dismiss AI Digest",
        "menubar.ai.digest.retry": "Retry",
        "menubar.ai.digest.top_pick": "Top Priority Pick",
        "menubar.ai.digest.open_pick": "Open",
        "menubar.ai.digest.quick_reply_pick": "Quick Reply",
        "menubar.ai.digest.empty_headline": "Inbox looks quiet",
        "menubar.ai.digest.empty_summary": "No unread messages currently need your attention.",
        "menubar.ai.digest.ai_disabled_hint": "Showing local summary · Enable AI in Settings for live triage",
        "menubar.ai.digest.open_settings": "AI Settings",

        // Urgency Badges
        "menubar.ai.urgency.high": "High Urgency",
        "menubar.ai.urgency.medium": "Medium",
        "menubar.ai.urgency.low": "Calm",

        // Fallback Digest Copy
        "menubar.ai.digest.fallback.headline_many": "%lld unread · %lld need fast attention",
        "menubar.ai.digest.fallback.headline_calm": "%lld messages reviewed · no blockers",
        "menubar.ai.digest.fallback.summary_vip": "Prioritize VIP and reply-needed threads first; routine updates can wait.",
        "menubar.ai.digest.fallback.summary_normal": "Start with the top pick below, then batch-clear remaining notifications.",
        "menubar.ai.digest.fallback.reason_vip": "VIP sender awaiting response",
        "menubar.ai.digest.fallback.reason_reply": "Explicitly flagged Needs Reply",
        "menubar.ai.digest.fallback.reason_security": "Time-sensitive security or workflow alert",
        "menubar.ai.digest.fallback.reason_latest": "Most recent unread message in queue",

        // Row Hover Trigger
        "menubar.ai.row.quick_reply_help": "AI Quick Cross-Language Reply",

        // Quick Reply Studio
        "menubar.ai.reply.title": "Quick Cross-Language Reply",
        "menubar.ai.reply.close_help": "Close Quick Reply",
        "menubar.ai.reply.matched_lang": "Auto-matched: %@",
        "menubar.ai.reply.tone.concise": "Concise",
        "menubar.ai.reply.tone.warm": "Warm",
        "menubar.ai.reply.tone.formal": "Formal",
        "menubar.ai.reply.intent_label": "Your intent (any language)",
        "menubar.ai.reply.intent_placeholder": "e.g. Confirm Thu 2pm works, ask for deck",
        "menubar.ai.reply.generate": "Generate",
        "menubar.ai.reply.regenerate": "Regenerate",
        "menubar.ai.reply.generating": "Drafting in %@...",
        "menubar.ai.reply.draft_label": "Draft in %@",
        "menubar.ai.reply.subject_prefix": "Subject:",
        "menubar.ai.reply.back_translation": "Back-Translation Check",
        "menubar.ai.reply.copy": "Copy",
        "menubar.ai.reply.copied": "Copied",
        "menubar.ai.reply.open_compose": "Open in Compose",
        "menubar.ai.reply.offline_badge": "Template · Enable AI for custom intent",
        "menubar.ai.reply.error_prefix": "Could not reach AI: %@",
    ]

    public static let zhHans: [String: String] = [
        // Header Triggers & Feedback
        "menubar.ai.translate.toggle": "双语译文",
        "menubar.ai.translate.help": "在菜单栏行内翻译外文邮件主题",
        "menubar.ai.translate.active_help": "隐藏行内主题译文",
        "menubar.ai.translate.feedback_ready": "已翻译 %lld 条主题",
        "menubar.ai.translate.feedback_none": "当前无需翻译外文主题",
        "menubar.ai.translate.feedback_off": "已隐藏行内主题译文",
        "menubar.ai.translate.feedback_ai_needed": "请在设置中启用 AI 以翻译实时邮件",

        "menubar.ai.digest.trigger": "AI 简报",
        "menubar.ai.digest.help": "生成未读邮件 AI 优先级微简报",
        "menubar.ai.digest.active_help": "收起 AI 简报",

        // Target Language Labels
        "menubar.ai.lang.auto": "自动",
        "menubar.ai.lang.ZH": "中文 (ZH)",
        "menubar.ai.lang.EN": "英文 (EN)",
        "menubar.ai.lang.JA": "日文 (JA)",
        "menubar.ai.lang.KO": "韩文 (KO)",
        "menubar.ai.lang.DE": "德文 (DE)",
        "menubar.ai.lang.FR": "法文 (FR)",
        "menubar.ai.lang.ES": "西文 (ES)",

        // Digest Strip
        "menubar.ai.digest.title": "AI 微简报",
        "menubar.ai.digest.demo_badge": "演示",
        "menubar.ai.digest.offline_badge": "本地",
        "menubar.ai.digest.urgent_count": "%lld 封加急",
        "menubar.ai.digest.loading": "正在提炼未读邮件重点...",
        "menubar.ai.digest.refresh_help": "刷新 AI 简报",
        "menubar.ai.digest.dismiss_help": "关闭 AI 简报",
        "menubar.ai.digest.retry": "重试",
        "menubar.ai.digest.top_pick": "最优先处理",
        "menubar.ai.digest.open_pick": "打开",
        "menubar.ai.digest.quick_reply_pick": "速回",
        "menubar.ai.digest.empty_headline": "收件箱状态轻松",
        "menubar.ai.digest.empty_summary": "当前没有需要立即处理的未读邮件。",
        "menubar.ai.digest.ai_disabled_hint": "当前为本地摘要 · 前往设置启用 AI 获取实时研判",
        "menubar.ai.digest.open_settings": "AI 设置",

        // Urgency Badges
        "menubar.ai.urgency.high": "高紧急度",
        "menubar.ai.urgency.medium": "中等",
        "menubar.ai.urgency.low": "平稳",

        // Fallback Digest Copy
        "menubar.ai.digest.fallback.headline_many": "%lld 封待看 · %lld 封建议优先处理",
        "menubar.ai.digest.fallback.headline_calm": "已梳理 %lld 封邮件 · 暂无紧急阻塞",
        "menubar.ai.digest.fallback.summary_vip": "建议优先处理 VIP 与待回复邮件，其余常规通知可稍后批量清理。",
        "menubar.ai.digest.fallback.summary_normal": "可先处理下方最优先推荐邮件，再逐一归档或标记已读。",
        "menubar.ai.digest.fallback.reason_vip": "VIP 发件人等待回复",
        "menubar.ai.digest.fallback.reason_reply": "已标记为待回复线程",
        "menubar.ai.digest.fallback.reason_security": "含时效性安全提醒或关键流程告警",
        "menubar.ai.digest.fallback.reason_latest": "当前队列中最新未读邮件",

        // Row Hover Trigger
        "menubar.ai.row.quick_reply_help": "AI 跨语种速回",

        // Quick Reply Studio
        "menubar.ai.reply.title": "跨语种速回工作室",
        "menubar.ai.reply.close_help": "关闭速回面板",
        "menubar.ai.reply.matched_lang": "自动匹配：%@",
        "menubar.ai.reply.tone.concise": "简洁",
        "menubar.ai.reply.tone.warm": "温和",
        "menubar.ai.reply.tone.formal": "正式",
        "menubar.ai.reply.intent_label": "回复意图（可用母语输入）",
        "menubar.ai.reply.intent_placeholder": "例如：确认周四下午两点参会，并请发一下演示文稿",
        "menubar.ai.reply.generate": "生成草稿",
        "menubar.ai.reply.regenerate": "重新生成",
        "menubar.ai.reply.generating": "正在以%@撰写...",
        "menubar.ai.reply.draft_label": "%@正文草稿",
        "menubar.ai.reply.subject_prefix": "主题：",
        "menubar.ai.reply.back_translation": "回译核对",
        "menubar.ai.reply.copy": "复制",
        "menubar.ai.reply.copied": "已复制",
        "menubar.ai.reply.open_compose": "在写信窗口打开",
        "menubar.ai.reply.offline_badge": "本地模板 · 启用 AI 可按意图定制",
        "menubar.ai.reply.error_prefix": "AI 请求失败：%@",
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
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
