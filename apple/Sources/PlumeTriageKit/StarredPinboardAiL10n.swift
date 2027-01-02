import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// Starred Pinboard AI Bilingual Action Review & Resolution Studio (100% key parity enforced).
public enum StarredPinboardAiL10n: Sendable {
    public static func resolvedLocaleCode(from raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en_US")
        return String(format: string(key, localeCode: localeCode), locale: locale, arguments: args)
    }

    public static let enTable: [String: String] = [
        "starred.ai.bar.title": "Starred Pinboard",
        "starred.ai.bar.total": "%lld starred",
        "starred.ai.bar.foreign": "%lld foreign",
        "starred.ai.bar.stale": "%lld >14d",
        "starred.ai.bar.compact_metrics": "%lld ★ · %lld foreign",
        "starred.ai.bar.cta": "AI Bilingual Review",
        "starred.ai.bar.cta_short": "AI Review",
        "starred.ai.bar.cta_help": "Review starred emails across languages, triage open actions, and batch unstar resolved items",

        "starred.ai.studio.title": "Starred Pinboard AI Bilingual Studio",
        "starred.ai.studio.subtitle": "%lld starred · %lld foreign-language · %lld >14d stale",
        "starred.ai.studio.target_language": "Output Language",
        "starred.ai.studio.refresh": "Re-analyze",
        "starred.ai.studio.refresh_help": "Bypass cache and run a fresh bilingual pinboard review",
        "starred.ai.studio.close": "Close",

        "starred.ai.focus.action_triage": "Action Triage",
        "starred.ai.focus.executive_digest": "Executive Digest",
        "starred.ai.focus.stale_cleanup": "Stale Cleanup",

        "starred.ai.bucket.all": "All",
        "starred.ai.bucket.action_needed": "Action Needed",
        "starred.ai.bucket.action_needed.desc": "Requires your reply, decision, or concrete deliverable",
        "starred.ai.bucket.awaiting_reply": "Awaiting Reply",
        "starred.ai.bucket.awaiting_reply.desc": "Waiting on counterparty confirmation or external update",
        "starred.ai.bucket.reference_vault": "Reference Vault",
        "starred.ai.bucket.reference_vault.desc": "Durable record, contract, or guide worth keeping starred",
        "starred.ai.bucket.resolved_unstar": "Resolved · Unstar",
        "starred.ai.bucket.resolved_unstar.desc": "Completed or superseded — safe to unstar and clear clutter",

        "starred.ai.staleness.fresh": "Recent",
        "starred.ai.staleness.aging": "4–14d",
        "starred.ai.staleness.stale_over_14d": ">14d Stale",

        "starred.ai.badge.demo": "Demo Preview",
        "starred.ai.badge.cached": "Cached",
        "starred.ai.badge.live": "AI Live · %lldms",
        "starred.ai.badge.capped_note": "Showing top %lld starred items",

        "starred.ai.card.original_subject": "Original: %@",
        "starred.ai.card.next_step": "Next Step",
        "starred.ai.card.age_days": "%lldd ago",
        "starred.ai.card.today": "Today",
        "starred.ai.card.unstar_select": "Select to unstar",
        "starred.ai.card.unstar_selected": "Marked for unstar",
        "starred.ai.card.jump": "Jump to Email",
        "starred.ai.card.reply_draft": "Draft %@ Follow-Up",

        "starred.ai.selection.select_all_resolved": "Select All Resolved (%lld)",
        "starred.ai.selection.clear": "Clear Selection",

        "starred.ai.action.batch_unstar": "Batch Unstar (%lld)",
        "starred.ai.action.copy_digest": "Copy Bilingual Digest",
        "starred.ai.action.open_settings": "Open AI Settings",
        "starred.ai.action.retry": "Retry",
        "starred.ai.action.show_all": "Show All Items",

        "starred.ai.loading.title": "Analyzing starred pinboard across languages…",
        "starred.ai.loading.subtitle": "Hydrating starred threads, translating key commitments, and detecting resolved items to unstar",
        "starred.ai.disabled.title": "AI Assistant is currently disabled",
        "starred.ai.disabled.subtitle": "Enable AI in Settings → AI to generate live cross-language pinboard reviews and bilingual follow-up seeds.",
        "starred.ai.error.generic": "Unable to complete starred pinboard review: %@",
        "starred.ai.error.parse": "AI returned an unexpected format. Retry to regenerate the review.",
        "starred.ai.empty_bucket.title": "No starred emails in this bucket",
        "starred.ai.empty_bucket.subtitle": "Switch back to All to inspect other starred categories.",

        "starred.ai.toast.copied": "Bilingual Markdown digest copied",
        "starred.ai.toast.unstarred": "Unstarred %lld resolved items",
        "starred.ai.toast.all_cleared": "All selected resolved items unstarred",

        "starred.ai.digest.header": "Starred Pinboard AI Bilingual Review",
        "starred.ai.digest.language": "Target Language",
        "starred.ai.digest.focus": "Focus",
        "starred.ai.digest.summary": "Executive Summary",
    ]

    public static let zhHansTable: [String: String] = [
        "starred.ai.bar.title": "星标看板",
        "starred.ai.bar.total": "%lld 封星标",
        "starred.ai.bar.foreign": "%lld 封外语",
        "starred.ai.bar.stale": "%lld 封超 14 天",
        "starred.ai.bar.compact_metrics": "%lld ★ · %lld 外语",
        "starred.ai.bar.cta": "AI 跨语种复盘",
        "starred.ai.bar.cta_short": "AI 复盘",
        "starred.ai.bar.cta_help": "跨语种梳理星标邮件待办、翻译核心摘要并批量清理已完结星标",

        "starred.ai.studio.title": "星标邮件 AI 跨语种复盘工作室",
        "starred.ai.studio.subtitle": "共 %lld 封星标 · %lld 封外语邮件 · %lld 封超过 14 天",
        "starred.ai.studio.target_language": "输出语言",
        "starred.ai.studio.refresh": "重新分析",
        "starred.ai.studio.refresh_help": "跳过缓存，重新调用 AI 梳理星标看板",
        "starred.ai.studio.close": "关闭",

        "starred.ai.focus.action_triage": "待办清零",
        "starred.ai.focus.executive_digest": "高层摘要",
        "starred.ai.focus.stale_cleanup": "陈旧清理",

        "starred.ai.bucket.all": "全部",
        "starred.ai.bucket.action_needed": "需我处理",
        "starred.ai.bucket.action_needed.desc": "需要回复、审批或推进交付的星标承诺",
        "starred.ai.bucket.awaiting_reply": "等待对方",
        "starred.ai.bucket.awaiting_reply.desc": "正在等待外部回复或进一步确认",
        "starred.ai.bucket.reference_vault": "长期留存",
        "starred.ai.bucket.reference_vault.desc": "有长期查阅价值的合同、凭据或资料",
        "starred.ai.bucket.resolved_unstar": "已完结 · 可取消星标",
        "starred.ai.bucket.resolved_unstar.desc": "已完成或已过期，可安全取消星标减少堆积",

        "starred.ai.staleness.fresh": "近期",
        "starred.ai.staleness.aging": "4–14 天",
        "starred.ai.staleness.stale_over_14d": "超 14 天",

        "starred.ai.badge.demo": "演示预览",
        "starred.ai.badge.cached": "已缓存",
        "starred.ai.badge.live": "AI 实时 · %lldms",
        "starred.ai.badge.capped_note": "已分析前 %lld 封星标邮件",

        "starred.ai.card.original_subject": "原主题：%@",
        "starred.ai.card.next_step": "下一步",
        "starred.ai.card.age_days": "%lld 天前",
        "starred.ai.card.today": "今天",
        "starred.ai.card.unstar_select": "勾选以取消星标",
        "starred.ai.card.unstar_selected": "已选为取消星标",
        "starred.ai.card.jump": "定位原邮件",
        "starred.ai.card.reply_draft": "起草 %@ 跟进",

        "starred.ai.selection.select_all_resolved": "全选已完结 (%lld)",
        "starred.ai.selection.clear": "清空勾选",

        "starred.ai.action.batch_unstar": "批量取消星标 (%lld)",
        "starred.ai.action.copy_digest": "复制双语复盘纪要",
        "starred.ai.action.open_settings": "打开 AI 设置",
        "starred.ai.action.retry": "重试",
        "starred.ai.action.show_all": "查看全部",

        "starred.ai.loading.title": "正在跨语种复盘星标邮件看板…",
        "starred.ai.loading.subtitle": "正在读取星标正文、提炼双语要点并识别可取消星标的已完结项",
        "starred.ai.disabled.title": "AI 助手当前未启用",
        "starred.ai.disabled.subtitle": "前往「设置 → AI」启用后，即可实时跨语种复盘星标邮件并生成跟进草稿。",
        "starred.ai.error.generic": "星标邮件 AI 复盘失败：%@",
        "starred.ai.error.parse": "AI 返回格式异常，请点击重试重新生成复盘结果。",
        "starred.ai.empty_bucket.title": "该分类下暂无星标邮件",
        "starred.ai.empty_bucket.subtitle": "切换回「全部」可查看其他星标分类。",

        "starred.ai.toast.copied": "已复制双语 Markdown 复盘纪要",
        "starred.ai.toast.unstarred": "已批量取消 %lld 封已完结星标",
        "starred.ai.toast.all_cleared": "已清零全部勾选的已完结星标",

        "starred.ai.digest.header": "星标邮件 AI 跨语种复盘纪要",
        "starred.ai.digest.language": "目标语言",
        "starred.ai.digest.focus": "复盘视角",
        "starred.ai.digest.summary": "总览摘要",
    ]
}
