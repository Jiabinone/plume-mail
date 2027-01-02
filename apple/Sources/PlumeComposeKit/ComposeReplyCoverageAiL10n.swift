import Foundation
import PlumeModels

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Compose Bilingual Reply-Coverage & Question-Answer Auditor Studio.
public enum ComposeReplyCoverageAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar button
        "reply_cov.toolbar.label": "Coverage",
        "reply_cov.toolbar.help": "Audit reply coverage against parent email questions and detect cross-language fact conflicts",
        "reply_cov.toolbar.accessibility": "Reply Coverage AI Auditor",
        "reply_cov.toolbar.badge_missing_fmt": "Missing %lld",
        "reply_cov.toolbar.badge_conflict_fmt": "Conflict %lld",
        "reply_cov.toolbar.badge_ready": "100%",

        // Statuses
        "reply_cov.status.covered": "Covered",
        "reply_cov.status.partial": "Partial",
        "reply_cov.status.missing": "Missing",
        "reply_cov.status.conflict": "Fact Conflict",
        "reply_cov.status.deferred": "Deferred",

        // Ask categories
        "reply_cov.category.question": "Question",
        "reply_cov.category.action_request": "Action Request",
        "reply_cov.category.deadline_or_schedule": "Deadline / Schedule",
        "reply_cov.category.pricing_or_terms": "Pricing / Terms",
        "reply_cov.category.confirmation": "Confirmation",

        // Fact mismatch kinds
        "reply_cov.mismatch_kind.date": "Date",
        "reply_cov.mismatch_kind.amount": "Amount",
        "reply_cov.mismatch_kind.quantity": "Quantity / Term",
        "reply_cov.mismatch_kind.identifier": "Reference ID",

        // Filters
        "reply_cov.filter.all": "All",
        "reply_cov.filter.gaps": "Gaps",
        "reply_cov.filter.conflicts": "Conflicts",

        // Badges
        "reply_cov.badge.live_local_fmt": "Local AI · %@",
        "reply_cov.badge.live_cloud_fmt": "Cloud AI · %@",
        "reply_cov.badge.demo": "Demo Mode",
        "reply_cov.badge.local_heuristic": "Local Check",
        "reply_cov.badge.cached": "Cached 6h",
        "reply_cov.badge.glossary_locked_fmt": "%lld glossary terms locked",
        "reply_cov.badge.glossary_none": "No glossary locks",
        "reply_cov.badge.conflicts_fmt": "%lld fact conflicts",

        // Drawer popover
        "reply_cov.drawer.title": "Reply Coverage Auditor",
        "reply_cov.drawer.reaudit": "Re-Audit",
        "reply_cov.drawer.reauditing": "Auditing…",
        "reply_cov.drawer.score_label": "Coverage",
        "reply_cov.drawer.lang_pair_fmt": "Parent %@ → Draft %@",
        "reply_cov.drawer.stats_fmt": "%lld covered · %lld gaps · %lld conflicts",
        "reply_cov.drawer.original_label": "Parent Original",
        "reply_cov.drawer.translated_label": "Your Language",
        "reply_cov.drawer.insert_answer": "Insert Answer",
        "reply_cov.drawer.mark_deferred": "Mark Deferred",
        "reply_cov.drawer.reopen_ask": "Reopen",
        "reply_cov.drawer.insert_all_missing": "Insert Missing Answers",
        "reply_cov.drawer.open_studio": "Open Full Auditor Studio",
        "reply_cov.drawer.no_items_filter": "No items match this filter.",
        "reply_cov.drawer.loading": "Auditing parent email questions against your draft…",
        "reply_cov.drawer.empty_title": "No Parent Email Context Detected",
        "reply_cov.drawer.empty_hint": "Reply to an incoming email or include a quoted thread to audit every question and detect cross-language mismatches.",
        "reply_cov.drawer.load_demo": "Load Cross-Language Demo Audit",

        // Full Studio Sheet
        "reply_cov.sheet.title": "Bilingual Reply-Coverage & Q&A Auditor Studio",
        "reply_cov.sheet.subtitle": "Verify every parent question across languages, catch numerical/date conflicts, and insert bilingual answers",
        "reply_cov.sheet.done": "Done",
        "reply_cov.sheet.checklist_title": "Parent Email Asks",
        "reply_cov.sheet.select_all_gaps": "Select Gaps",
        "reply_cov.sheet.clear_selection": "Clear",
        "reply_cov.sheet.target_lang": "Reply Language",
        "reply_cov.sheet.register": "Register",
        "reply_cov.sheet.conflict_banner_fmt": "%lld factual discrepancy detected between the parent email and your draft. Review highlighted items before sending.",
        "reply_cov.sheet.detail_title": "Ask Deep Comparison",
        "reply_cov.sheet.draft_evidence": "Current Draft Evidence",
        "reply_cov.sheet.no_draft_evidence": "Not yet addressed in your current draft.",
        "reply_cov.sheet.gap_analysis": "Gap & Auditor Note",
        "reply_cov.sheet.mismatches_title": "Detected Fact Conflicts",
        "reply_cov.sheet.parent_val_fmt": "Parent: %@",
        "reply_cov.sheet.draft_val_fmt": "Draft: %@",
        "reply_cov.sheet.select_item_hint": "Select an item on the left to inspect original quote, translation, and draft evidence.",

        // Bilingual missing-answer generator
        "reply_cov.gen.title": "Bilingual Missing-Answer Generator",
        "reply_cov.gen.selected_count_fmt": "%lld ask(s) queued",
        "reply_cov.gen.none_selected": "Select 1+ missing/partial asks on the left",
        "reply_cov.gen.generate_answer": "Draft Bilingual Answer",
        "reply_cov.gen.generate_deferral": "Draft Polite Deferral",
        "reply_cov.gen.generating": "Drafting…",
        "reply_cov.gen.target_editor_fmt": "Target Reply Snippet (%@)",
        "reply_cov.gen.back_translation_title": "Back-Translation Verification",
        "reply_cov.gen.preserved_facts": "Preserved Facts",
        "reply_cov.gen.insert_into_draft": "Insert into Draft",
        "reply_cov.gen.insert_deferral": "Insert Polite Deferral",
        "reply_cov.gen.copy_bilingual": "Copy Bilingual",
        "reply_cov.gen.copied": "Copied",
        "reply_cov.gen.inserted_feedback": "Inserted into draft",
        "reply_cov.gen.empty_prompt": "Choose one or more missing/partial asks and click Draft Bilingual Answer to generate a ready-to-insert snippet.",

        // Banners & errors
        "reply_cov.banner.privacy_title": "Cloud AI Blocked by Compose Privacy Lock",
        "reply_cov.banner.privacy_subtitle": "Disable 'Local-only AI for Compose' or switch to a local endpoint for live AI auditing; deterministic local checks remain active.",
        "reply_cov.banner.disabled_title": "AI Assistant Not Enabled",
        "reply_cov.banner.disabled_subtitle": "Enable AI in Settings for cross-language semantic auditing, or continue using local heuristic & fact checks.",
        "reply_cov.banner.open_settings": "Open AI Settings",
        "reply_cov.error.prefix_fmt": "Auditor error: %@",

        // Footer
        "reply_cov.footer.note": "Deterministic number, currency & date checks run alongside AI auditing",
        "reply_cov.footer.load_demo_draft": "Load Demo Reply into Editor",

        // Local heuristic & mismatch explanations
        "reply_cov.local.verdict_ready": "All detected parent questions appear covered with no factual conflicts.",
        "reply_cov.local.verdict_gaps_fmt": "Detected %lld gap(s) and %lld fact conflict(s) across %lld parent asks.",
        "reply_cov.local.verdict_no_asks": "No explicit questions or action requests detected in the parent email.",
        "reply_cov.local.gap_covered": "Key terms from this ask appear addressed in your draft.",
        "reply_cov.local.gap_partial": "Topic is mentioned in your draft, but specific details or commitments look incomplete.",
        "reply_cov.local.gap_missing": "No matching response found in your current draft.",
        "reply_cov.local.gap_conflict": "Your draft contains a date, amount, or reference figure that differs from the parent email.",
        "reply_cov.mismatch.date_exp": "Date mentioned in your draft differs from the date requested in the parent email.",
        "reply_cov.mismatch.amount_exp": "Currency amount in your draft does not match the parent email figure.",
        "reply_cov.mismatch.quantity_exp": "Payment term, percentage, or quantity differs from the parent email.",
        "reply_cov.mismatch.identifier_exp": "Reference or PO identifier in your draft differs from the parent email.",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar button
        "reply_cov.toolbar.label": "回信核查",
        "reply_cov.toolbar.help": "按原邮件逐条审计回信问题覆盖率，识别跨语种数字/日期冲突并一键双语补全漏答",
        "reply_cov.toolbar.accessibility": "回信覆盖率 AI 审计工作室",
        "reply_cov.toolbar.badge_missing_fmt": "漏答 %lld",
        "reply_cov.toolbar.badge_conflict_fmt": "冲突 %lld",
        "reply_cov.toolbar.badge_ready": "100%",

        // Statuses
        "reply_cov.status.covered": "已覆盖",
        "reply_cov.status.partial": "部分回复",
        "reply_cov.status.missing": "漏答",
        "reply_cov.status.conflict": "事实冲突",
        "reply_cov.status.deferred": "暂缓回复",

        // Ask categories
        "reply_cov.category.question": "明确提问",
        "reply_cov.category.action_request": "行动/交付请求",
        "reply_cov.category.deadline_or_schedule": "截止日/排期",
        "reply_cov.category.pricing_or_terms": "报价/商务条款",
        "reply_cov.category.confirmation": "事项确认",

        // Fact mismatch kinds
        "reply_cov.mismatch_kind.date": "日期",
        "reply_cov.mismatch_kind.amount": "金额",
        "reply_cov.mismatch_kind.quantity": "数量/账期",
        "reply_cov.mismatch_kind.identifier": "单号/编号",

        // Filters
        "reply_cov.filter.all": "全部",
        "reply_cov.filter.gaps": "漏答/不完整",
        "reply_cov.filter.conflicts": "事实冲突",

        // Badges
        "reply_cov.badge.live_local_fmt": "本地 AI · %@",
        "reply_cov.badge.live_cloud_fmt": "云端 AI · %@",
        "reply_cov.badge.demo": "演示模式",
        "reply_cov.badge.local_heuristic": "本地规则核查",
        "reply_cov.badge.cached": "缓存 6h",
        "reply_cov.badge.glossary_locked_fmt": "已锁定 %lld 条术语",
        "reply_cov.badge.glossary_none": "未启用术语锁定",
        "reply_cov.badge.conflicts_fmt": "%lld 处事实冲突",

        // Drawer popover
        "reply_cov.drawer.title": "回信覆盖率 AI 审计",
        "reply_cov.drawer.reaudit": "重新审计",
        "reply_cov.drawer.reauditing": "审计中…",
        "reply_cov.drawer.score_label": "覆盖率",
        "reply_cov.drawer.lang_pair_fmt": "来信 %@ → 草稿 %@",
        "reply_cov.drawer.stats_fmt": "%lld 已覆盖 · %lld 漏答 · %lld 冲突",
        "reply_cov.drawer.original_label": "来信原文",
        "reply_cov.drawer.translated_label": "中文要点",
        "reply_cov.drawer.insert_answer": "插入补全",
        "reply_cov.drawer.mark_deferred": "标记暂缓",
        "reply_cov.drawer.reopen_ask": "重新打开",
        "reply_cov.drawer.insert_all_missing": "一键补全全部漏答",
        "reply_cov.drawer.open_studio": "打开双语审计工作室",
        "reply_cov.drawer.no_items_filter": "当前筛选下没有匹配的条项。",
        "reply_cov.drawer.loading": "正在跨语种核对原邮件问题与当前草稿…",
        "reply_cov.drawer.empty_title": "未检测到原邮件上下文",
        "reply_cov.drawer.empty_hint": "回复某封来信或在正文中包含引用邮件，即可逐条核查漏答问题与跨语种数字/日期冲突。",
        "reply_cov.drawer.load_demo": "载入跨语种回信审计演示",

        // Full Studio Sheet
        "reply_cov.sheet.title": "跨语种回信覆盖率与漏答双语补全工作室",
        "reply_cov.sheet.subtitle": "逐条核验来信问题、拦截跨语种数字/日期冲突，并一键生成符合商务礼仪的双语补全段落",
        "reply_cov.sheet.done": "完成",
        "reply_cov.sheet.checklist_title": "来信问题与诉求清单",
        "reply_cov.sheet.select_all_gaps": "全选漏答",
        "reply_cov.sheet.clear_selection": "清空选择",
        "reply_cov.sheet.target_lang": "回信语种",
        "reply_cov.sheet.register": "商务语域",
        "reply_cov.sheet.conflict_banner_fmt": "检测到 %lld 处来信与草稿的事实数值/日期差异，发送前请先核对标红条目。",
        "reply_cov.sheet.detail_title": "逐项双语对照与证据核查",
        "reply_cov.sheet.draft_evidence": "当前草稿对应片段",
        "reply_cov.sheet.no_draft_evidence": "当前草稿尚未回应此项诉求。",
        "reply_cov.sheet.gap_analysis": "漏答说明与审计建议",
        "reply_cov.sheet.mismatches_title": "检测到的事实冲突",
        "reply_cov.sheet.parent_val_fmt": "来信：%@",
        "reply_cov.sheet.draft_val_fmt": "草稿：%@",
        "reply_cov.sheet.select_item_hint": "请在左侧选择一条来信诉求，查看原文、翻译对照及草稿匹配证据。",

        // Bilingual missing-answer generator
        "reply_cov.gen.title": "双语漏答补全生成器",
        "reply_cov.gen.selected_count_fmt": "已勾选 %lld 项待补全",
        "reply_cov.gen.none_selected": "请在左侧勾选 1 条以上漏答/不完整条目",
        "reply_cov.gen.generate_answer": "生成双语补全",
        "reply_cov.gen.generate_deferral": "生成礼貌暂缓说明",
        "reply_cov.gen.generating": "生成中…",
        "reply_cov.gen.target_editor_fmt": "目标语种插入段落（%@）",
        "reply_cov.gen.back_translation_title": "母语回译核验",
        "reply_cov.gen.preserved_facts": "锁定关键事实",
        "reply_cov.gen.insert_into_draft": "插入到正文草稿",
        "reply_cov.gen.insert_deferral": "插入暂缓说明",
        "reply_cov.gen.copy_bilingual": "复制双语对照",
        "reply_cov.gen.copied": "已复制",
        "reply_cov.gen.inserted_feedback": "已插入正文草稿",
        "reply_cov.gen.empty_prompt": "在左侧勾选漏答或冲突条目后，点击「生成双语补全」即可获得可直接插入正文的礼貌回复与回译核验。",

        // Banners & errors
        "reply_cov.banner.privacy_title": "云端 AI 已被写信隐私锁拦截",
        "reply_cov.banner.privacy_subtitle": "关闭「写信仅使用本地 AI」或切换本地模型端点以启用实时语义审计；本地数字/日期冲突检测仍保持运行。",
        "reply_cov.banner.disabled_title": "尚未启用 AI 助手",
        "reply_cov.banner.disabled_subtitle": "在设置中启用 AI 即可进行跨语种语义审计与双语补全，或继续使用本地规则与事实冲突核查。",
        "reply_cov.banner.open_settings": "打开 AI 设置",
        "reply_cov.error.prefix_fmt": "审计出错：%@",

        // Footer
        "reply_cov.footer.note": "本地确定性数字/货币/日期冲突检测始终与 AI 审计并行护航",
        "reply_cov.footer.load_demo_draft": "将演示回信载入编辑器",

        // Local heuristic & mismatch explanations
        "reply_cov.local.verdict_ready": "本地核查显示来信主要提问均已有对应回复，未发现数字或日期冲突。",
        "reply_cov.local.verdict_gaps_fmt": "存在 %lld 处漏答/不完整与 %lld 处事实冲突（共 %lld 项来信诉求）。",
        "reply_cov.local.verdict_no_asks": "来信正文中未检测到明确的提问或待办要求。",
        "reply_cov.local.gap_covered": "草稿中已包含与此问题高度相关的关键词与回应内容。",
        "reply_cov.local.gap_partial": "草稿提及了相关主题，但具体承诺、金额或时间节点仍可能不完整。",
        "reply_cov.local.gap_missing": "当前草稿中未找到针对此项问题的回应。",
        "reply_cov.local.gap_conflict": "草稿中的日期、金额或单号与来信原文存在差异，请核对。",
        "reply_cov.mismatch.date_exp": "草稿中的日期与来信要求的时间节点不一致。",
        "reply_cov.mismatch.amount_exp": "草稿中的货币金额与来信原文数字不符。",
        "reply_cov.mismatch.quantity_exp": "草稿中的账期、比例或数量条款与来信不一致。",
        "reply_cov.mismatch.identifier_exp": "草稿中的单号或项目编号与来信原文不一致。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: string(key, localeCode: localeCode), locale: locale, arguments: arguments)
    }
}
