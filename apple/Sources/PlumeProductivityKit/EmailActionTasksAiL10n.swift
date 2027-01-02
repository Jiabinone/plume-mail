import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Per-Message Action Tasks Bilingual Extractor, Priority Strategist & Delegation Studio.
public enum EmailActionTasksAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry & Drawer
        "action_tasks_ai.button.trigger": "AI Deep Tasks",
        "action_tasks_ai.button.trigger_short": "AI Tasks",
        "action_tasks_ai.drawer.title": "AI Bilingual Task Copilot",
        "action_tasks_ai.drawer.subtitle": "Implicit commitments, owners & Reminders-ready titles",
        "action_tasks_ai.drawer.loading": "Mining implicit commitments & priorities...",
        "action_tasks_ai.drawer.empty": "No additional implicit commitments detected for this message.",
        "action_tasks_ai.drawer.refresh": "Re-analyze message",
        "action_tasks_ai.drawer.open_studio": "Open Studio",
        "action_tasks_ai.drawer.close": "Close AI drawer",
        "action_tasks_ai.drawer.adopt_one": "Adopt",
        "action_tasks_ai.drawer.in_checklist": "In List",
        "action_tasks_ai.drawer.adopt_all": "Adopt New (%lld)",
        "action_tasks_ai.drawer.adopt_all_done": "All Adopted",
        "action_tasks_ai.drawer.more_items": "+%lld more in Studio",
        "action_tasks_ai.drawer.offline_hint": "Local multilingual mining active. Enable AI in Settings for deeper cloud analysis.",
        "action_tasks_ai.drawer.open_settings": "AI Settings",
        "action_tasks_ai.drawer.error_fallback": "Live AI unavailable (%@); showing local bilingual extraction.",

        // Badges & Stats
        "action_tasks_ai.badge.live": "Live AI",
        "action_tasks_ai.badge.local": "Local Engine",
        "action_tasks_ai.badge.demo": "Demo",
        "action_tasks_ai.badge.cached": "Cached",
        "action_tasks_ai.badge.fact_ok": "Fact Guard OK",
        "action_tasks_ai.badge.fact_warn": "%lld Fact Alert(s)",
        "action_tasks_ai.stat.new_tasks": "%lld New",
        "action_tasks_ai.stat.my_tasks": "%lld Mine",
        "action_tasks_ai.stat.sender_tasks": "%lld Sender",
        "action_tasks_ai.stat.urgent_tasks": "%lld Urgent",

        // Owners
        "action_tasks_ai.owner.me": "Me",
        "action_tasks_ai.owner.sender": "Sender",
        "action_tasks_ai.owner.colleague": "Colleague",
        "action_tasks_ai.filter.all": "All",
        "action_tasks_ai.filter.me": "My Actions",
        "action_tasks_ai.filter.sender": "Waiting on Sender",
        "action_tasks_ai.filter.colleague": "Delegate",

        // Priority
        "action_tasks_ai.priority.urgent": "Urgent",
        "action_tasks_ai.priority.high": "High",
        "action_tasks_ai.priority.normal": "Normal",

        // Title Formats
        "action_tasks_ai.format.label": "Adopt As:",
        "action_tasks_ai.format.target_language": "Native",
        "action_tasks_ai.format.source_language": "Original",
        "action_tasks_ai.format.bilingual_pair": "Bilingual",

        // Studio Shell & Tabs
        "action_tasks_ai.studio.title": "AI Action Tasks Bilingual Studio",
        "action_tasks_ai.studio.subtitle": "Mine implicit commitments, adopt to Reminders & draft cross-language replies",
        "action_tasks_ai.studio.source_lang": "Source: %@",
        "action_tasks_ai.studio.close": "Close",
        "action_tasks_ai.studio.tab.mining": "Deep Mining & Adopt",
        "action_tasks_ai.studio.tab.reply": "Confirm & Delegate Reply",

        // Studio Tab 1
        "action_tasks_ai.mining.copy_markdown": "Copy Bilingual Brief",
        "action_tasks_ai.mining.toast_copied": "Copied bilingual action brief",
        "action_tasks_ai.mining.toast_adopted_one": "Added task to checklist",
        "action_tasks_ai.mining.toast_adopted_many": "Added %lld new task(s) to checklist",
        "action_tasks_ai.mining.empty_filter": "No tasks match the selected owner filter.",
        "action_tasks_ai.mining.evidence_label": "Source Evidence",
        "action_tasks_ai.mining.blocker_label": "Blocker / Risk",
        "action_tasks_ai.mining.reminders_label": "Reminders Title",
        "action_tasks_ai.mining.draft_reply_for_item": "Draft Reply",
        "action_tasks_ai.mining.fact_preserved": "Verified %lld key fact(s): %@",
        "action_tasks_ai.mining.fact_missing": "Check missing detail(s): %@",

        // Studio Tab 2 (Reply)
        "action_tasks_ai.reply.mode.confirm_eta": "Confirm Commitments & ETA",
        "action_tasks_ai.reply.mode.delegate_handoff": "Delegate Handoff",
        "action_tasks_ai.reply.tone.executive": "Executive Concise",
        "action_tasks_ai.reply.tone.polite": "Polite & Formal",
        "action_tasks_ai.reply.tone.collaborative": "Warm & Collaborative",
        "action_tasks_ai.reply.language_label": "Output Language",
        "action_tasks_ai.reply.tone_label": "Tone",
        "action_tasks_ai.reply.delegate_label": "Delegate / Colleague",
        "action_tasks_ai.reply.delegate_placeholder": "Optional teammate name (e.g. Alex / Ops Team)...",
        "action_tasks_ai.reply.note_label": "Context / ETA Note",
        "action_tasks_ai.reply.note_placeholder": "Add ETA, decision, or handoff scope (optional)...",
        "action_tasks_ai.reply.regenerate": "Regenerate",
        "action_tasks_ai.reply.generating": "Composing cross-language reply & back-translation...",
        "action_tasks_ai.reply.target_card_title": "Target Reply (%@)",
        "action_tasks_ai.reply.back_translation_title": "Back-Translation Verification",
        "action_tasks_ai.reply.subject_prefix": "Subject:",
        "action_tasks_ai.reply.glossary_applied": "%lld Glossary Term(s)",
        "action_tasks_ai.reply.copy_draft": "Copy Reply",
        "action_tasks_ai.reply.toast_copied": "Copied cross-language reply",
        "action_tasks_ai.reply.open_compose": "Open in Compose Reply",
        "action_tasks_ai.reply.copy_fallback_notice": "Original message closed; reply copied to clipboard",

        // Fact Guard & Markdown
        "action_tasks_ai.fact.warning_missing": "Missing key detail in output: %@",
        "action_tasks_ai.fact.all_clean": "All dates, amounts, and IDs preserved.",
        "action_tasks_ai.markdown.header": "## Bilingual Action Brief — %@",
        "action_tasks_ai.markdown.summary": "**Executive Summary:** %@",
        "action_tasks_ai.markdown.owner_section": "### %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry & Drawer
        "action_tasks_ai.button.trigger": "AI 深度任务",
        "action_tasks_ai.button.trigger_short": "AI 任务",
        "action_tasks_ai.drawer.title": "AI 双语行动任务副驾驶",
        "action_tasks_ai.drawer.subtitle": "隐性承诺挖掘、责任分级与提醒事项双语规范化",
        "action_tasks_ai.drawer.loading": "正在深度挖掘隐性承诺与优先级…",
        "action_tasks_ai.drawer.empty": "当前邮件未发现额外遗漏的隐性行动承诺。",
        "action_tasks_ai.drawer.refresh": "重新分析邮件",
        "action_tasks_ai.drawer.open_studio": "打开工作室",
        "action_tasks_ai.drawer.close": "收起 AI 抽屉",
        "action_tasks_ai.drawer.adopt_one": "采纳",
        "action_tasks_ai.drawer.in_checklist": "已在清单",
        "action_tasks_ai.drawer.adopt_all": "全部采纳 (%lld)",
        "action_tasks_ai.drawer.adopt_all_done": "已全部采纳",
        "action_tasks_ai.drawer.more_items": "工作室内还有 %lld 项",
        "action_tasks_ai.drawer.offline_hint": "已启用本地多语种挖掘；前往设置开启 AI 可获得更深度的云端语义分析。",
        "action_tasks_ai.drawer.open_settings": "AI 设置",
        "action_tasks_ai.drawer.error_fallback": "在线 AI 暂不可用（%@），已切换本地双语引擎。",

        // Badges & Stats
        "action_tasks_ai.badge.live": "实时 AI",
        "action_tasks_ai.badge.local": "本地引擎",
        "action_tasks_ai.badge.demo": "演示数据",
        "action_tasks_ai.badge.cached": "已缓存",
        "action_tasks_ai.badge.fact_ok": "事实守卫通过",
        "action_tasks_ai.badge.fact_warn": "%lld 项事实提醒",
        "action_tasks_ai.stat.new_tasks": "新发现 %lld",
        "action_tasks_ai.stat.my_tasks": "我方待办 %lld",
        "action_tasks_ai.stat.sender_tasks": "待对方 %lld",
        "action_tasks_ai.stat.urgent_tasks": "紧急 %lld",

        // Owners
        "action_tasks_ai.owner.me": "我方负责",
        "action_tasks_ai.owner.sender": "等待对方",
        "action_tasks_ai.owner.colleague": "建议委派",
        "action_tasks_ai.filter.all": "全部",
        "action_tasks_ai.filter.me": "我方待办",
        "action_tasks_ai.filter.sender": "待对方确认",
        "action_tasks_ai.filter.colleague": "转交委派",

        // Priority
        "action_tasks_ai.priority.urgent": "紧急",
        "action_tasks_ai.priority.high": "高优",
        "action_tasks_ai.priority.normal": "常规",

        // Title Formats
        "action_tasks_ai.format.label": "采纳格式:",
        "action_tasks_ai.format.target_language": "母语译文",
        "action_tasks_ai.format.source_language": "保留原文",
        "action_tasks_ai.format.bilingual_pair": "双语对照",

        // Studio Shell & Tabs
        "action_tasks_ai.studio.title": "单封邮件行动任务 AI 双语工作室",
        "action_tasks_ai.studio.subtitle": "深度双语任务挖掘、一键规范化采纳与跨语言 ETA 确认 / 委派回复",
        "action_tasks_ai.studio.source_lang": "原文语种: %@",
        "action_tasks_ai.studio.close": "关闭",
        "action_tasks_ai.studio.tab.mining": "深度挖掘与采纳",
        "action_tasks_ai.studio.tab.reply": "跨语言确认与委派",

        // Studio Tab 1
        "action_tasks_ai.mining.copy_markdown": "复制双语行动简报",
        "action_tasks_ai.mining.toast_copied": "已复制双语行动简报",
        "action_tasks_ai.mining.toast_adopted_one": "已加入当前邮件行动清单",
        "action_tasks_ai.mining.toast_adopted_many": "已采纳 %lld 项新任务到行动清单",
        "action_tasks_ai.mining.empty_filter": "当前责任方筛选下暂无行动项。",
        "action_tasks_ai.mining.evidence_label": "原文依据",
        "action_tasks_ai.mining.blocker_label": "阻塞与风险",
        "action_tasks_ai.mining.reminders_label": "提醒事项规范标题",
        "action_tasks_ai.mining.draft_reply_for_item": "起草确认/委派",
        "action_tasks_ai.mining.fact_preserved": "已核验 %lld 处关键事实：%@",
        "action_tasks_ai.mining.fact_missing": "请复核遗漏细节：%@",

        // Studio Tab 2 (Reply)
        "action_tasks_ai.reply.mode.confirm_eta": "向发件人确认 ETA",
        "action_tasks_ai.reply.mode.delegate_handoff": "委派同事跟进",
        "action_tasks_ai.reply.tone.executive": "简洁执行",
        "action_tasks_ai.reply.tone.polite": "专业礼貌",
        "action_tasks_ai.reply.tone.collaborative": "温和协商",
        "action_tasks_ai.reply.language_label": "输出语种",
        "action_tasks_ai.reply.tone_label": "沟通语气",
        "action_tasks_ai.reply.delegate_label": "委派对象",
        "action_tasks_ai.reply.delegate_placeholder": "可选：填写同事姓名或团队（如 Alex / 财务组）…",
        "action_tasks_ai.reply.note_label": "补充 ETA / 上下文",
        "action_tasks_ai.reply.note_placeholder": "可选：补充预计完成时间、拍板意见或交接重点…",
        "action_tasks_ai.reply.regenerate": "重新生成",
        "action_tasks_ai.reply.generating": "正在生成跨语言回复与母语回译核验…",
        "action_tasks_ai.reply.target_card_title": "目标语回复正文（%@）",
        "action_tasks_ai.reply.back_translation_title": "母语回译核验",
        "action_tasks_ai.reply.subject_prefix": "主题:",
        "action_tasks_ai.reply.glossary_applied": "已锁 %lld 条术语",
        "action_tasks_ai.reply.copy_draft": "复制回复",
        "action_tasks_ai.reply.toast_copied": "已复制跨语言回复草稿",
        "action_tasks_ai.reply.open_compose": "填入写信回复",
        "action_tasks_ai.reply.copy_fallback_notice": "原邮件上下文已切换，已自动复制回复正文",

        // Fact Guard & Markdown
        "action_tasks_ai.fact.warning_missing": "输出中可能遗漏关键事实：%@",
        "action_tasks_ai.fact.all_clean": "关键日期、金额与编号已完整保留。",
        "action_tasks_ai.markdown.header": "## 双语行动任务简报 — %@",
        "action_tasks_ai.markdown.summary": "**核心摘要：** %@",
        "action_tasks_ai.markdown.owner_section": "### %@",
    ]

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
