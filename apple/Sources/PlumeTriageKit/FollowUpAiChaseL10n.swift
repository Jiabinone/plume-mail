import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// Follow-Up AI Cross-Language Chase Studio (100% key parity enforced).
public enum FollowUpAiChaseL10n: Sendable {
    public static let enTable: [String: String] = [
        "chase.trigger.label": "AI Chase",
        "chase.trigger.help": "Open AI Cross-Language Chase Studio (blocker diagnosis & bilingual draft)",
        "chase.studio.title": "AI Cross-Language Chase Studio",
        "chase.studio.subtitle": "Diagnose thread blockers and draft culturally-calibrated follow-ups",
        "chase.close": "Close",
        "chase.refresh": "Regenerate",
        "chase.refresh_help": "Bypass cache and regenerate fresh AI diagnosis & draft",
        "chase.language.label": "Reply Language",
        "chase.recipient.label": "Recipient",
        "chase.detected_lang": "Detected: %@",
        "chase.cached_badge": "Cached",
        "chase.demo_badge": "Demo Preview",
        "chase.live_badge": "AI Live · %lldms",
        "chase.sender_hint.badge": "Sender Profile Applied",

        "chase.diagnosis.waiting_on": "Waiting On",
        "chase.diagnosis.likely_blocker": "Likely Blocker",
        "chase.diagnosis.stall_risk": "Stall Risk",
        "chase.diagnosis.recommended": "Recommended: %@",
        "chase.diagnosis.apply_recommended": "Use Recommended",

        "chase.risk.low": "Low Risk",
        "chase.risk.medium": "Medium Risk",
        "chase.risk.high": "High Risk",

        "chase.strategy.gentle_check_in": "Gentle Check-in",
        "chase.strategy.gentle_check_in.desc": "Warm, low-pressure follow-up respecting recipient bandwidth",
        "chase.strategy.value_add_ping": "Value-Add Ping",
        "chase.strategy.value_add_ping.desc": "Offer helpful context or summary to unblock action",
        "chase.strategy.decision_options": "Decision Options",
        "chase.strategy.decision_options.desc": "Provide 2–3 quick options for a one-line reply",
        "chase.strategy.deadline_reminder": "Deadline Reminder",
        "chase.strategy.deadline_reminder.desc": "Polite anchor on timeline, quote, or milestone date",
        "chase.strategy.graceful_close": "Graceful Close",
        "chase.strategy.graceful_close.desc": "Courteous opt-out / loop closure without friction",

        "chase.lang.auto": "Auto (Match Recipient)",

        "chase.pane.target_title": "Target Language Draft",
        "chase.pane.target_editable": "Editable",
        "chase.pane.target_subject": "Subject",
        "chase.pane.target_body": "Body",
        "chase.pane.back_translation_title": "Mother-Tongue Back-Translation",
        "chase.pane.back_subject": "Translated Subject",
        "chase.pane.cultural_notes": "Cultural Etiquette Notes",
        "chase.pane.factual_checks": "Factual Preservation",
        "chase.pane.factual_all_ok": "All %lld preserved",
        "chase.pane.factual_needs_check": "%lld need check",
        "chase.pane.factual_none": "No numeric IDs or amounts detected",

        "chase.factual.kind.amount": "Amount",
        "chase.factual.kind.date": "Date",
        "chase.factual.kind.number": "Number",
        "chase.factual.kind.reference": "Ref ID",
        "chase.factual.preserved": "Preserved in draft",
        "chase.factual.missing": "Not found verbatim in draft — verify before sending",

        "chase.loading.title": "Analyzing thread context & cultural register…",
        "chase.loading.subtitle": "Diagnosing waiting-on blockers, crafting target-language copy, and verifying facts",
        "chase.error.ai_disabled": "AI Assistant is currently disabled",
        "chase.error.ai_disabled_detail": "Enable AI in Settings → AI to diagnose thread blockers and generate cross-language follow-ups, or use the static Nudge template.",
        "chase.error.generic": "Unable to generate AI chase draft: %@",
        "chase.action.retry": "Retry",
        "chase.action.fallback_nudge": "Use Quick Nudge",

        "chase.action.open_compose": "Open in Compose",
        "chase.action.copy": "Copy Draft",
        "chase.toast.copied": "Draft copied",
        "chase.action.extend_2d": "+2d",
        "chase.action.extend_1w": "+1w",
        "chase.action.done": "Mark Resolved",
        "chase.toast.extended": "Follow-up extended +%lldd",
        "chase.toast.resolved": "Marked resolved",
    ]

    public static let zhHansTable: [String: String] = [
        "chase.trigger.label": "AI 追问",
        "chase.trigger.help": "打开 AI 跨语言催办工作室（卡点诊断、文化适配草稿与母语回译核验）",
        "chase.studio.title": "AI 跨语言催办工作室",
        "chase.studio.subtitle": "复盘等待卡点，生成符合对方语言与商务礼仪的跟进草稿",
        "chase.close": "关闭",
        "chase.refresh": "重新生成",
        "chase.refresh_help": "跳过缓存，重新调用 AI 分析卡点并生成草稿",
        "chase.language.label": "回复语言",
        "chase.recipient.label": "收件人",
        "chase.detected_lang": "识别语种：%@",
        "chase.cached_badge": "已缓存",
        "chase.demo_badge": "演示预览",
        "chase.live_badge": "AI 实时 · %lldms",
        "chase.sender_hint.badge": "已应用联系人画像",

        "chase.diagnosis.waiting_on": "当前等待",
        "chase.diagnosis.likely_blocker": "可能卡点",
        "chase.diagnosis.stall_risk": "停滞风险",
        "chase.diagnosis.recommended": "推荐策略：%@",
        "chase.diagnosis.apply_recommended": "采用推荐策略",

        "chase.risk.low": "低风险",
        "chase.risk.medium": "中风险",
        "chase.risk.high": "高风险",

        "chase.strategy.gentle_check_in": "委婉跟进",
        "chase.strategy.gentle_check_in.desc": "体谅对方节奏的低压礼貌问候",
        "chase.strategy.value_add_ping": "补充价值",
        "chase.strategy.value_add_ping.desc": "主动附带摘要或背景信息以推动进展",
        "chase.strategy.decision_options": "二选一/选项",
        "chase.strategy.decision_options.desc": "给出 2–3 个清晰选项，方便对方一句话回复",
        "chase.strategy.deadline_reminder": "节点提醒",
        "chase.strategy.deadline_reminder.desc": "礼貌锚定报价、合同或交付时间节点",
        "chase.strategy.graceful_close": "体面收口",
        "chase.strategy.graceful_close.desc": "给足台阶的温柔收尾，不伤合作关系",

        "chase.lang.auto": "自动（匹配对方语言）",

        "chase.pane.target_title": "目标语言草稿",
        "chase.pane.target_editable": "可编辑",
        "chase.pane.target_subject": "主题",
        "chase.pane.target_body": "正文",
        "chase.pane.back_translation_title": "母语回译与核验",
        "chase.pane.back_subject": "回译主题",
        "chase.pane.cultural_notes": "跨文化礼仪说明",
        "chase.pane.factual_checks": "关键事实一致性核验",
        "chase.pane.factual_all_ok": "全部 %lld 项已保留",
        "chase.pane.factual_needs_check": "%lld 项待确认",
        "chase.pane.factual_none": "原文未检出金额、日期或单号",

        "chase.factual.kind.amount": "金额",
        "chase.factual.kind.date": "日期",
        "chase.factual.kind.number": "数值",
        "chase.factual.kind.reference": "单号",
        "chase.factual.preserved": "草稿中已完整保留",
        "chase.factual.missing": "草稿中未原样出现，发送前请确认",

        "chase.loading.title": "正在复盘邮件语境并生成跨语言草稿…",
        "chase.loading.subtitle": "分析等待卡点、匹配商务礼仪敬语并核验关键数字与单号",
        "chase.error.ai_disabled": "AI 助手尚未启用",
        "chase.error.ai_disabled_detail": "请前往「设置 → AI」启用模型以使用卡点诊断与跨语言催办，或直接使用静态礼貌跟进模板。",
        "chase.error.generic": "生成 AI 追问草稿失败：%@",
        "chase.action.retry": "重试",
        "chase.action.fallback_nudge": "改用快捷跟进",

        "chase.action.open_compose": "填入写信窗口",
        "chase.action.copy": "复制草稿",
        "chase.toast.copied": "已复制草稿",
        "chase.action.extend_2d": "+2天",
        "chase.action.extend_1w": "+1周",
        "chase.action.done": "标记完成",
        "chase.toast.extended": "已延后 %lld 天提醒",
        "chase.toast.resolved": "已标记完成",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        if resolvedLocaleCode(from: localeCode) == "zh-Hans", let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
