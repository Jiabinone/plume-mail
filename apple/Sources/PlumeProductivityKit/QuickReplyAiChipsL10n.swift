import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// AI Context-Aware Bilingual Smart Reply Chips & Intent Studio (100% EN/ZH-Hans parity).
public enum QuickReplyAiChipsL10n: Sendable {
    public static let enTable: [String: String] = [
        // Stances
        "ai_chips.stance.concise": "Fast & Concise",
        "ai_chips.stance.concise.desc": "Crisp 1–3 sentence answers with immediate outcome first",
        "ai_chips.stance.diplomatic": "Executive Diplomatic",
        "ai_chips.stance.diplomatic.desc": "Polished, respectful framing for clients and leadership",
        "ai_chips.stance.collaborative": "Warm Collaborative",
        "ai_chips.stance.collaborative.desc": "Friendly, proactive tone that builds momentum",
        "ai_chips.stance.firm_boundary": "Firm Boundary",
        "ai_chips.stance.firm_boundary.desc": "Polite yet clear limits on scope, time, or bandwidth",

        // Intents
        "ai_chips.intent.affirm": "Confirm",
        "ai_chips.intent.clarify": "Clarify",
        "ai_chips.intent.negotiate": "Propose",
        "ai_chips.intent.defer": "Defer",

        // Trigger & Strip
        "ai_chips.trigger.label": "AI Chips",
        "ai_chips.trigger.loading": "AI…",
        "ai_chips.trigger.studio_open": "AI Studio",
        "ai_chips.trigger.help": "Open AI Smart Chips & Intent Studio for 4 context-grounded bilingual replies",
        "ai_chips.strip.gloss_prefix": "Meaning:",
        "ai_chips.strip.facts_prefix": "Facts:",
        "ai_chips.strip.accessibility_chip": "%@ reply in %@",

        // Studio Popover
        "ai_chips.studio.title": "AI Smart Reply Studio",
        "ai_chips.studio.subtitle": "4 context-grounded bilingual options anchored to this email",
        "ai_chips.studio.detected_lang": "Sender: %@",
        "ai_chips.studio.target_lang": "Reply in",
        "ai_chips.studio.match_sender": "Match Sender (%@)",
        "ai_chips.studio.stance_label": "Response Stance",
        "ai_chips.studio.loading": "Crafting 4 context-aware replies in %@…",
        "ai_chips.studio.empty.title": "No AI Chips Generated Yet",
        "ai_chips.studio.empty.subtitle": "Generate 4 reply options grounded in the concrete dates, questions, and figures from this email.",
        "ai_chips.studio.empty.cta": "Generate AI Chips",
        "ai_chips.studio.card.gloss_label": "Native gloss",
        "ai_chips.studio.card.insert": "Insert",
        "ai_chips.studio.card.expand": "Open in Compose",
        "ai_chips.studio.regenerate": "Regenerate",
        "ai_chips.studio.close": "Close",
        "ai_chips.studio.badge.demo": "Demo Mode",
        "ai_chips.studio.badge.ai": "Context AI",
        "ai_chips.studio.privacy_note": "Local-Only Privacy Guard is active: cloud AI requests are blocked.",

        // Errors
        "ai_chips.error.local_only": "Blocked by Local-Only Privacy Guard. Switch to a local AI endpoint in Settings or turn off Local-Only mode.",
        "ai_chips.error.not_configured": "AI is not enabled. Configure an AI provider in Settings to generate smart reply chips.",
        "ai_chips.error.failed": "Could not generate AI chips: %@",
        "ai_chips.error.parse_failed": "AI returned an unexpected response format. Try regenerating.",
        "ai_chips.error.suppressed": "Smart reply chips are paused for automated, promotional, or security-flagged messages.",
    ]

    public static let zhHansTable: [String: String] = [
        // Stances
        "ai_chips.stance.concise": "精炼直达",
        "ai_chips.stance.concise.desc": "1–3 句直奔结论，省去客套快速回复",
        "ai_chips.stance.diplomatic": "商务得体",
        "ai_chips.stance.diplomatic.desc": "周全稳重的高管与客户沟通措辞",
        "ai_chips.stance.collaborative": "积极协同",
        "ai_chips.stance.collaborative.desc": "温和友好、主动推进下一步协作",
        "ai_chips.stance.firm_boundary": "明确边界",
        "ai_chips.stance.firm_boundary.desc": "礼貌但清晰地守住排期、范围或资源边界",

        // Intents
        "ai_chips.intent.affirm": "确认推进",
        "ai_chips.intent.clarify": "补充澄清",
        "ai_chips.intent.negotiate": "协商折中",
        "ai_chips.intent.defer": "礼貌延后",

        // Trigger & Strip
        "ai_chips.trigger.label": "AI 芯片",
        "ai_chips.trigger.loading": "生成中…",
        "ai_chips.trigger.studio_open": "AI 工作室",
        "ai_chips.trigger.help": "打开 AI 跨语种智能芯片工作室，生成 4 个锚定邮件事实的回复建议",
        "ai_chips.strip.gloss_prefix": "母语释义：",
        "ai_chips.strip.facts_prefix": "引用事实：",
        "ai_chips.strip.accessibility_chip": "%@（%@ 回复）",

        // Studio Popover
        "ai_chips.studio.title": "AI 跨语种智能芯片工作室",
        "ai_chips.studio.subtitle": "锚定邮件日期、数据与诉求生成 4 个可一键直达的策略回复",
        "ai_chips.studio.detected_lang": "对方语言：%@",
        "ai_chips.studio.target_lang": "回复语种",
        "ai_chips.studio.match_sender": "匹配对方语言（%@）",
        "ai_chips.studio.stance_label": "沟通策略立场",
        "ai_chips.studio.loading": "正在基于邮件事实生成 4 个%@策略芯片…",
        "ai_chips.studio.empty.title": "尚未生成 AI 语境芯片",
        "ai_chips.studio.empty.subtitle": "点击生成，即可结合当前邮件的具体日期、数字与问题生成 4 个跨语种回复选项。",
        "ai_chips.studio.empty.cta": "立即生成 AI 芯片",
        "ai_chips.studio.card.gloss_label": "母语核对",
        "ai_chips.studio.card.insert": "填入快速回复",
        "ai_chips.studio.card.expand": "展开完整撰写",
        "ai_chips.studio.regenerate": "重新生成",
        "ai_chips.studio.close": "关闭",
        "ai_chips.studio.badge.demo": "演示模式",
        "ai_chips.studio.badge.ai": "语境 AI",
        "ai_chips.studio.privacy_note": "已开启「仅本地处理」隐私保护：云端 AI 请求已被拦截。",

        // Errors
        "ai_chips.error.local_only": "受「仅本地处理」隐私保护拦截。请在设置中切换本地 AI 端点，或关闭仅本地模式。",
        "ai_chips.error.not_configured": "尚未启用 AI 服务。请在设置中配置 AI 模型后再生成语境芯片。",
        "ai_chips.error.failed": "AI 芯片生成失败：%@",
        "ai_chips.error.parse_failed": "AI 返回格式异常，请点击重新生成。",
        "ai_chips.error.suppressed": "当前邮件属于自动通知、营销推广或需安全复核邮件，已暂停智能回复建议。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
