import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the AI Storage Space Hogs Bilingual Retention Strategist & Safe-Reclaim Studio (`hog_ai.*`).
public enum StorageSpaceHogsAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry & Summary Strip
        "hog_ai.entry.pill": "AI Strategist",
        "hog_ai.entry.pill_hide": "Hide Strategist",
        "hog_ai.entry.pill_help": "Run AI bilingual retention audit before evicting large local email caches",
        "hog_ai.entry.summary_strip": "%lld AI-safe to evict (%@) · %lld protected offline",

        // Verdicts
        "hog_ai.verdict.safe_to_evict_now": "Safe to Evict Now",
        "hog_ai.verdict.safe_to_evict_now.short": "Safe Evict",
        "hog_ai.verdict.archive_before_evict": "Archive Before Evict",
        "hog_ai.verdict.archive_before_evict.short": "Archive First",
        "hog_ai.verdict.keep_offline_critical": "Keep Offline Critical",
        "hog_ai.verdict.keep_offline_critical.short": "Keep Offline",
        "hog_ai.verdict.review_large_attachments": "Review Large Attachments",
        "hog_ai.verdict.review_large_attachments.short": "Review",

        // Filters & Studio Tabs
        "hog_ai.filter.all": "All",
        "hog_ai.filter.safe_to_evict_now": "Safe to Evict",
        "hog_ai.filter.archive_before_evict": "Archive First",
        "hog_ai.filter.keep_offline_critical": "Keep Offline",
        "hog_ai.filter.review_large_attachments": "Review",
        "hog_ai.studio.tab.email_assessments": "Email Assessments",
        "hog_ai.studio.tab.sender_governance": "Sender Governance",
        "hog_ai.studio.tab.bilingual_brief": "7-Language Brief & Notice",

        // Sender Governance Policies
        "hog_ai.sender_policy.auto_evict_newsletter": "Auto-Evict / Unsubscribe",
        "hog_ai.sender_policy.archive_attachments_first": "Archive Attachments First",
        "hog_ai.sender_policy.keep_vip_offline": "Protect VIP Offline Cache",
        "hog_ai.sender_policy.review_retention_rule": "Review Retention Rule",

        // Drawer
        "hog_ai.drawer.title": "AI Storage Retention Strategist",
        "hog_ai.drawer.badge_cached": "6h Cached",
        "hog_ai.drawer.badge_demo": "Demo Fixture",
        "hog_ai.drawer.badge_live": "Live AI",
        "hog_ai.drawer.badge_local": "Local Pre-Screen",
        "hog_ai.drawer.loading": "Evaluating offline business value, foreign subjects, and attachment footprints…",
        "hog_ai.drawer.empty": "Refresh Space Hogs or click Re-Evaluate to inspect AI retention verdicts.",
        "hog_ai.drawer.ai_off_title": "Running deterministic local retention pre-screen",
        "hog_ai.drawer.ai_off_desc": "Enable AI in Settings for glossary-locked multilingual subject translation and deeper semantic triage.",
        "hog_ai.drawer.open_settings": "AI Settings",
        "hog_ai.drawer.refresh": "Re-Evaluate",
        "hog_ai.drawer.collapse_help": "Collapse AI retention strategist drawer",
        "hog_ai.drawer.pill_safe": "%lld Safe (%@)",
        "hog_ai.drawer.pill_protected": "%lld Protected (%@)",
        "hog_ai.drawer.pill_senders": "%lld Senders",
        "hog_ai.drawer.fact_ok": "Fact Guard: %lld/%lld emails · %@",
        "hog_ai.drawer.fact_warn": "Fact Guard adjusted %lld discrepancy",
        "hog_ai.drawer.highlights_title": "Bilingual Value & Retention Highlights",
        "hog_ai.drawer.translated_prefix": "Translated:",
        "hog_ai.drawer.cta_evict_safe": "Evict AI-Safe Only (%lld · %@)",
        "hog_ai.drawer.cta_no_safe": "No AI-Safe Items",
        "hog_ai.drawer.cta_open_studio": "Open Strategy Studio",

        // Confirmations
        "hog_ai.confirm.safe_title": "Evict Only AI-Certified Safe Email Caches?",
        "hog_ai.confirm.safe_message": "This clears local cache for %lld low-value emails (%@) while keeping contracts, tax invoices, and archive-first attachments offline.",
        "hog_ai.confirm.safe_action": "Evict Safe Caches",
        "hog_ai.confirm.selected_title": "Evict Selected Local Email Caches?",
        "hog_ai.confirm.selected_message": "This clears local cached bodies and downloaded attachments for %lld selected emails (%@). Server copies stay intact.",

        // Studio Sheet
        "hog_ai.studio.title": "AI Storage Space Hogs Bilingual Retention Studio",
        "hog_ai.studio.subtitle": "Offline retention valuation, glossary-locked foreign subject translation, sender governance, and 7-language briefs",
        "hog_ai.studio.close": "Done",
        "hog_ai.studio.refresh_ai": "Re-Evaluate",
        "hog_ai.studio.ai_off_banner": "AI is currently disabled; showing deterministic retention heuristics and built-in translations.",
        "hog_ai.studio.kpi_safe_reclaim": "Safe to Reclaim",
        "hog_ai.studio.kpi_protected_offline": "Protected Offline",
        "hog_ai.studio.kpi_analyzed_emails": "Analyzed Emails",
        "hog_ai.studio.kpi_heavy_senders": "Heavy Senders",
        "hog_ai.studio.select_all_safe": "Select Safe Only",
        "hog_ai.studio.clear_selection": "Clear Selection",
        "hog_ai.studio.include_in_reclaim": "Include in Safe Reclaim",
        "hog_ai.studio.evict_single": "Evict Now",
        "hog_ai.studio.body_bytes_label": "Body %@",
        "hog_ai.studio.attachment_bytes_label": "Attachments %@ (%lld)",
        "hog_ai.studio.recommended_action_prefix": "Strategy:",
        "hog_ai.studio.sender_meta": "%lld emails · %lld attachments · %@",
        "hog_ai.studio.sender_rule_prefix": "Rule:",
        "hog_ai.studio.evict_selected_cta": "Evict Selected (%lld · %@)",
        "hog_ai.studio.empty_filter": "No space-hogging emails match this retention filter.",
        "hog_ai.studio.empty_emails": "No heavy cached emails are currently listed.",
        "hog_ai.studio.empty_senders": "No heavy senders are currently listed.",

        // 7-Language Brief & Notice Tab
        "hog_ai.brief.language_label": "Export Language",
        "hog_ai.brief.glossary_badge": "%lld Glossary Terms",
        "hog_ai.brief.translate_ai": "Refine with AI",
        "hog_ai.brief.translating": "Refining brief…",
        "hog_ai.brief.copy_markdown": "Copy Brief & Notice",
        "hog_ai.brief.copied_markdown": "Copied",
        "hog_ai.brief.toast_copied": "Copied bilingual storage cleanup brief & notice to clipboard",
        "hog_ai.brief.toast_evicted": "Safely evicted %lld local cache(s), reclaiming %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry & Summary Strip
        "hog_ai.entry.pill": "AI 策略师",
        "hog_ai.entry.pill_hide": "收起策略师",
        "hog_ai.entry.pill_help": "在释放大空间邮件本地缓存前运行 AI 双语价值评估与安全释存策略",
        "hog_ai.entry.summary_strip": "%lld 封 AI 认证可安全释存（%@）· %lld 封建议离线保留",

        // Verdicts
        "hog_ai.verdict.safe_to_evict_now": "安全释存",
        "hog_ai.verdict.safe_to_evict_now.short": "安全释存",
        "hog_ai.verdict.archive_before_evict": "先归档再释存",
        "hog_ai.verdict.archive_before_evict.short": "先归档",
        "hog_ai.verdict.keep_offline_critical": "重要离线保留",
        "hog_ai.verdict.keep_offline_critical.short": "离线保护",
        "hog_ai.verdict.review_large_attachments": "大附件需复核",
        "hog_ai.verdict.review_large_attachments.short": "需复核",

        // Filters & Studio Tabs
        "hog_ai.filter.all": "全部",
        "hog_ai.filter.safe_to_evict_now": "安全释存",
        "hog_ai.filter.archive_before_evict": "先归档",
        "hog_ai.filter.keep_offline_critical": "离线保留",
        "hog_ai.filter.review_large_attachments": "需复核",
        "hog_ai.studio.tab.email_assessments": "逐封双语评估",
        "hog_ai.studio.tab.sender_governance": "发件人治理策略",
        "hog_ai.studio.tab.bilingual_brief": "7 语种简报与归档通知",

        // Sender Governance Policies
        "hog_ai.sender_policy.auto_evict_newsletter": "建议自动释存 / 退订",
        "hog_ai.sender_policy.archive_attachments_first": "先导出归档大附件",
        "hog_ai.sender_policy.keep_vip_offline": "保留 VIP 离线缓存",
        "hog_ai.sender_policy.review_retention_rule": "制定周期保留规则",

        // Drawer
        "hog_ai.drawer.title": "AI 释存策略师",
        "hog_ai.drawer.badge_cached": "6h 缓存",
        "hog_ai.drawer.badge_demo": "演示样例",
        "hog_ai.drawer.badge_live": "Live AI",
        "hog_ai.drawer.badge_local": "本地初筛",
        "hog_ai.drawer.loading": "正在评估大邮件离线业务价值、翻译外语主题并核对附件占比…",
        "hog_ai.drawer.empty": "刷新空间大户列表或点击「重新评估」查看 AI 释存判定。",
        "hog_ai.drawer.ai_off_title": "当前运行确定性本地价值初筛",
        "hog_ai.drawer.ai_off_desc": "在设置中启用 AI 可解锁术语锁定的多语种主题译文与深度语义释存判定。",
        "hog_ai.drawer.open_settings": "AI 设置",
        "hog_ai.drawer.refresh": "重新评估",
        "hog_ai.drawer.collapse_help": "收起 AI 释存策略抽屉",
        "hog_ai.drawer.pill_safe": "%lld 封安全释存（%@）",
        "hog_ai.drawer.pill_protected": "%lld 封受保护（%@）",
        "hog_ai.drawer.pill_senders": "%lld 位发件人",
        "hog_ai.drawer.fact_ok": "数值守卫：%lld/%lld 封 · %@",
        "hog_ai.drawer.fact_warn": "数值守卫已修正 %lld 处偏差",
        "hog_ai.drawer.highlights_title": "双语价值评估与保护亮点",
        "hog_ai.drawer.translated_prefix": "译文：",
        "hog_ai.drawer.cta_evict_safe": "仅释存 AI 安全项（%lld · %@）",
        "hog_ai.drawer.cta_no_safe": "暂无可直接释存项",
        "hog_ai.drawer.cta_open_studio": "打开策略工作室",

        // Confirmations
        "hog_ai.confirm.safe_title": "确认仅释存 AI 认证的安全缓存？",
        "hog_ai.confirm.safe_message": "将清除 %lld 封低离线价值邮件（共 %@）的本地缓存，同时自动保护签字合同、税务发票及需先归档的大附件离线副本。",
        "hog_ai.confirm.safe_action": "执行安全释存",
        "hog_ai.confirm.selected_title": "确认释放所选邮件的本地缓存？",
        "hog_ai.confirm.selected_message": "将清除所选 %lld 封邮件（共 %@）的本地缓存正文与附件，服务器原始邮件不受影响。",

        // Studio Sheet
        "hog_ai.studio.title": "大空间占用邮件 AI 双语价值评估与安全释存工作室",
        "hog_ai.studio.subtitle": "离线业务价值判定、术语锁定外语主题译文、发件人治理策略与 7 语种清理简报",
        "hog_ai.studio.close": "完成",
        "hog_ai.studio.refresh_ai": "重新评估",
        "hog_ai.studio.ai_off_banner": "当前未开启远端 AI，正在展示确定性本地评估与内置双语对照。",
        "hog_ai.studio.kpi_safe_reclaim": "可安全回收容量",
        "hog_ai.studio.kpi_protected_offline": "受保护离线容量",
        "hog_ai.studio.kpi_analyzed_emails": "已评估大邮件",
        "hog_ai.studio.kpi_heavy_senders": "大空间发件人",
        "hog_ai.studio.select_all_safe": "仅勾选安全项",
        "hog_ai.studio.clear_selection": "清空勾选",
        "hog_ai.studio.include_in_reclaim": "纳入本次安全释存",
        "hog_ai.studio.evict_single": "立即释存",
        "hog_ai.studio.body_bytes_label": "正文 %@",
        "hog_ai.studio.attachment_bytes_label": "附件 %@（%lld 个）",
        "hog_ai.studio.recommended_action_prefix": "建议策略：",
        "hog_ai.studio.sender_meta": "%lld 封邮件 · %lld 个附件 · %@",
        "hog_ai.studio.sender_rule_prefix": "治理规则：",
        "hog_ai.studio.evict_selected_cta": "释存所选项（%lld · %@）",
        "hog_ai.studio.empty_filter": "当前筛选条件下暂无大空间邮件。",
        "hog_ai.studio.empty_emails": "当前暂无大空间占用邮件。",
        "hog_ai.studio.empty_senders": "当前暂无高占用发件人。",

        // 7-Language Brief & Notice Tab
        "hog_ai.brief.language_label": "导出语种",
        "hog_ai.brief.glossary_badge": "已注入 %lld 条术语",
        "hog_ai.brief.translate_ai": "AI 润色目标语",
        "hog_ai.brief.translating": "正在生成目标语简报…",
        "hog_ai.brief.copy_markdown": "复制简报与归档通知",
        "hog_ai.brief.copied_markdown": "已复制",
        "hog_ai.brief.toast_copied": "已复制多语种存储清理简报与归档通知到剪贴板",
        "hog_ai.brief.toast_evicted": "已安全释存 %lld 封邮件本地缓存，共释放 %@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: arguments)
    }
}
