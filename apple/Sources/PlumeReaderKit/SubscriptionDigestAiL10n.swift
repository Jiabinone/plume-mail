import Foundation

/// Symmetric EN + ZH-Hans localization table (`subs_ai.*`) for Subscription Portfolio Auditor
/// and Bilingual Magazine Digest Studio.
public enum SubscriptionDigestAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(format: string(key, localeCode: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        // Edition modes & tones
        "subs_ai.mode.bilingual_parallel": "Bilingual Parallel",
        "subs_ai.mode.target_executive_only": "Target Executive",
        "subs_ai.mode.trend_synthesis": "Trend Radar",
        "subs_ai.tone.editorial_brief": "Editorial",
        "subs_ai.tone.executive_memo": "Executive",
        "subs_ai.tone.casual_curated": "Curated",

        // Trend signal kinds
        "subs_ai.signal.consensus": "Consensus",
        "subs_ai.signal.divergence": "Divergence",
        "subs_ai.signal.emerging": "Emerging",

        // Portfolio verdicts
        "subs_ai.verdict.keep_active": "Keep Active",
        "subs_ai.verdict.move_to_digest": "Move to Digest",
        "subs_ai.verdict.unsubscribe_candidate": "Unsubscribe Candidate",

        // Opt-out goals
        "subs_ai.optout_goal.unsubscribe_polite": "Polite Unsubscribe",
        "subs_ai.optout_goal.switch_to_weekly_digest": "Weekly Digest Only",
        "subs_ai.optout_goal.update_topic_prefs": "Topic Preferences",

        // Common status badges
        "subs_ai.badge.demo": "Demo",
        "subs_ai.badge.live": "Live AI",
        "subs_ai.badge.cached": "Cached",
        "subs_ai.badge.glossary": "Glossary · %d",
        "subs_ai.badge.fact_clean": "Facts Verified · %d/%d",
        "subs_ai.badge.fact_missing": "Fact Alert · %d missing",

        // Digest Editorial Desk trigger & drawer
        "subs_ai.trigger.button": "AI Bilingual Edition",
        "subs_ai.trigger.help": "Compile a bilingual magazine edition with cross-source trend synthesis and Fact Guard",
        "subs_ai.drawer.title": "AI Bilingual Editorial Desk",
        "subs_ai.drawer.subtitle": "Synthesize cross-language newsletters into an executive bilingual edition",
        "subs_ai.drawer.target_lang": "Target",
        "subs_ai.drawer.mode_label": "Edition",
        "subs_ai.drawer.tone_label": "Tone",
        "subs_ai.drawer.generate": "Compile Edition",
        "subs_ai.drawer.refresh": "Recompile",
        "subs_ai.drawer.cancel": "Cancel",
        "subs_ai.drawer.collapse": "Collapse",
        "subs_ai.drawer.expand": "Expand",
        "subs_ai.drawer.loading": "Compiling bilingual magazine edition…",
        "subs_ai.drawer.empty_prompt": "Click Compile Edition to synthesize this issue into a bilingual executive magazine.",
        "subs_ai.drawer.lead_label": "Cover Lead Story",
        "subs_ai.drawer.trends_label": "Cross-Newsletter Trend & Divergence Radar",
        "subs_ai.drawer.takeaways_label": "Per-Dispatch Bilingual Briefs",
        "subs_ai.drawer.signal_score": "Signal %d",
        "subs_ai.drawer.jump_article": "Jump to Article",
        "subs_ai.drawer.copy_bilingual_md": "Copy Bilingual Magazine Markdown",
        "subs_ai.drawer.copied_bilingual_md": "Copied Bilingual Markdown",
        "subs_ai.drawer.share_compose": "Share Brief in Compose",
        "subs_ai.drawer.missing_facts_hint": "Verify in source: %@",

        // AI setup & errors
        "subs_ai.setup.title": "AI Provider Not Enabled",
        "subs_ai.setup.subtitle": "Enable AI in Settings to compile live bilingual editions and audit your subscription portfolio.",
        "subs_ai.setup.open_settings": "Open AI Settings",
        "subs_ai.error.retry": "Retry",
        "subs_ai.error.prefix": "AI request failed: %@",

        // Digest compose & markdown export
        "subs_ai.export.header_edition": "AI Bilingual Magazine Edition",
        "subs_ai.export.header_lead": "Cover Lead",
        "subs_ai.export.header_trends": "Cross-Source Trends",
        "subs_ai.export.header_briefs": "Bilingual Dispatch Briefs",
        "subs_ai.export.compose_subject": "[Bilingual Brief] %@ (%@)",
        "subs_ai.toast.copied_bilingual_md": "Copied bilingual magazine Markdown (%d dispatches)",
        "subs_ai.toast.opened_compose_brief": "Prepared bilingual reading brief in Compose",

        // Hub AI Portfolio Auditor button & sheet
        "subs_ai.hub.audit_button": "AI Audit",
        "subs_ai.hub.audit_help": "Audit subscription signal-to-noise ratio, overlaps, and cross-language opt-out notes",
        "subs_ai.portfolio.title": "AI Subscription Portfolio Auditor",
        "subs_ai.portfolio.subtitle": "Signal-to-noise scoring, topic overlap detection, and polite cross-language opt-out composer",
        "subs_ai.portfolio.close": "Close",
        "subs_ai.portfolio.refresh": "Re-Audit",
        "subs_ai.portfolio.cancel": "Cancel",
        "subs_ai.portfolio.loading": "Auditing subscription signal-to-noise portfolio…",
        "subs_ai.portfolio.kpi.keep": "Keep Active",
        "subs_ai.portfolio.kpi.digest": "Roll to Weekly Digest",
        "subs_ai.portfolio.kpi.unsubscribe": "Unsubscribe Candidates",
        "subs_ai.portfolio.kpi.minutes_saved": "Est. Weekly Saved",
        "subs_ai.portfolio.kpi.minutes_value": "%d min",
        "subs_ai.portfolio.filter.all": "All (%d)",
        "subs_ai.portfolio.filter.keep": "Keep (%d)",
        "subs_ai.portfolio.filter.digest": "Digest (%d)",
        "subs_ai.portfolio.filter.unsubscribe": "Unsubscribe (%d)",
        "subs_ai.portfolio.select_candidates": "Select Unsubscribe Candidates in Hub (%d)",
        "subs_ai.portfolio.no_candidates": "No unsubscribe candidates in this portfolio",
        "subs_ai.portfolio.signal_meter": "Signal %d · Noise %d",
        "subs_ai.portfolio.overlap_badge": "Overlaps with %@",
        "subs_ai.portfolio.empty_senders": "No active subscriptions found to audit.",
        "subs_ai.portfolio.toast_selected": "Selected %d unsubscribe candidate(s) for bulk review in Hub",

        // Cross-language Opt-out & Frequency Composer
        "subs_ai.optout.title": "Cross-Language Opt-Out & Cadence Note",
        "subs_ai.optout.empty_selection": "Select any subscription sender on the left to draft a polite unsubscribe or weekly-digest note.",
        "subs_ai.optout.target_lang": "Send In",
        "subs_ai.optout.goal": "Goal",
        "subs_ai.optout.note_placeholder": "Optional context (e.g. keep product release notes only)…",
        "subs_ai.optout.draft_button": "Draft Polite Note",
        "subs_ai.optout.drafting": "Drafting…",
        "subs_ai.optout.subject_label": "Subject",
        "subs_ai.optout.body_label": "Message in Sender's Language",
        "subs_ai.optout.back_translation_label": "Back-Translation Check",
        "subs_ai.optout.copy": "Copy Draft",
        "subs_ai.optout.copied": "Copied",
        "subs_ai.optout.open_compose": "Open in Compose",
        "subs_ai.optout.toast_copied": "Copied polite opt-out draft to clipboard",
        "subs_ai.optout.toast_compose": "Opened opt-out note in Compose",
    ]

    private static let zhHans: [String: String] = [
        // Edition modes & tones
        "subs_ai.mode.bilingual_parallel": "双语对照版",
        "subs_ai.mode.target_executive_only": "目标语精读",
        "subs_ai.mode.trend_synthesis": "跨源趋势雷达",
        "subs_ai.tone.editorial_brief": "杂志社论",
        "subs_ai.tone.executive_memo": "高管简报",
        "subs_ai.tone.casual_curated": "精选随笔",

        // Trend signal kinds
        "subs_ai.signal.consensus": "行业共识",
        "subs_ai.signal.divergence": "观点分歧",
        "subs_ai.signal.emerging": "新兴苗头",

        // Portfolio verdicts
        "subs_ai.verdict.keep_active": "保留直读",
        "subs_ai.verdict.move_to_digest": "收拢至合刊",
        "subs_ai.verdict.unsubscribe_candidate": "建议退订",

        // Opt-out goals
        "subs_ai.optout_goal.unsubscribe_polite": "礼貌退订",
        "subs_ai.optout_goal.switch_to_weekly_digest": "改收每周合刊",
        "subs_ai.optout_goal.update_topic_prefs": "调整主题偏好",

        // Common status badges
        "subs_ai.badge.demo": "演示模式",
        "subs_ai.badge.live": "实时 AI",
        "subs_ai.badge.cached": "已缓存",
        "subs_ai.badge.glossary": "术语表 · %d",
        "subs_ai.badge.fact_clean": "事实核验通过 · %d/%d",
        "subs_ai.badge.fact_missing": "事实提醒 · 漏 %d 项",

        // Digest Editorial Desk trigger & drawer
        "subs_ai.trigger.button": "AI 双语特刊",
        "subs_ai.trigger.help": "编译跨语种双语杂志特刊，生成跨源趋势雷达并执行数字事实核验",
        "subs_ai.drawer.title": "AI 双语杂志编译台",
        "subs_ai.drawer.subtitle": "将多语种订阅通讯编译为带事实核验与跨源趋势的双语高管特刊",
        "subs_ai.drawer.target_lang": "目标语",
        "subs_ai.drawer.mode_label": "编排",
        "subs_ai.drawer.tone_label": "文风",
        "subs_ai.drawer.generate": "编译特刊",
        "subs_ai.drawer.refresh": "重新编译",
        "subs_ai.drawer.cancel": "取消",
        "subs_ai.drawer.collapse": "收起",
        "subs_ai.drawer.expand": "展开",
        "subs_ai.drawer.loading": "正在编译双语杂志特刊…",
        "subs_ai.drawer.empty_prompt": "点击「编译特刊」，将本期多语种通讯提炼为双语对照杂志与跨源趋势雷达。",
        "subs_ai.drawer.lead_label": "封面导读",
        "subs_ai.drawer.trends_label": "跨通讯趋势与分歧雷达",
        "subs_ai.drawer.takeaways_label": "分篇双语精要",
        "subs_ai.drawer.signal_score": "信噪分 %d",
        "subs_ai.drawer.jump_article": "跳至原文",
        "subs_ai.drawer.copy_bilingual_md": "复制双语杂志 Markdown",
        "subs_ai.drawer.copied_bilingual_md": "已复制双语 Markdown",
        "subs_ai.drawer.share_compose": "转入写信分享简报",
        "subs_ai.drawer.missing_facts_hint": "建议回原文核对：%@",

        // AI setup & errors
        "subs_ai.setup.title": "尚未启用 AI 服务",
        "subs_ai.setup.subtitle": "请在设置中启用 AI 提供方，即可实时编译双语特刊并审计订阅组合信噪比。",
        "subs_ai.setup.open_settings": "打开 AI 设置",
        "subs_ai.error.retry": "重试",
        "subs_ai.error.prefix": "AI 请求失败：%@",

        // Digest compose & markdown export
        "subs_ai.export.header_edition": "AI 双语杂志特刊",
        "subs_ai.export.header_lead": "封面导读",
        "subs_ai.export.header_trends": "跨源趋势雷达",
        "subs_ai.export.header_briefs": "分篇双语精要",
        "subs_ai.export.compose_subject": "[双语精读简报] %@（%@）",
        "subs_ai.toast.copied_bilingual_md": "已复制双语杂志 Markdown（共 %d 篇）",
        "subs_ai.toast.opened_compose_brief": "已将双语精读简报载入写信窗口",

        // Hub AI Portfolio Auditor button & sheet
        "subs_ai.hub.audit_button": "AI 组合审计",
        "subs_ai.hub.audit_help": "评估各订阅源信噪比、识别内容重叠，并起草跨语种礼貌退订/降频沟通函",
        "subs_ai.portfolio.title": "订阅中心 AI 信噪比审计",
        "subs_ai.portfolio.subtitle": "识别低信号噪音源与主题重叠，并提供跨语种礼貌退订/降频起草",
        "subs_ai.portfolio.close": "关闭",
        "subs_ai.portfolio.refresh": "重新审计",
        "subs_ai.portfolio.cancel": "取消",
        "subs_ai.portfolio.loading": "正在审计订阅组合信噪比…",
        "subs_ai.portfolio.kpi.keep": "建议保留",
        "subs_ai.portfolio.kpi.digest": "收拢至周刊",
        "subs_ai.portfolio.kpi.unsubscribe": "建议退订",
        "subs_ai.portfolio.kpi.minutes_saved": "预计每周省时",
        "subs_ai.portfolio.kpi.minutes_value": "%d 分钟",
        "subs_ai.portfolio.filter.all": "全部 (%d)",
        "subs_ai.portfolio.filter.keep": "保留 (%d)",
        "subs_ai.portfolio.filter.digest": "收拢 (%d)",
        "subs_ai.portfolio.filter.unsubscribe": "退订 (%d)",
        "subs_ai.portfolio.select_candidates": "在订阅中心一键勾选退订候选 (%d)",
        "subs_ai.portfolio.no_candidates": "当前组合暂无建议退订的订阅源",
        "subs_ai.portfolio.signal_meter": "信号 %d · 噪音 %d",
        "subs_ai.portfolio.overlap_badge": "与「%@」主题重叠",
        "subs_ai.portfolio.empty_senders": "暂无可审计的订阅发件人。",
        "subs_ai.portfolio.toast_selected": "已在订阅中心勾选 %d 个建议退订发件人，可直接批量处理",

        // Cross-language Opt-out & Frequency Composer
        "subs_ai.optout.title": "跨语种礼貌退订 / 降频沟通",
        "subs_ai.optout.empty_selection": "在左侧选择任意订阅源，即可按对方母语起草礼貌退订或改收周刊的沟通邮件。",
        "subs_ai.optout.target_lang": "对方语言",
        "subs_ai.optout.goal": "沟通目标",
        "subs_ai.optout.note_placeholder": "可选补充说明（如：仅保留重大版本发布通知）…",
        "subs_ai.optout.draft_button": "生成礼貌沟通函",
        "subs_ai.optout.drafting": "起草中…",
        "subs_ai.optout.subject_label": "邮件主题",
        "subs_ai.optout.body_label": "对方语言正文",
        "subs_ai.optout.back_translation_label": "中文/母语回译核对",
        "subs_ai.optout.copy": "复制草稿",
        "subs_ai.optout.copied": "已复制",
        "subs_ai.optout.open_compose": "转入写信",
        "subs_ai.optout.toast_copied": "已复制跨语种沟通草稿",
        "subs_ai.optout.toast_compose": "已将跨语种沟通函载入写信窗口",
    ]
}
