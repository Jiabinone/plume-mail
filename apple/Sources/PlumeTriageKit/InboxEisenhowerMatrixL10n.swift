import Foundation

/// 100% symmetric English and Simplified Chinese localization tables for
/// Inbox AI Bilingual Eisenhower Priority & Effort Matrix Studio.
package enum InboxEisenhowerMatrixL10n: Sendable {
    package static let enTable: [String: String] = [
        // Sidebar & studio chrome
        "matrix.sidebar.title": "Priority Matrix",
        "matrix.sidebar.help": "Open AI Bilingual Eisenhower Priority & Effort Matrix Studio",
        "matrix.studio.title": "AI Bilingual Priority & Effort Matrix",
        "matrix.studio.subtitle": "Turns mixed-language emails into Q1–Q4 execution decisions with effort estimates",
        "matrix.studio.run_ai": "AI Deep Rank",
        "matrix.studio.running_ai": "Ranking…",
        "matrix.studio.refresh": "Re-Rank",
        "matrix.studio.copy_markdown": "Copy Action Plan",
        "matrix.studio.close": "Close",

        // Badges & KPIs
        "matrix.badge.demo": "Demo Matrix",
        "matrix.badge.ai_enriched": "AI Prioritized",
        "matrix.badge.local_preview": "Instant Matrix",
        "matrix.kpi.items": "%lld emails",
        "matrix.kpi.total_minutes": "~%lld min total",
        "matrix.kpi.cross_lang": "%lld bilingual",

        // Quadrants
        "matrix.quadrant.do_now.title": "Q1 · Do Now",
        "matrix.quadrant.do_now.subtitle": "Urgent & Important · Immediate action",
        "matrix.quadrant.schedule.title": "Q2 · Schedule Deep Work",
        "matrix.quadrant.schedule.subtitle": "Important, Not Urgent · Batch snooze to morning",
        "matrix.quadrant.quick_delegate.title": "Q3 · 2-Min Blitz / Delegate",
        "matrix.quadrant.quick_delegate.subtitle": "Urgent, Low Effort · Quick bilingual reply",
        "matrix.quadrant.low_priority_sweep.title": "Q4 · Low Priority Sweep",
        "matrix.quadrant.low_priority_sweep.subtitle": "Low Urgency & Value · Safe bulk archive",
        "matrix.quadrant.stats": "%lld · ~%lldm",
        "matrix.quadrant.empty": "Nothing queued in this quadrant",

        // Effort buckets
        "matrix.effort.two_min": "< 2 min",
        "matrix.effort.short": "5–15 min",
        "matrix.effort.deep_work": "20+ min",
        "matrix.effort.no_reply": "No Reply",

        // Focus presets & custom goal
        "matrix.focus.label": "Today's Focus",
        "matrix.focus.balanced": "Balanced",
        "matrix.focus.fifteen_min_sprint": "15-Min Pre-Meeting",
        "matrix.focus.revenue_and_clients": "Clients & Revenue",
        "matrix.focus.engineering_and_ops": "Eng & Incidents",
        "matrix.focus.placeholder": "Add custom goal (e.g. Board meeting at 2 PM — surface finance blockers & contracts)…",
        "matrix.focus.apply": "Focus Matrix",
        "matrix.focus.clear": "Clear",

        // Card badges & actions
        "matrix.card.unread": "Unread",
        "matrix.card.vip": "VIP",
        "matrix.card.deadline": "Deadline",
        "matrix.card.urgency_label": "U:%lld",
        "matrix.card.importance_label": "I:%lld",
        "matrix.card.open_email": "Open",
        "matrix.card.draft_reply": "Reply Draft",
        "matrix.card.copy_starter": "Copy Starter",
        "matrix.card.move_to": "Move",

        // Quadrant batch actions
        "matrix.batch.snooze_q2": "Snooze All → 9:00 AM",
        "matrix.batch.archive_q4": "Archive Q4 Noise",
        "matrix.batch.copy_q1": "Copy Q1 Checklist",

        // Summary, banners, toasts & footer
        "matrix.summary.label": "Decision Brief",
        "matrix.hint.ai_disabled": "AI is disabled — showing instant heuristic matrix. Enable AI in Settings for cross-language semantic scoring.",
        "matrix.hint.open_settings": "AI Settings",
        "matrix.hint.fallback_error": "AI ranking fell back to local matrix (%@).",
        "matrix.loading.ai": "Scoring multilingual urgency, importance, and reply effort…",
        "matrix.empty.no_messages": "No inbox emails loaded to build the priority matrix.",
        "matrix.toast.snoozed_q2": "Snoozed %lld Q2 email(s) to tomorrow 9:00 AM",
        "matrix.toast.archived_q4": "Archived %lld Q4 low-priority email(s)",
        "matrix.toast.copied_plan": "Copied bilingual Markdown action plan",
        "matrix.toast.copied_q1": "Copied Q1 priority checklist",
        "matrix.toast.copied_starter": "Copied bilingual reply starter",
        "matrix.toast.moved_quadrant": "Moved to %@",
        "matrix.toast.no_live_match": "This preview item is not currently loaded in the active inbox list",
        "matrix.toast.draft_ready": "Prepared bilingual reply draft",
        "matrix.footer.ai": "AI multilingual matrix • Reassign quadrants manually or execute Q2/Q4 batch actions directly",
        "matrix.footer.demo": "Demo matrix mapped to live demo emails • Try focus presets, Q2 snooze, or Q4 bulk archive",
        "matrix.footer.local": "Zero-latency heuristic matrix • Click AI Deep Rank for cross-language semantic re-scoring",
    ]

    package static let zhHansTable: [String: String] = [
        // Sidebar & studio chrome
        "matrix.sidebar.title": "四象限决策矩阵",
        "matrix.sidebar.help": "打开收件箱 AI 跨语种四象限优先级与耗时矩阵工作室",
        "matrix.studio.title": "AI 跨语种四象限优先级与耗时矩阵",
        "matrix.studio.subtitle": "将混杂多语种的收件箱秒级拆解为 Q1–Q4 可执行决策与耗时预估",
        "matrix.studio.run_ai": "AI 深度重排",
        "matrix.studio.running_ai": "重排中…",
        "matrix.studio.refresh": "重新排布",
        "matrix.studio.copy_markdown": "复制行动清单",
        "matrix.studio.close": "关闭",

        // Badges & KPIs
        "matrix.badge.demo": "演示矩阵",
        "matrix.badge.ai_enriched": "AI 深度重排",
        "matrix.badge.local_preview": "即时本地初排",
        "matrix.kpi.items": "共 %lld 封",
        "matrix.kpi.total_minutes": "预计 ~%lld 分钟",
        "matrix.kpi.cross_lang": "%lld 封双语译题",

        // Quadrants
        "matrix.quadrant.do_now.title": "Q1 · 紧急且重要 · 立即行动",
        "matrix.quadrant.do_now.subtitle": "高风险阻塞或临近截止，优先立刻处理",
        "matrix.quadrant.schedule.title": "Q2 · 重要不紧急 · 排期深处",
        "matrix.quadrant.schedule.subtitle": "需深度思考与决策，适合一键延后至明早",
        "matrix.quadrant.quick_delegate.title": "Q3 · 紧急低耗时 · 2 分钟速回",
        "matrix.quadrant.quick_delegate.subtitle": "简短确认或委派即可清零，快速收尾",
        "matrix.quadrant.low_priority_sweep.title": "Q4 · 低优先噪音 · 批量清零",
        "matrix.quadrant.low_priority_sweep.subtitle": "简报推送或低价值通知，支持整象限归档",
        "matrix.quadrant.stats": "%lld 封 · ~%lld分",
        "matrix.quadrant.empty": "该象限当前暂无待处理邮件",

        // Effort buckets
        "matrix.effort.two_min": "< 2 分钟",
        "matrix.effort.short": "5–15 分钟",
        "matrix.effort.deep_work": "20+ 分钟",
        "matrix.effort.no_reply": "无需回复",

        // Focus presets & custom goal
        "matrix.focus.label": "今日焦点",
        "matrix.focus.balanced": "均衡全局",
        "matrix.focus.fifteen_min_sprint": "会前 15 分钟冲刺",
        "matrix.focus.revenue_and_clients": "客户与营收优先",
        "matrix.focus.engineering_and_ops": "工程与故障清零",
        "matrix.focus.placeholder": "输入今日目标（如：下午 2 点董事会，优先暴露财务阻塞与合同审批）…",
        "matrix.focus.apply": "聚焦重排",
        "matrix.focus.clear": "清空",

        // Card badges & actions
        "matrix.card.unread": "未读",
        "matrix.card.vip": "VIP",
        "matrix.card.deadline": "临近截止",
        "matrix.card.urgency_label": "紧:%lld",
        "matrix.card.importance_label": "重:%lld",
        "matrix.card.open_email": "打开原邮件",
        "matrix.card.draft_reply": "双语速回",
        "matrix.card.copy_starter": "复制开场白",
        "matrix.card.move_to": "移至",

        // Quadrant batch actions
        "matrix.batch.snooze_q2": "全部延后明早 9:00",
        "matrix.batch.archive_q4": "批量归档 Q4 噪音",
        "matrix.batch.copy_q1": "复制 Q1 清单",

        // Summary, banners, toasts & footer
        "matrix.summary.label": "决策摘要",
        "matrix.hint.ai_disabled": "当前未启用 AI，已呈现零延迟本地启发式矩阵；前往设置开启 AI 可获得跨语种语义重排与译题。",
        "matrix.hint.open_settings": "AI 设置",
        "matrix.hint.fallback_error": "AI 重排异常，已回退本地矩阵（%@）。",
        "matrix.loading.ai": "正在进行跨语种紧要度评分、耗时预估与译题提炼…",
        "matrix.empty.no_messages": "当前收件箱暂无可排布的邮件。",
        "matrix.toast.snoozed_q2": "已将 %lld 封 Q2 邮件延后至明早 9:00",
        "matrix.toast.archived_q4": "已批量归档 %lld 封 Q4 低优先邮件",
        "matrix.toast.copied_plan": "已复制双语四象限 Markdown 行动清单",
        "matrix.toast.copied_q1": "已复制 Q1 立即行动清单",
        "matrix.toast.copied_starter": "已复制双语回复开场白",
        "matrix.toast.moved_quadrant": "已移至%@",
        "matrix.toast.no_live_match": "该演示样本未在当前活跃收件箱列表中",
        "matrix.toast.draft_ready": "已预填双语速回草稿",
        "matrix.footer.ai": "AI 跨语种决策矩阵 • 支持单卡手动调象限与 Q2/Q4 整象限真实批执行",
        "matrix.footer.demo": "演示矩阵已绑定当前演示邮件 • 可直接体验焦点切换、Q2 批量延后与 Q4 一键归档",
        "matrix.footer.local": "零延迟本地初排 • 点击「AI 深度重排」或输入今日目标启用语义打分",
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
