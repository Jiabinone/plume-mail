import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// AI SaaS Renewal Spend Coach & Cross-Language Cancellation/Negotiation Studio.
public enum RenewalAiStudioL10n: Sendable {
    public static let enTable: [String: String] = [
        "renewal_ai.trigger.title": "AI Spend Coach",
        "renewal_ai.trigger.help": "Toggle AI Renewal Spend Coach & savings audit drawer",
        "renewal_ai.row.negotiate": "AI Negotiate",
        "renewal_ai.row.negotiate.help": "Open cross-language cancellation & renewal negotiation studio",
        "renewal_ai.row.bilingual_prefix": "AI Translation",

        "renewal_ai.drawer.title": "AI Renewal Spend Coach",
        "renewal_ai.drawer.subtitle": "Prioritize cutoffs, spot duplicates, and unlock annual retention savings.",
        "renewal_ai.drawer.run": "Run AI Audit",
        "renewal_ai.drawer.refresh": "Refresh",
        "renewal_ai.drawer.refresh.help": "Re-run AI renewal spend audit (bypass cache)",
        "renewal_ai.drawer.copy_brief": "Copy Brief",
        "renewal_ai.drawer.copied_brief": "Brief Copied",
        "renewal_ai.drawer.badge_cached": "Cached",
        "renewal_ai.drawer.badge_demo": "Demo",
        "renewal_ai.drawer.lang_label": "Audit output language",
        "renewal_ai.drawer.loading": "Auditing renewal portfolio & trial cutoff risks…",
        "renewal_ai.drawer.error_retry": "Retry Audit",
        "renewal_ai.drawer.empty_title": "Ready to audit your renewal spend",
        "renewal_ai.drawer.empty_subtitle": "Analyze trial cutoffs, annual lock-ins, duplicate seats, and foreign-currency billing notices in one brief.",
        "renewal_ai.drawer.no_items_title": "No active renewals to audit",
        "renewal_ai.drawer.no_items_subtitle": "Active subscriptions and trial alerts will appear here once detected.",
        "renewal_ai.drawer.ai_disabled_title": "AI Spend Coach requires Live AI",
        "renewal_ai.drawer.ai_disabled_subtitle": "Enable AI in Plume Mail Settings to audit renewal exposure, translate foreign billing notices, and draft cross-language negotiation emails.",
        "renewal_ai.drawer.open_ai_settings": "Open AI Settings",
        "renewal_ai.drawer.savings_label": "Est. Annual Savings",
        "renewal_ai.drawer.actions_title": "Top Priority Actions",
        "renewal_ai.drawer.alerts_title": "Auto-Renew & Billing Risk Alerts",
        "renewal_ai.drawer.draft_email": "Draft Email",

        "renewal_ai.urgency.critical": "Critical",
        "renewal_ai.urgency.high": "High",
        "renewal_ai.urgency.normal": "Normal",

        "renewal_ai.kind.cancel_trial": "Cancel Trial",
        "renewal_ai.kind.negotiate_discount": "Negotiate Discount",
        "renewal_ai.kind.downgrade_seats": "Downgrade Seats",
        "renewal_ai.kind.consolidate_duplicate": "Consolidate Duplicate",

        "renewal_ai.intent.cancel_before_renewal": "Cancel Before Renewal",
        "renewal_ai.intent.cancel_before_renewal.desc": "Stop auto-renew & request written confirmation",
        "renewal_ai.intent.request_discount": "Request Retention Discount",
        "renewal_ai.intent.request_discount.desc": "Negotiate 20–30% off or flexible billing",
        "renewal_ai.intent.downgrade_seats": "Downgrade / Trim Seats",
        "renewal_ai.intent.downgrade_seats.desc": "Reduce unused seats or lower plan tier",
        "renewal_ai.intent.dispute_charge": "Dispute Auto-Charge",
        "renewal_ai.intent.dispute_charge.desc": "Contest unexpected renewal & request refund",

        "renewal_ai.tone.firm": "Firm",
        "renewal_ai.tone.diplomatic": "Diplomatic",
        "renewal_ai.tone.concise": "Concise",
        "renewal_ai.tone.formal": "Formal",

        "renewal_ai.studio.title": "Cross-Language Negotiation & Cancellation Studio",
        "renewal_ai.studio.subtitle": "Draft culturally calibrated vendor emails with back-translation and factual verification.",
        "renewal_ai.studio.close": "Close",
        "renewal_ai.studio.playbook_section": "Playbook Intent",
        "renewal_ai.studio.tone_section": "Cultural Tone",
        "renewal_ai.studio.target_lang_section": "Vendor Language",
        "renewal_ai.studio.auto_detected": "Auto: %@",
        "renewal_ai.studio.note_section": "Your Leverage / Context (Native Language)",
        "renewal_ai.studio.note_placeholder": "e.g., Team shrank to 5 seats, budget cap $180/mo, will cancel next week without 25% discount…",
        "renewal_ai.studio.generate": "Generate Draft",
        "renewal_ai.studio.regenerate": "Regenerate",
        "renewal_ai.studio.generating": "Drafting vendor email & verifying back-translation…",
        "renewal_ai.studio.subject_label": "Email Subject",
        "renewal_ai.studio.body_label": "Vendor Draft (%@)",
        "renewal_ai.studio.glossary_pill": "%lld Glossary Terms Applied",
        "renewal_ai.studio.back_title": "Back-Translation Verification (%@)",
        "renewal_ai.studio.back_refresh": "Re-verify",
        "renewal_ai.studio.back_loading": "Translating back for verification…",
        "renewal_ai.studio.back_empty": "Back-translation unavailable — review target draft directly.",
        "renewal_ai.studio.factual_title": "Factual Preservation Check",
        "renewal_ai.studio.factual_ok": "All %lld facts preserved",
        "renewal_ai.studio.factual_missing": "%1$lld of %2$lld facts missing",
        "renewal_ai.studio.fact_vendor": "Vendor",
        "renewal_ai.studio.fact_date": "Renewal Date",
        "renewal_ai.studio.fact_amount": "Amount",
        "renewal_ai.studio.fact_plan": "Plan",
        "renewal_ai.studio.copy": "Copy Subject & Body",
        "renewal_ai.studio.copied": "Copied",
        "renewal_ai.studio.open_compose": "Open in Compose",
        "renewal_ai.studio.ai_disabled_banner": "Enable Live AI in Settings to draft live vendor negotiations.",
        "renewal_ai.studio.empty_hint": "Choose a playbook intent, tone, and optional leverage note, then click Generate Draft.",
        "renewal_ai.studio.retry": "Retry",

        "renewal_ai.md.title": "# AI SaaS Renewal Spend Coach Brief",
        "renewal_ai.md.savings": "Estimated Annual Savings",
        "renewal_ai.md.summary": "Executive Spend Summary",
        "renewal_ai.md.actions": "Priority Actions",
        "renewal_ai.md.alerts": "Auto-Renew & Billing Risk Alerts",
    ]

    public static let zhHansTable: [String: String] = [
        "renewal_ai.trigger.title": "AI 续费审计",
        "renewal_ai.trigger.help": "展开或收起 AI SaaS 续费砍价审计官抽屉",
        "renewal_ai.row.negotiate": "AI 谈判",
        "renewal_ai.row.negotiate.help": "打开跨语言退订与续费砍价谈判工作室",
        "renewal_ai.row.bilingual_prefix": "AI 译文",

        "renewal_ai.drawer.title": "AI 续费砍价审计官",
        "renewal_ai.drawer.subtitle": "梳理试用截止风险、识别重复扣费，并给出年付砍价与降级省钱策略。",
        "renewal_ai.drawer.run": "运行 AI 审计",
        "renewal_ai.drawer.refresh": "重新审计",
        "renewal_ai.drawer.refresh.help": "忽略缓存并重新生成 AI 续费审计报告",
        "renewal_ai.drawer.copy_brief": "复制审计简报",
        "renewal_ai.drawer.copied_brief": "已复制简报",
        "renewal_ai.drawer.badge_cached": "缓存命中",
        "renewal_ai.drawer.badge_demo": "演示模式",
        "renewal_ai.drawer.lang_label": "审计输出语言",
        "renewal_ai.drawer.loading": "正在审计订阅敞口、试用截止与重复扣费风险…",
        "renewal_ai.drawer.error_retry": "重试审计",
        "renewal_ai.drawer.empty_title": "准备开始续费支出审计",
        "renewal_ai.drawer.empty_subtitle": "一键汇总试用到期、年付锁定风险、重复席位及外文账单翻译要点。",
        "renewal_ai.drawer.no_items_title": "暂无可审计的活跃订阅",
        "renewal_ai.drawer.no_items_subtitle": "检测到订阅账单或试用提醒后即可进行 AI 审计。",
        "renewal_ai.drawer.ai_disabled_title": "需启用实时 AI 以使用续费审计官",
        "renewal_ai.drawer.ai_disabled_subtitle": "请在 Plume Mail 设置中开启 AI，即可自动审计续费风险、翻译外文账单并生成跨语言退订/砍价邮件。",
        "renewal_ai.drawer.open_ai_settings": "打开 AI 设置",
        "renewal_ai.drawer.savings_label": "预计年省空间",
        "renewal_ai.drawer.actions_title": "高优先级省钱行动",
        "renewal_ai.drawer.alerts_title": "自动续费与扣费风险提示",
        "renewal_ai.drawer.draft_email": "起草邮件",

        "renewal_ai.urgency.critical": "紧急",
        "renewal_ai.urgency.high": "高优",
        "renewal_ai.urgency.normal": "常规",

        "renewal_ai.kind.cancel_trial": "取消试用",
        "renewal_ai.kind.negotiate_discount": "续费砍价",
        "renewal_ai.kind.downgrade_seats": "缩减席位",
        "renewal_ai.kind.consolidate_duplicate": "合并重复订阅",

        "renewal_ai.intent.cancel_before_renewal": "到期前退订",
        "renewal_ai.intent.cancel_before_renewal.desc": "关闭自动续费并索要书面确认",
        "renewal_ai.intent.request_discount": "续费砍价 / 留存折扣",
        "renewal_ai.intent.request_discount.desc": "申请 20–30% 年付折扣或续约优惠",
        "renewal_ai.intent.downgrade_seats": "缩减席位 / 降级套餐",
        "renewal_ai.intent.downgrade_seats.desc": "核减闲置席位或降档至基础套餐",
        "renewal_ai.intent.dispute_charge": "争议扣费 / 申请退款",
        "renewal_ai.intent.dispute_charge.desc": "针对未充分提醒的自动扣款申请退款",

        "renewal_ai.tone.firm": "坚定果断",
        "renewal_ai.tone.diplomatic": "委婉友好",
        "renewal_ai.tone.concise": "简明直给",
        "renewal_ai.tone.formal": "正式商务",

        "renewal_ai.studio.title": "跨语言退订与续费谈判工作室",
        "renewal_ai.studio.subtitle": "按对方语言生成地道商务信函，并附母语回译核验与关键事实校验。",
        "renewal_ai.studio.close": "关闭",
        "renewal_ai.studio.playbook_section": "谈判剧本意图",
        "renewal_ai.studio.tone_section": "沟通语气",
        "renewal_ai.studio.target_lang_section": "对方沟通语言",
        "renewal_ai.studio.auto_detected": "自动识别：%@",
        "renewal_ai.studio.note_section": "您的砍价筹码 / 补充背景（支持中文输入）",
        "renewal_ai.studio.note_placeholder": "例如：团队缩减为 5 人，预算上限 $180/月，若不给 25% 折扣则下周取消…",
        "renewal_ai.studio.generate": "生成谈判邮件",
        "renewal_ai.studio.regenerate": "重新生成",
        "renewal_ai.studio.generating": "正在生成外语谈判邮件并执行母语回译核验…",
        "renewal_ai.studio.subject_label": "邮件主题",
        "renewal_ai.studio.body_label": "发给服务商的正文（%@）",
        "renewal_ai.studio.glossary_pill": "已应用 %lld 条术语表",
        "renewal_ai.studio.back_title": "母语回译核验（%@）",
        "renewal_ai.studio.back_refresh": "刷新回译",
        "renewal_ai.studio.back_loading": "正在生成母语回译核验…",
        "renewal_ai.studio.back_empty": "暂无回译内容，请直接核对右侧目标语言正文。",
        "renewal_ai.studio.factual_title": "关键事实保真核验",
        "renewal_ai.studio.factual_ok": "全部 %lld 项事实已完整保留",
        "renewal_ai.studio.factual_missing": "%1$lld / %2$lld 项关键事实待核对",
        "renewal_ai.studio.fact_vendor": "服务商",
        "renewal_ai.studio.fact_date": "续费日期",
        "renewal_ai.studio.fact_amount": "扣费金额",
        "renewal_ai.studio.fact_plan": "套餐方案",
        "renewal_ai.studio.copy": "复制主题与正文",
        "renewal_ai.studio.copied": "已复制",
        "renewal_ai.studio.open_compose": "转入撰写窗口",
        "renewal_ai.studio.ai_disabled_banner": "请在设置中启用实时 AI，以生成自定义跨语言退订/谈判邮件。",
        "renewal_ai.studio.empty_hint": "选择谈判剧本、沟通语气并输入筹码说明后，点击「生成谈判邮件」。",
        "renewal_ai.studio.retry": "重试",

        "renewal_ai.md.title": "# AI SaaS 续费砍价审计简报",
        "renewal_ai.md.savings": "预计年化省钱空间",
        "renewal_ai.md.summary": "支出与风险总览",
        "renewal_ai.md.actions": "高优先级行动清单",
        "renewal_ai.md.alerts": "自动续费与扣费风险提醒",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        RenewalRadarL10n.resolvedLocaleCode(from: localeCode)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
