import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the AI Triage Sprint Copilot (`TriageSprintAiCopilotStripView` & `TriageSprintSheetView`).
public enum TriageSprintAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header Controls
        "sprint.ai.toggle": "AI Copilot",
        "sprint.ai.toggle_help": "Toggle AI Triage Copilot & Bilingual Digest",
        "sprint.ai.sort.chronological": "Recent",
        "sprint.ai.sort.ai_priority": "AI Priority",
        "sprint.ai.sort_help": "Switch remaining queue order between chronological and AI priority",

        // Urgency Tiers
        "sprint.ai.urgency.critical": "Critical",
        "sprint.ai.urgency.action_today": "Action Today",
        "sprint.ai.urgency.fyi": "FYI",
        "sprint.ai.urgency.low_noise": "Low Noise",

        // Recommended Actions
        "sprint.ai.action.reply": "Reply Now",
        "sprint.ai.action.snooze": "Snooze",
        "sprint.ai.action.snooze_preset": "Snooze · %@",
        "sprint.ai.action.archive": "Archive",
        "sprint.ai.action.star": "Star",
        "sprint.ai.action.mark_needs_reply": "Needs Reply",
        "sprint.ai.action.mark_read": "Mark Read",

        // Strip Chrome & States
        "sprint.ai.copilot_badge": "AI Copilot",
        "sprint.ai.demo_badge": "Demo",
        "sprint.ai.score_label": "Score %lld",
        "sprint.ai.accept_button": "Accept",
        "sprint.ai.refresh": "Refresh AI analysis",
        "sprint.ai.loading": "Scoring priority & preparing bilingual digest...",
        "sprint.ai.failed": "AI Copilot unavailable",
        "sprint.ai.not_configured": "Enable AI in Settings → AI Assistant for live scoring and bilingual digest.",
        "sprint.ai.retry": "Retry",
        "sprint.ai.translated_subject_prefix": "TL",
        "sprint.ai.labels_prefix": "Labels",
        "sprint.ai.applied_label": "Applied",

        // Inline Feedback
        "sprint.ai.feedback.needs_reply_marked": "Flagged as Needs Reply",
        "sprint.ai.feedback.needs_reply_cleared": "Cleared Needs Reply",
        "sprint.ai.feedback.label_applied": "Applied label “%@”",
        "sprint.ai.feedback.label_removed": "Removed label “%@”",
        "sprint.ai.feedback.label_unavailable": "Could not apply label “%@”",
        "sprint.ai.feedback.sorted_ai": "Sorted remaining cards by AI priority",
        "sprint.ai.feedback.sorted_chrono": "Restored chronological order",
        "sprint.ai.reply_intent_starter_prefix": "[Suggested reply intent]",
        "sprint.ai.feedback.reply_intent_seeded": "Opened compose with suggested reply intent (live AI streaming is disabled).",
    ]

    public static let zhHansTable: [String: String] = [
        // Header Controls
        "sprint.ai.toggle": "AI 副驾",
        "sprint.ai.toggle_help": "开启或关闭 AI 分拣副驾与双语速览",
        "sprint.ai.sort.chronological": "按时间",
        "sprint.ai.sort.ai_priority": "AI 优先",
        "sprint.ai.sort_help": "切换剩余卡片排序：按时间顺序或 AI 优先级",

        // Urgency Tiers
        "sprint.ai.urgency.critical": "紧急处理",
        "sprint.ai.urgency.action_today": "今日处理",
        "sprint.ai.urgency.fyi": "知悉即可",
        "sprint.ai.urgency.low_noise": "低噪信息",

        // Recommended Actions
        "sprint.ai.action.reply": "立即回复",
        "sprint.ai.action.snooze": "稍后提醒",
        "sprint.ai.action.snooze_preset": "稍后提醒 · %@",
        "sprint.ai.action.archive": "归档",
        "sprint.ai.action.star": "加星标",
        "sprint.ai.action.mark_needs_reply": "标为待回复",
        "sprint.ai.action.mark_read": "标为已读",

        // Strip Chrome & States
        "sprint.ai.copilot_badge": "AI 副驾",
        "sprint.ai.demo_badge": "演示",
        "sprint.ai.score_label": "优先级 %lld",
        "sprint.ai.accept_button": "采纳执行",
        "sprint.ai.refresh": "重新分析此邮件",
        "sprint.ai.loading": "正在评估优先级并生成双语速览...",
        "sprint.ai.failed": "AI 副驾暂时不可用",
        "sprint.ai.not_configured": "请在「设置 → AI 助手」中启用大模型，以获取实时评分与双语速览。",
        "sprint.ai.retry": "重试",
        "sprint.ai.translated_subject_prefix": "译",
        "sprint.ai.labels_prefix": "建议标签",
        "sprint.ai.applied_label": "已应用",

        // Inline Feedback
        "sprint.ai.feedback.needs_reply_marked": "已标记为待回复",
        "sprint.ai.feedback.needs_reply_cleared": "已取消待回复标记",
        "sprint.ai.feedback.label_applied": "已添加标签“%@”",
        "sprint.ai.feedback.label_removed": "已移除标签“%@”",
        "sprint.ai.feedback.label_unavailable": "无法应用标签“%@”",
        "sprint.ai.feedback.sorted_ai": "已按 AI 优先级重排剩余卡片",
        "sprint.ai.feedback.sorted_chrono": "已恢复按时间顺序排列",
        "sprint.ai.reply_intent_starter_prefix": "【建议回复要点】",
        "sprint.ai.feedback.reply_intent_seeded": "已带入建议回复要点打开撰写窗口（实时 AI 流式起草未开启）。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = TriageSprintL10n.resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = TriageSprintL10n.resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
