import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Inbox Language Radar, AI Cross-Language Pulse & Selective Batch Translation Studio.
public enum InboxLanguageRadarL10n: Sendable {
    public static let enTable: [String: String] = [
        // Languages
        "lang_radar.lang.zh-Hans": "Chinese (Simplified)",
        "lang_radar.lang.en": "English",
        "lang_radar.lang.ja": "Japanese",
        "lang_radar.lang.ko": "Korean",
        "lang_radar.lang.de": "German",
        "lang_radar.lang.fr": "French",
        "lang_radar.lang.es": "Spanish",
        "lang_radar.lang.other": "Other",

        // Urgency
        "lang_radar.urgency.urgent": "Urgent",
        "lang_radar.urgency.action": "Action Needed",
        "lang_radar.urgency.fyi": "FYI",

        // Menu & Strip
        "lang_radar.menu.open": "Language Radar & Batch Studio…",
        "lang_radar.menu.open_count": "Language Radar & Batch Studio (%lld foreign)…",
        "lang_radar.strip.button": "Language Radar",
        "lang_radar.strip.button_short": "Radar",
        "lang_radar.strip.help": "Open Language Radar, AI Pulse & Selective Batch Translation Studio",
        "lang_radar.strip.foreign_summary": "%lld foreign",

        // Sheet Chrome & Tabs
        "lang_radar.sheet.title": "Language Radar & Batch Studio",
        "lang_radar.sheet.subtitle": "Target: %@ · %lld messages scanned · %lld foreign",
        "lang_radar.sheet.close": "Close",
        "lang_radar.tab.mix": "Language Mix & Batch",
        "lang_radar.tab.pulse": "AI Cross-Language Pulse",
        "lang_radar.tab.senders": "Sender Auto-Translate",

        // Tab 1: Mix & Selective Translate
        "lang_radar.mix.overview_title": "Inbox Language Distribution",
        "lang_radar.mix.overview_stats": "%lld total · %lld foreign · %lld cached",
        "lang_radar.mix.select_foreign": "Select All Foreign",
        "lang_radar.mix.clear_selection": "Clear Selection",
        "lang_radar.mix.native_badge": "Target Language",
        "lang_radar.mix.foreign_badge": "Foreign",
        "lang_radar.mix.bucket_count": "%lld msgs (%lld%%)",
        "lang_radar.mix.bucket_unread": "%lld unread",
        "lang_radar.mix.bucket_vip": "%lld VIP",
        "lang_radar.mix.bucket_cached": "%lld/%lld cached",
        "lang_radar.mix.empty": "No messages in the current list.",
        "lang_radar.mix.selected_summary": "Selected %lld languages (%lld messages)",
        "lang_radar.mix.none_selected": "Select one or more languages above to batch-translate selectively",
        "lang_radar.mix.translate_button": "Translate Selected Languages Only",
        "lang_radar.mix.translating_progress": "Translating %lld/%lld…",
        "lang_radar.mix.translate_done": "Translated %lld selected messages",
        "lang_radar.mix.no_pending_in_selection": "All messages in the selected languages are already native or cached.",

        // Tab 2: AI Pulse
        "lang_radar.pulse.generate": "Generate AI Cross-Language Pulse",
        "lang_radar.pulse.regenerate": "Refresh AI Pulse",
        "lang_radar.pulse.generating": "Analyzing foreign emails…",
        "lang_radar.pulse.demo_badge": "Demo Pulse Preview",
        "lang_radar.pulse.live_badge": "AI Pulse",
        "lang_radar.pulse.empty_title": "Cross-Language Executive Pulse",
        "lang_radar.pulse.empty_subtitle": "Synthesize urgent matters and key takeaways across all foreign-language emails in this view.",
        "lang_radar.pulse.no_foreign": "All visible emails match your target language (%@). No foreign-language pulse needed.",
        "lang_radar.pulse.highlights_title": "Key Foreign-Language Highlights",
        "lang_radar.pulse.open_message": "Open Email",
        "lang_radar.pulse.tips_title": "AI Sender Policy Suggestions",
        "lang_radar.pulse.tip_always": "Suggest: Always Bilingual",
        "lang_radar.pulse.tip_never": "Suggest: Never Translate",
        "lang_radar.pulse.ai_disabled_title": "AI Assistant Not Enabled",
        "lang_radar.pulse.ai_disabled_subtitle": "Enable AI in Settings → AI to generate live cross-language pulse briefings.",
        "lang_radar.pulse.open_settings": "Open AI Settings",
        "lang_radar.pulse.parse_error": "Could not parse AI pulse response. Please try refreshing.",

        // Tab 3: Sender Auto-Translate Radar
        "lang_radar.senders.header": "Frequent Foreign-Language Senders",
        "lang_radar.senders.subtitle": "Set persistent per-sender auto-translation rules without opening each email.",
        "lang_radar.senders.empty": "No foreign-language senders detected in the current message list.",
        "lang_radar.senders.stats": "%lld emails · %lld unread",
        "lang_radar.senders.status_always": "Always Bilingual",
        "lang_radar.senders.status_never": "Never Auto-Translate",
        "lang_radar.senders.status_default": "Default",
        "lang_radar.senders.ai_rec_always": "AI Suggests: Always Bilingual",
        "lang_radar.senders.ai_rec_never": "AI Suggests: Never Translate",
        "lang_radar.senders.btn_always": "Always Bilingual",
        "lang_radar.senders.btn_never": "Never",
        "lang_radar.senders.btn_reset": "Reset",

        // Demo & Heuristic Content
        "lang_radar.demo.headline_foreign": "%lld foreign emails across %lld languages (%lld high-priority)",
        "lang_radar.demo.headline_native": "All %lld visible emails are in %@",
        "lang_radar.demo.summary_foreign": "Prioritized unread, VIP, and action-required foreign threads so you can jump straight to key messages or batch-translate selectively.",
        "lang_radar.demo.summary_native": "No cross-language triage required in this view.",
        "lang_radar.demo.action_reply": "Review and respond promptly",
        "lang_radar.demo.action_verify": "Verify security / account details",
        "lang_radar.demo.action_fyi": "Skim or keep in bilingual list",
        "lang_radar.demo.tip_always_reason": "Frequent %@ sender with recurring action/notification emails; enabling Always Bilingual saves manual toggles.",
        "lang_radar.demo.tip_never_reason": "Promotional or automated newsletter traffic; skipping auto-translation saves AI tokens.",
    ]

    public static let zhHansTable: [String: String] = [
        // Languages
        "lang_radar.lang.zh-Hans": "简体中文",
        "lang_radar.lang.en": "English（英文）",
        "lang_radar.lang.ja": "日本語（日文）",
        "lang_radar.lang.ko": "한국어（韩文）",
        "lang_radar.lang.de": "Deutsch（德文）",
        "lang_radar.lang.fr": "Français（法文）",
        "lang_radar.lang.es": "Español（西班牙文）",
        "lang_radar.lang.other": "其他语种",

        // Urgency
        "lang_radar.urgency.urgent": "紧急",
        "lang_radar.urgency.action": "待处理",
        "lang_radar.urgency.fyi": "知悉",

        // Menu & Strip
        "lang_radar.menu.open": "语种雷达与按语种批译工作室…",
        "lang_radar.menu.open_count": "语种雷达与按语种批译工作室（%lld 封外语）…",
        "lang_radar.strip.button": "语种雷达",
        "lang_radar.strip.button_short": "雷达",
        "lang_radar.strip.help": "打开语种雷达、AI 外语脉搏与按语种定向批译工作室",
        "lang_radar.strip.foreign_summary": "%lld 封外语",

        // Sheet Chrome & Tabs
        "lang_radar.sheet.title": "语种雷达与定向批译工作室",
        "lang_radar.sheet.subtitle": "目标语：%@ · 已扫描 %lld 封 · 外语 %lld 封",
        "lang_radar.sheet.close": "关闭",
        "lang_radar.tab.mix": "语种分布与定向批译",
        "lang_radar.tab.pulse": "AI 外语脉搏简报",
        "lang_radar.tab.senders": "发件人翻译策略雷达",

        // Tab 1: Mix & Selective Translate
        "lang_radar.mix.overview_title": "收件箱语种分布",
        "lang_radar.mix.overview_stats": "共 %lld 封 · 外语 %lld 封 · 已缓存 %lld 封",
        "lang_radar.mix.select_foreign": "全选外语",
        "lang_radar.mix.clear_selection": "清空选择",
        "lang_radar.mix.native_badge": "当前母语",
        "lang_radar.mix.foreign_badge": "外语",
        "lang_radar.mix.bucket_count": "%lld 封（%lld%%）",
        "lang_radar.mix.bucket_unread": "%lld 未读",
        "lang_radar.mix.bucket_vip": "%lld VIP",
        "lang_radar.mix.bucket_cached": "已缓存 %lld/%lld",
        "lang_radar.mix.empty": "当前列表暂无邮件。",
        "lang_radar.mix.selected_summary": "已选 %lld 个语种（共 %lld 封邮件）",
        "lang_radar.mix.none_selected": "请在上方勾选 1 个或多个语种以执行定向批译",
        "lang_radar.mix.translate_button": "仅翻译所选语种",
        "lang_radar.mix.translating_progress": "正在批译 %lld/%lld…",
        "lang_radar.mix.translate_done": "已完成 %lld 封所选语种邮件批译",
        "lang_radar.mix.no_pending_in_selection": "所选语种邮件已为母语或已全部缓存译文。",

        // Tab 2: AI Pulse
        "lang_radar.pulse.generate": "生成 AI 跨语种脉搏",
        "lang_radar.pulse.regenerate": "刷新 AI 脉搏",
        "lang_radar.pulse.generating": "正在分析外语邮件脉搏…",
        "lang_radar.pulse.demo_badge": "演示模式双语脉搏",
        "lang_radar.pulse.live_badge": "AI 实时脉搏",
        "lang_radar.pulse.empty_title": "跨语种外语脉搏简报",
        "lang_radar.pulse.empty_subtitle": "跨所有外语邮件快速提炼双语重点摘要、紧急度分级与发件人策略建议。",
        "lang_radar.pulse.no_foreign": "当前列表邮件均与目标母语（%@）一致，无需外语脉搏简报。",
        "lang_radar.pulse.highlights_title": "外语高优事项摘要",
        "lang_radar.pulse.open_message": "打开此邮件",
        "lang_radar.pulse.tips_title": "AI 发件人策略建议",
        "lang_radar.pulse.tip_always": "建议：始终双语译",
        "lang_radar.pulse.tip_never": "建议：永不自动译",
        "lang_radar.pulse.ai_disabled_title": "尚未启用 AI 助手",
        "lang_radar.pulse.ai_disabled_subtitle": "请先在「设置 → AI 助手」启用大模型接口，即可生成实时 AI 跨语种脉搏简报。",
        "lang_radar.pulse.open_settings": "前往 AI 设置",
        "lang_radar.pulse.parse_error": "AI 脉搏返回格式异常，请点击刷新重试。",

        // Tab 3: Sender Auto-Translate Radar
        "lang_radar.senders.header": "高频外语发件人策略雷达",
        "lang_radar.senders.subtitle": "无需逐封打开邮件，在列表层集中配置「始终双语自动翻译」或「永不自动翻译」。",
        "lang_radar.senders.empty": "当前列表中未检测到外语发件人。",
        "lang_radar.senders.stats": "%lld 封往来 · %lld 未读",
        "lang_radar.senders.status_always": "始终双语译",
        "lang_radar.senders.status_never": "永不自动译",
        "lang_radar.senders.status_default": "默认策略",
        "lang_radar.senders.ai_rec_always": "AI 推荐：始终双语译",
        "lang_radar.senders.ai_rec_never": "AI 推荐：永不译",
        "lang_radar.senders.btn_always": "始终双语译",
        "lang_radar.senders.btn_never": "永不译",
        "lang_radar.senders.btn_reset": "重置",

        // Demo & Heuristic Content
        "lang_radar.demo.headline_foreign": "检测到 %lld 封外语邮件（覆盖 %lld 种语言，%lld 封高优）",
        "lang_radar.demo.headline_native": "当前 %lld 封邮件均为%@",
        "lang_radar.demo.summary_foreign": "已按未读、VIP 与待回复优先级提炼跨语种重点事项，可一键跳转原文或仅按语种定向批译。",
        "lang_radar.demo.summary_native": "当前视图暂无需跨语种简报。",
        "lang_radar.demo.action_reply": "优先审阅并及时回复",
        "lang_radar.demo.action_verify": "核验安全通知或账户状态",
        "lang_radar.demo.action_fyi": "速览知悉或保持双语对照",
        "lang_radar.demo.tip_always_reason": "高频%@发件人且含实务往来，设为「始终双语译」可免去每次手动切换。",
        "lang_radar.demo.tip_never_reason": "偏推广或周刊类自动投递，设为「永不译」可节省翻译 Token。",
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
