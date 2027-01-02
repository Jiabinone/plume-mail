import Foundation

/// 100% symmetric English and Simplified Chinese localization tables for
/// Inbox AI Bilingual Weekly Status Report & Executive Memo Compiler Studio.
public enum InboxStatusReportL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar button
        "status_report.toolbar.help": "AI Bilingual Weekly Status Report & Executive Memo Studio",
        "status_report.toolbar.accessibility": "Open AI Weekly Status Report Studio",

        // Studio header & controls
        "status_report.studio.title": "AI Bilingual Status Report & Executive Memo Studio",
        "status_report.studio.subtitle": "Compiles multilingual inbox threads into a citation-backed weekly status report or executive memo",
        "status_report.studio.compile_ai": "Compile with AI",
        "status_report.studio.compiling_ai": "Compiling…",
        "status_report.studio.refresh_local": "Refresh Draft",
        "status_report.studio.close": "Close",

        // Configuration controls
        "status_report.control.window": "Window",
        "status_report.control.template": "Template",
        "status_report.control.output_mode": "Format",
        "status_report.control.target_lang": "Target",
        "status_report.control.keyword_placeholder": "Focus keyword (e.g. Q1, Tokyo, Acme)…",
        "status_report.control.clear_keyword": "Clear focus keyword",

        // Time windows
        "status_report.window.last7Days": "Last 7 Days",
        "status_report.window.last14Days": "Last 14 Days",
        "status_report.window.last30Days": "Last 30 Days",
        "status_report.window.allVisible": "All Visible",
        "status_report.window.short.last7Days": "7d",
        "status_report.window.short.last14Days": "14d",
        "status_report.window.short.last30Days": "30d",
        "status_report.window.short.allVisible": "All",

        // Templates
        "status_report.template.weeklyExecutive": "Weekly Executive Update",
        "status_report.template.weeklyExecutive.subtitle": "Wins, active workstreams, blockers, key decisions, and next week's plan",
        "status_report.template.clientMemo": "Client Progress Memo",
        "status_report.template.clientMemo.subtitle": "Delivered milestones, upcoming items, and client decisions needed",
        "status_report.template.teamHandover": "Team Handover Brief",
        "status_report.template.teamHandover.subtitle": "Active threads, pending approvals, and risk watchlist for peers",

        // Output modes
        "status_report.output.bilingualParallel": "Bilingual Parallel",
        "status_report.output.singleTarget": "Single Language",

        // Sections (default + template-specific)
        "status_report.section.completedWins": "Completed Wins",
        "status_report.section.inProgress": "In-Progress Workstreams",
        "status_report.section.blockersAndRisks": "Blockers & Risks",
        "status_report.section.decisionsMade": "Key Decisions",
        "status_report.section.nextActions": "Next Week's Plan",
        "status_report.section.client.completedWins": "Delivered Milestones",
        "status_report.section.client.nextActions": "Upcoming Deliverables",
        "status_report.section.client.decisionsMade": "Decisions & Sign-Offs Needed",
        "status_report.section.handover.inProgress": "Active Threads in Flight",
        "status_report.section.handover.decisionsMade": "Pending Approvals",
        "status_report.section.handover.blockersAndRisks": "Watchlist & Escalations",

        // Badges & KPIs
        "status_report.badge.ai": "AI Compiled",
        "status_report.badge.demo": "Demo Memo",
        "status_report.badge.local": "Local Baseline",
        "status_report.kpi.messages": "%lld emails",
        "status_report.kpi.senders": "%lld senders",
        "status_report.kpi.needs_reply": "%lld needs reply",
        "status_report.kpi.starred": "%lld starred",
        "status_report.kpi.languages": "Scripts: %@",
        "status_report.kpi.items_count": "%lld",

        // Cards & provenance
        "status_report.card.exec_summary": "Executive Summary",
        "status_report.card.include_section": "Include in export",
        "status_report.card.owner": "Owner",
        "status_report.card.citation_tooltip": "Jump to [%@]: %@ — %@",
        "status_report.card.provenance_title": "Grounded Email Citations (%lld)",
        "status_report.card.markdown_preview": "Markdown Preview (Slack / Notion Ready)",
        "status_report.card.show_markdown": "Show",
        "status_report.card.hide_markdown": "Hide",
        "status_report.card.empty_section": "No items captured for this section in the selected window.",

        // Banners & empty states
        "status_report.hint.ai_disabled": "AI is disabled — showing an instant deterministic baseline from scoped emails. Enable AI in Settings to synthesize bilingual executive prose.",
        "status_report.hint.open_settings": "AI Settings",
        "status_report.hint.fallback_error": "AI compilation fell back to local baseline (%@).",
        "status_report.loading.ai": "Synthesizing multilingual threads into a citation-backed executive status report…",
        "status_report.empty.no_messages": "No emails loaded in the current mailbox view.",
        "status_report.empty.no_scoped_match": "No messages match the selected time window and keyword filter.",
        "status_report.empty.reset_filters": "Reset Scope Filters",

        // Footer & export actions
        "status_report.action.save_md": "Save .md",
        "status_report.action.copy_md": "Copy Markdown",
        "status_report.action.draft_compose": "Draft Email in Compose",
        "status_report.save_panel.title": "Export Executive Status Report as Markdown",
        "status_report.save_panel.default_name": "weekly-status-report.md",

        // Toasts & footer provenance
        "status_report.toast.copied_md": "Copied Markdown status report",
        "status_report.toast.saved_md": "Saved %@",
        "status_report.toast.draft_ready": "Opened compiled status memo in Compose",
        "status_report.toast.save_failed": "Could not save report: %@",
        "status_report.footer.ai": "AI synthesis grounded in [M#] citations • Click any tag to inspect the source email",
        "status_report.footer.demo": "Demo bilingual executive report • Every [M#] tag jumps to a real demo message",
        "status_report.footer.local": "Instant local baseline • Click Compile with AI for full bilingual executive synthesis",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar button
        "status_report.toolbar.help": "AI 跨语种项目周报与高管进展备忘录编译工作室",
        "status_report.toolbar.accessibility": "打开 AI 跨语种项目周报工作室",

        // Studio header & controls
        "status_report.studio.title": "AI 跨语种项目周报与高管备忘录工作室",
        "status_report.studio.subtitle": "将指定时间窗内的多语种收件箱往来自动编译为带引用溯源的双语周报与高管进展备忘录",
        "status_report.studio.compile_ai": "AI 编译周报",
        "status_report.studio.compiling_ai": "正在编译…",
        "status_report.studio.refresh_local": "刷新本地基线",
        "status_report.studio.close": "关闭",

        // Configuration controls
        "status_report.control.window": "时间范围",
        "status_report.control.template": "汇报模板",
        "status_report.control.output_mode": "输出模式",
        "status_report.control.target_lang": "目标语种",
        "status_report.control.keyword_placeholder": "项目/主题关键词过滤（如 Q1、Tokyo、Acme）…",
        "status_report.control.clear_keyword": "清除关键词",

        // Time windows
        "status_report.window.last7Days": "最近 7 天",
        "status_report.window.last14Days": "最近 14 天",
        "status_report.window.last30Days": "最近 30 天",
        "status_report.window.allVisible": "全部可见邮件",
        "status_report.window.short.last7Days": "7 天",
        "status_report.window.short.last14Days": "14 天",
        "status_report.window.short.last30Days": "30 天",
        "status_report.window.short.allVisible": "全部",

        // Templates
        "status_report.template.weeklyExecutive": "高管周报 (Executive)",
        "status_report.template.weeklyExecutive.subtitle": "已完成成果、推进中事项、阻塞与风险、关键决策及下周计划",
        "status_report.template.clientMemo": "客户进展备忘录 (Client)",
        "status_report.template.clientMemo.subtitle": "已交付里程碑、即将推进项与待客户确认决策",
        "status_report.template.teamHandover": "团队交接简报 (Handover)",
        "status_report.template.teamHandover.subtitle": "在途核心线程、待审批事项与重点观察清单",

        // Output modes
        "status_report.output.bilingualParallel": "双语对照",
        "status_report.output.singleTarget": "单语成稿",

        // Sections (default + template-specific)
        "status_report.section.completedWins": "已完成成果 (Wins)",
        "status_report.section.inProgress": "推进中工作流 (In Progress)",
        "status_report.section.blockersAndRisks": "阻塞与风险 (Blockers & Risks)",
        "status_report.section.decisionsMade": "关键决策与签核 (Decisions)",
        "status_report.section.nextActions": "下周行动计划 (Next Plan)",
        "status_report.section.client.completedWins": "已交付里程碑",
        "status_report.section.client.nextActions": "即将交付与下一步",
        "status_report.section.client.decisionsMade": "待确认决策与签核",
        "status_report.section.handover.inProgress": "在途活跃线程",
        "status_report.section.handover.decisionsMade": "待审批与待回应",
        "status_report.section.handover.blockersAndRisks": "风险观察清单",

        // Badges & KPIs
        "status_report.badge.ai": "AI 智能编译",
        "status_report.badge.demo": "演示双语周报",
        "status_report.badge.local": "本地即时基线",
        "status_report.kpi.messages": "%lld 封邮件",
        "status_report.kpi.senders": "%lld 位联系人",
        "status_report.kpi.needs_reply": "%lld 封待回复",
        "status_report.kpi.starred": "%lld 封星标",
        "status_report.kpi.languages": "语种：%@",
        "status_report.kpi.items_count": "%lld 项",

        // Cards & provenance
        "status_report.card.exec_summary": "高管执行摘要",
        "status_report.card.include_section": "导出时包含此模块",
        "status_report.card.owner": "牵头/发件人",
        "status_report.card.citation_tooltip": "直达 [%@]：%@ — %@",
        "status_report.card.provenance_title": "引用邮件溯源清单 (%lld)",
        "status_report.card.markdown_preview": "Markdown 预览（可直接粘贴至 Slack / Notion）",
        "status_report.card.show_markdown": "展开",
        "status_report.card.hide_markdown": "收起",
        "status_report.card.empty_section": "当前筛选范围下该板块暂无归纳条目。",

        // Banners & empty states
        "status_report.hint.ai_disabled": "当前未启用 AI，已展示零延迟本地结构化基线；在设置中开启 AI 即可由大模型生成高质量跨语种高管周报。",
        "status_report.hint.open_settings": "AI 设置",
        "status_report.hint.fallback_error": "AI 编译异常，已自动回退为本地基线（%@）。",
        "status_report.loading.ai": "正在提炼多语种收件箱脉络并编译带引用溯源的高管周报…",
        "status_report.empty.no_messages": "当前邮箱列表暂无可用于汇总的邮件。",
        "status_report.empty.no_scoped_match": "当前时间窗与关键词条件下没有匹配的邮件。",
        "status_report.empty.reset_filters": "重置筛选范围",

        // Footer & export actions
        "status_report.action.save_md": "保存 .md 文件",
        "status_report.action.copy_md": "复制 Markdown",
        "status_report.action.draft_compose": "转入撰写邮件",
        "status_report.save_panel.title": "导出项目周报 / 高管备忘录为 Markdown",
        "status_report.save_panel.default_name": "weekly-status-report.md",

        // Toasts & footer provenance
        "status_report.toast.copied_md": "已复制 Markdown 格式周报",
        "status_report.toast.saved_md": "已保存 %@",
        "status_report.toast.draft_ready": "已将编译后的高管备忘录载入撰写窗口",
        "status_report.toast.save_failed": "保存文件失败：%@",
        "status_report.footer.ai": "AI 引用溯源成稿 • 点击任意 [M#] 标签直达原邮件",
        "status_report.footer.demo": "演示双语高管周报 • 所有 [M#] 引用标签均真实跳转至当前演示邮件",
        "status_report.footer.local": "零延迟本地基线草稿 • 点击「AI 编译周报」生成跨语种高管备忘录",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        if resolvedLocaleCode(from: localeCode) == "zh-Hans", let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
