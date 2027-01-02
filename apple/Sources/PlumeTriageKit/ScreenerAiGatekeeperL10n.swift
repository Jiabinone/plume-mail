import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// the AI Screener First-Contact Decoder & Bilingual Gatekeeper Studio.
/// 100% key parity enforced between `enTable` and `zhHansTable`.
public enum ScreenerAiGatekeeperL10n: Sendable {
    public static let enTable: [String: String] = [
        // Strip Header & Actions
        "screener_ai.strip.title": "AI First-Contact Gatekeeper",
        "screener_ai.strip.decode": "AI Decode Pending",
        "screener_ai.strip.refresh": "Refresh",
        "screener_ai.strip.decoding": "Decoding…",
        "screener_ai.strip.apply_batch": "Apply AI Feed/Block (%lld)",
        "screener_ai.strip.open_settings": "AI Settings",
        "screener_ai.strip.ai_disabled_hint": "Enable AI in Settings → AI Assistant for live decoding, or preview local heuristics.",
        "screener_ai.strip.summary": "%lld Inbox · %lld Feed · %lld Block",
        "screener_ai.strip.badge.demo": "Demo",
        "screener_ai.strip.badge.cached": "Cached",
        "screener_ai.strip.badge.live": "Live AI",
        "screener_ai.strip.badge.heuristic": "Heuristic",
        "screener_ai.strip.retry": "Retry",

        // Batch Confirmation Popover
        "screener_ai.batch_confirm.title": "Confirm AI Routing",
        "screener_ai.batch_confirm.subtitle": "Only senders recommended for Feed or Block are included. Inbox recommendations stay for manual review.",
        "screener_ai.batch_confirm.feed_section": "Route to Feed (%lld)",
        "screener_ai.batch_confirm.block_section": "Block & Archive (%lld)",
        "screener_ai.batch_confirm.cancel": "Cancel",
        "screener_ai.batch_confirm.confirm": "Apply to %lld Sender(s)",
        "screener_ai.batch.scope.feed": "AI Feed",
        "screener_ai.batch.scope.block": "AI Block",

        // Filter Chips
        "screener_ai.filter.all": "All",
        "screener_ai.filter.recommended_inbox": "AI: Allow Inbox",
        "screener_ai.filter.recommended_feed": "AI: Route Feed",
        "screener_ai.filter.recommended_block": "AI: Block",

        // Semantic Intents
        "screener_ai.intent.high_value_intro": "High-Value Intro",
        "screener_ai.intent.warm_business": "Business Inquiry",
        "screener_ai.intent.cold_sales_pitch": "Cold Sales Pitch",
        "screener_ai.intent.newsletter_promo": "Newsletter & Promo",
        "screener_ai.intent.billing_ops": "Billing & Ops",
        "screener_ai.intent.suspicious_spoof": "Suspicious",

        // Inline Verdict Badge
        "screener_ai.verdict.inbox": "AI: Inbox · %lld%%",
        "screener_ai.verdict.feed": "AI: Feed · %lld%%",
        "screener_ai.verdict.block": "AI: Block · %lld%%",
        "screener_ai.verdict.accept": "Accept AI",
        "screener_ai.verdict.tl_prefix": "TL",
        "screener_ai.verdict.core_ask_label": "Core Ask:",
        "screener_ai.verdict.polite_decline": "Polite Decline",

        // Polite Decline Sheet
        "screener_ai.decline.title": "AI Polite Decline",
        "screener_ai.decline.subtitle": "Reply respectfully in %@ with mother-tongue verification",
        "screener_ai.decline.close": "Close",
        "screener_ai.decline.preset_label": "Decline Reason",
        "screener_ai.decline.preset.not_a_fit": "Not a Fit Right Now",
        "screener_ai.decline.preset.no_bandwidth": "No Budget / Bandwidth",
        "screener_ai.decline.preset.existing_vendor": "Already Have a Solution",
        "screener_ai.decline.preset.do_not_contact": "Unsubscribe & Do Not Contact",
        "screener_ai.decline.note_placeholder": "Optional 1-line note (e.g. revisit in Q3)…",
        "screener_ai.decline.language_label": "Reply Language",
        "screener_ai.decline.regenerate": "Regenerate",
        "screener_ai.decline.generating": "Drafting culturally calibrated decline…",
        "screener_ai.decline.subject_label": "Subject",
        "screener_ai.decline.body_label": "Reply in %@",
        "screener_ai.decline.back_translation_title": "Mother-Tongue Back-Translation",
        "screener_ai.decline.tone_label": "Tone Check",
        "screener_ai.decline.also_block": "Also block sender after opening Compose",
        "screener_ai.decline.copy": "Copy Reply",
        "screener_ai.decline.copied": "Copied reply to clipboard",
        "screener_ai.decline.open_compose_block": "Open in Compose & Block",
        "screener_ai.decline.open_compose": "Open in Compose",
        "screener_ai.decline.ai_disabled": "AI Assistant is currently disabled. Enable it in Settings → AI Assistant for custom generation.",

        // Fallbacks & Rationales
        "screener_ai.fallback.ask_empty": "First-contact email awaiting review.",
        "screener_ai.fallback.rationale.personal": "Personal or business outreach; review before allowing to Primary.",
        "screener_ai.fallback.rationale.newsletter": "Bulk newsletter or promotional pattern detected.",
        "screener_ai.fallback.rationale.automated": "Automated system notification or no-reply sender.",
        "screener_ai.fallback.rationale.billing": "Order, receipt, or billing operational notice.",
        "screener_ai.fallback.rationale.suspicious": "Contains urgent verification or suspicious lure signals.",
    ]

    public static let zhHansTable: [String: String] = [
        // Strip Header & Actions
        "screener_ai.strip.title": "AI 初次来信守门员",
        "screener_ai.strip.decode": "AI 解码待筛发件人",
        "screener_ai.strip.refresh": "刷新解码",
        "screener_ai.strip.decoding": "解码中…",
        "screener_ai.strip.apply_batch": "应用 AI 归流/拦截 (%lld)",
        "screener_ai.strip.open_settings": "AI 设置",
        "screener_ai.strip.ai_disabled_hint": "在「设置 → AI 助手」开启后可使用实时解码，当前可先预览本地规则分析。",
        "screener_ai.strip.summary": "%lld 主要 · %lld 订阅 · %lld 拦截",
        "screener_ai.strip.badge.demo": "演示",
        "screener_ai.strip.badge.cached": "已缓存",
        "screener_ai.strip.badge.live": "实时 AI",
        "screener_ai.strip.badge.heuristic": "本地规则",
        "screener_ai.strip.retry": "重试",

        // Batch Confirmation Popover
        "screener_ai.batch_confirm.title": "确认 AI 批量分流",
        "screener_ai.batch_confirm.subtitle": "仅批量处理建议「订阅」或「拦截」的发件人；建议「主要收件箱」的联系人保留给你手动放行。",
        "screener_ai.batch_confirm.feed_section": "归入订阅动态 (%lld)",
        "screener_ai.batch_confirm.block_section": "拦截并归档 (%lld)",
        "screener_ai.batch_confirm.cancel": "取消",
        "screener_ai.batch_confirm.confirm": "确认应用 (%lld 位)",
        "screener_ai.batch.scope.feed": "AI 订阅归流",
        "screener_ai.batch.scope.block": "AI 建议拦截",

        // Filter Chips
        "screener_ai.filter.all": "全部",
        "screener_ai.filter.recommended_inbox": "AI：放行主要",
        "screener_ai.filter.recommended_feed": "AI：归入订阅",
        "screener_ai.filter.recommended_block": "AI：建议拦截",

        // Semantic Intents
        "screener_ai.intent.high_value_intro": "高价值引荐",
        "screener_ai.intent.warm_business": "商务沟通",
        "screener_ai.intent.cold_sales_pitch": "冷推销",
        "screener_ai.intent.newsletter_promo": "订阅促销",
        "screener_ai.intent.billing_ops": "账单通知",
        "screener_ai.intent.suspicious_spoof": "可疑伪造",

        // Inline Verdict Badge
        "screener_ai.verdict.inbox": "AI：主要 · %lld%%",
        "screener_ai.verdict.feed": "AI：订阅 · %lld%%",
        "screener_ai.verdict.block": "AI：拦截 · %lld%%",
        "screener_ai.verdict.accept": "采纳 AI",
        "screener_ai.verdict.tl_prefix": "译",
        "screener_ai.verdict.core_ask_label": "核心诉求：",
        "screener_ai.verdict.polite_decline": "礼貌回绝",

        // Polite Decline Sheet
        "screener_ai.decline.title": "AI 跨语言礼貌回绝台",
        "screener_ai.decline.subtitle": "使用对方的%@得体婉拒，并附母语回译核对",
        "screener_ai.decline.close": "关闭",
        "screener_ai.decline.preset_label": "回绝理由",
        "screener_ai.decline.preset.not_a_fit": "暂不匹配",
        "screener_ai.decline.preset.no_bandwidth": "暂无预算 / 精力",
        "screener_ai.decline.preset.existing_vendor": "已有合作方案",
        "screener_ai.decline.preset.do_not_contact": "退订且勿再联系",
        "screener_ai.decline.note_placeholder": "可选补充 1 句说明（如：Q3 后再评估）…",
        "screener_ai.decline.language_label": "回信语言",
        "screener_ai.decline.regenerate": "重新生成",
        "screener_ai.decline.generating": "正在生成符合当地商务礼仪的婉拒草稿…",
        "screener_ai.decline.subject_label": "邮件主题",
        "screener_ai.decline.body_label": "%@正文",
        "screener_ai.decline.back_translation_title": "母语回译核对",
        "screener_ai.decline.tone_label": "语气评估",
        "screener_ai.decline.also_block": "打开写信窗口后同时拦截该发件人",
        "screener_ai.decline.copy": "复制回信",
        "screener_ai.decline.copied": "已复制回信内容到剪贴板",
        "screener_ai.decline.open_compose_block": "在写信中打开并拦截",
        "screener_ai.decline.open_compose": "在写信窗口打开",
        "screener_ai.decline.ai_disabled": "AI 助手尚未开启，请在「设置 → AI 助手」中启用以生成实时草稿。",

        // Fallbacks & Rationales
        "screener_ai.fallback.ask_empty": "初次来信等待筛选确认。",
        "screener_ai.fallback.rationale.personal": "个人或商务初次联络，建议人工确认是否放行至主要收件箱。",
        "screener_ai.fallback.rationale.newsletter": "检测到批量订阅或营销推广特征。",
        "screener_ai.fallback.rationale.automated": "检测到系统自动通知或 noreply 发件特征。",
        "screener_ai.fallback.rationale.billing": "检测到订单、账单或物流回执特征。",
        "screener_ai.fallback.rationale.suspicious": "包含高风险验证或疑似诱导链接信号。",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
