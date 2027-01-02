import Foundation

/// 100% symmetric English and Simplified Chinese localization tables for
/// Inbox AI Cross-Language Topic Clusters & Bilingual Storyboard Studio.
package enum InboxTopicClustersL10n: Sendable {
    package static let enTable: [String: String] = [
        // Toolbar button
        "clusters.toolbar.help": "AI Cross-Language Topic Clusters & Bilingual Storyboard",
        "clusters.toolbar.accessibility": "Open AI Topic Clusters Studio",

        // Studio header & controls
        "clusters.studio.title": "AI Topic Clusters & Bilingual Storyboard",
        "clusters.studio.subtitle": "Groups fragmented multilingual threads into actionable bilingual topic stories",
        "clusters.studio.run_ai": "Synthesize with AI",
        "clusters.studio.running_ai": "Clustering…",
        "clusters.studio.refresh": "Refresh",
        "clusters.studio.close": "Close",

        // KPI & badges
        "clusters.kpi.analyzed": "%lld emails scanned",
        "clusters.kpi.clusters": "%lld clusters",
        "clusters.kpi.cross_lang": "%lld cross-language",
        "clusters.badge.ai_enriched": "AI Storyboard",
        "clusters.badge.local_preview": "Instant Local Preview",
        "clusters.badge.demo": "Demo Storyboard",
        "clusters.badge.cross_lang": "Cross-Language Story",
        "clusters.badge.unread_count": "%lld unread",
        "clusters.badge.msg_count": "%lld emails",

        // Urgency tiers
        "clusters.urgency.critical": "Critical",
        "clusters.urgency.actionNeeded": "Action Needed",
        "clusters.urgency.fyi": "FYI",
        "clusters.urgency.noise": "Noise & Digests",

        // Filter modes
        "clusters.filter.all": "All",
        "clusters.filter.crossLanguage": "Cross-Language",
        "clusters.filter.critical": "Critical",
        "clusters.filter.actionNeeded": "Action Needed",
        "clusters.filter.noise": "Noise",

        // Card structure
        "clusters.card.summary_label": "Bilingual Synthesis",
        "clusters.card.action_label": "Recommended Next Action",
        "clusters.card.stakeholders": "Key Stakeholders",
        "clusters.card.cited_messages": "Cited Threads (%lld)",
        "clusters.card.expand_messages": "Show all %lld",
        "clusters.card.collapse_messages": "Show fewer",
        "clusters.card.jump_hint": "Open in Reader",
        "clusters.card.unread_badge": "Unread",

        // Cluster actions
        "clusters.action.mark_read": "Mark Read",
        "clusters.action.star": "Star",
        "clusters.action.archive": "Archive",
        "clusters.action.copy_brief": "Copy Brief",
        "clusters.action.draft_update": "Draft Update",

        // Banners & states
        "clusters.hint.ai_disabled": "AI is disabled — showing instant local topic clustering. Enable AI in Settings to merge cross-language threads semantically.",
        "clusters.hint.open_settings": "AI Settings",
        "clusters.hint.fallback_error": "AI clustering fell back to local grouping (%@).",
        "clusters.loading.ai": "Synthesizing cross-language topic clusters and bilingual storyboard…",
        "clusters.empty.no_messages": "No emails loaded in the current view to cluster.",
        "clusters.empty.filter_no_match": "No topic clusters match the selected filter.",
        "clusters.empty.show_all": "Show All Clusters",

        // Toasts & footer
        "clusters.toast.marked_read": "Marked %lld emails in cluster as read",
        "clusters.toast.starred": "Updated star for %lld emails in cluster",
        "clusters.toast.archived": "Archived %lld emails from cluster",
        "clusters.toast.copied_brief": "Copied bilingual cluster brief",
        "clusters.toast.draft_ready": "Prepared bilingual cluster update draft",
        "clusters.footer.ai": "AI cross-language synthesis • Click any cited email to open in Reader",
        "clusters.footer.demo": "Demo bilingual storyboard • All cited emails link to live demo messages",
        "clusters.footer.local": "Zero-latency local heuristic pre-clusters • Click Synthesize with AI for semantic merge",
    ]

    package static let zhHansTable: [String: String] = [
        // Toolbar button
        "clusters.toolbar.help": "AI 跨语种主题聚类与双语故事板工作室",
        "clusters.toolbar.accessibility": "打开 AI 主题聚类工作室",

        // Studio header & controls
        "clusters.studio.title": "AI 跨语种主题聚类与双语故事板",
        "clusters.studio.subtitle": "将分散在多语种、不同标题中的关联往来自动收敛为可执行双语故事板",
        "clusters.studio.run_ai": "AI 深度聚类",
        "clusters.studio.running_ai": "聚类分析中…",
        "clusters.studio.refresh": "重新聚类",
        "clusters.studio.close": "关闭",

        // KPI & badges
        "clusters.kpi.analyzed": "已扫描 %lld 封",
        "clusters.kpi.clusters": "%lld 个主题簇",
        "clusters.kpi.cross_lang": "%lld 个跨语种",
        "clusters.badge.ai_enriched": "AI 双语故事板",
        "clusters.badge.local_preview": "即时本地预聚类",
        "clusters.badge.demo": "演示故事板",
        "clusters.badge.cross_lang": "跨语种故事",
        "clusters.badge.unread_count": "%lld 未读",
        "clusters.badge.msg_count": "%lld 封邮件",

        // Urgency tiers
        "clusters.urgency.critical": "紧急阻断",
        "clusters.urgency.actionNeeded": "待处理",
        "clusters.urgency.fyi": "知悉即可",
        "clusters.urgency.noise": "降噪简报",

        // Filter modes
        "clusters.filter.all": "全部",
        "clusters.filter.crossLanguage": "跨语种",
        "clusters.filter.critical": "紧急",
        "clusters.filter.actionNeeded": "待处理",
        "clusters.filter.noise": "降噪",

        // Card structure
        "clusters.card.summary_label": "双语综合脉络",
        "clusters.card.action_label": "建议下一步动作",
        "clusters.card.stakeholders": "核心干系人",
        "clusters.card.cited_messages": "引用邮件 (%lld)",
        "clusters.card.expand_messages": "展开全部 %lld 封",
        "clusters.card.collapse_messages": "收起列表",
        "clusters.card.jump_hint": "在阅读器中打开",
        "clusters.card.unread_badge": "未读",

        // Cluster actions
        "clusters.action.mark_read": "标为已读",
        "clusters.action.star": "加星",
        "clusters.action.archive": "归档整簇",
        "clusters.action.copy_brief": "复制双语简报",
        "clusters.action.draft_update": "起草同步邮件",

        // Banners & states
        "clusters.hint.ai_disabled": "当前未启用 AI，已展示零延迟本地主题预聚类；在设置中开启 AI 即可深度合并跨语种关联邮件。",
        "clusters.hint.open_settings": "AI 设置",
        "clusters.hint.fallback_error": "AI 聚类异常，已回退为本地分组（%@）。",
        "clusters.loading.ai": "正在进行跨语种语义聚类并提炼双语故事板…",
        "clusters.empty.no_messages": "当前列表暂无可聚类的邮件。",
        "clusters.empty.filter_no_match": "当前筛选条件下没有匹配的主题簇。",
        "clusters.empty.show_all": "查看全部主题簇",

        // Toasts & footer
        "clusters.toast.marked_read": "已将该主题簇内 %lld 封邮件标为已读",
        "clusters.toast.starred": "已更新该主题簇内 %lld 封邮件的星标状态",
        "clusters.toast.archived": "已归档该主题簇的 %lld 封邮件",
        "clusters.toast.copied_brief": "已复制双语主题简报",
        "clusters.toast.draft_ready": "已生成双语进展同步草稿",
        "clusters.footer.ai": "AI 跨语种语义综合 • 点击任意引用邮件直达阅读器",
        "clusters.footer.demo": "演示双语故事板 • 所有引用邮件均真实关联当前演示收件箱",
        "clusters.footer.local": "零延迟本地启发式预聚类 • 点击「AI 深度聚类」执行跨语种语义合并",
    ]

    package static let allKeys: [String] = Array(enTable.keys).sorted()

    package static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    package static func string(_ key: String, localeCode: String) -> String {
        if resolvedLocaleCode(from: localeCode) == "zh-Hans", let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
