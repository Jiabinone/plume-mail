import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the AI Duplicate Cleaner Bilingual Safety Auditor Studio (`dup_ai.*`).
public enum DuplicateCleanerAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry & Header
        "dup_ai.entry.pill": "AI Safety Audit",
        "dup_ai.entry.pill_hide": "Hide AI Audit",
        "dup_ai.entry.pill_help": "Run AI semantic & bilingual safety audit before purging duplicate emails",
        "dup_ai.entry.summary_strip": "%lld safe to purge (%@) · %lld held for review",

        // Verdicts
        "dup_ai.verdict.safe_to_purge": "Safe to Purge",
        "dup_ai.verdict.safe_to_purge.short": "Safe",
        "dup_ai.verdict.review_divergence": "Review Divergence",
        "dup_ai.verdict.review_divergence.short": "Review",
        "dup_ai.verdict.bilingual_or_context_keep": "Bilingual / Context Keep",
        "dup_ai.verdict.bilingual_or_context_keep.short": "Context",
        "dup_ai.verdict.legal_or_starred_hold": "Legal / Starred Hold",
        "dup_ai.verdict.legal_or_starred_hold.short": "Hold",

        // Filters & Studio Tabs
        "dup_ai.filter.all": "All",
        "dup_ai.filter.safe_to_purge": "Safe to Purge",
        "dup_ai.filter.review": "Review",
        "dup_ai.filter.hold": "Hold",
        "dup_ai.studio.tab.group_comparison": "Group Comparison",
        "dup_ai.studio.tab.bilingual_brief": "7-Language Audit Brief",

        // Divergence Flags
        "dup_ai.flag.cross_account": "Cross-Account",
        "dup_ai.flag.cross_folder": "Cross-Folder",
        "dup_ai.flag.starred_redundant": "Starred Copy",
        "dup_ai.flag.unread_redundant": "Unread Copy",
        "dup_ai.flag.size_delta": "Size Delta",
        "dup_ai.flag.high_value_keyword": "Financial / Legal",
        "dup_ai.flag.foreign_or_mixed_language": "Foreign / Bilingual",
        "dup_ai.flag.identical_mirror": "Exact Mirror",

        // Drawer
        "dup_ai.drawer.title": "AI Duplicate Safety Auditor",
        "dup_ai.drawer.badge_cached": "6h Cached",
        "dup_ai.drawer.badge_demo": "Demo Fixture",
        "dup_ai.drawer.badge_live": "Live AI",
        "dup_ai.drawer.badge_local": "Local Pre-Audit",
        "dup_ai.drawer.loading": "Auditing duplicate groups, byte deltas, and foreign subjects…",
        "dup_ai.drawer.empty": "Scan duplicates or click Re-Audit to inspect semantic safety verdicts.",
        "dup_ai.drawer.ai_off_title": "Running deterministic local safety pre-audit",
        "dup_ai.drawer.ai_off_desc": "Enable AI in Settings for live multilingual subject translation and semantic nuance checks.",
        "dup_ai.drawer.open_settings": "AI Settings",
        "dup_ai.drawer.refresh": "Re-Audit",
        "dup_ai.drawer.collapse_help": "Collapse AI audit drawer",
        "dup_ai.drawer.pill_safe": "%lld Safe (%@)",
        "dup_ai.drawer.pill_review": "%lld Review",
        "dup_ai.drawer.pill_hold": "%lld Held",
        "dup_ai.drawer.fact_ok": "Fact Guard: %lld/%lld groups · %@",
        "dup_ai.drawer.fact_warn": "Fact Guard adjusted %lld discrepancy",
        "dup_ai.drawer.flagged_preview_title": "Flagged & Translated Highlights",
        "dup_ai.drawer.translated_prefix": "Translated:",
        "dup_ai.drawer.cta_clean_safe": "Clean Safe Only (%lld · %@)",
        "dup_ai.drawer.cta_no_safe": "No Safe Groups",
        "dup_ai.drawer.cta_open_studio": "Open Audit Studio",

        // Confirmation
        "dup_ai.confirm.safe_title": "Purge AI-Verified Safe Duplicates Only?",
        "dup_ai.confirm.safe_message": "This will remove %lld redundant copies (%@) verified as safe mirrors, while automatically skipping all Review and Held groups.",
        "dup_ai.confirm.safe_action": "Clean Safe Groups",
        "dup_ai.confirm.selected_title": "Clean Selected Safe Duplicate Groups?",
        "dup_ai.confirm.selected_message": "This will remove %lld redundant copies (%@) across your selected groups.",

        // Studio Sheet
        "dup_ai.studio.title": "AI Duplicate Cleaner Bilingual Safety Studio",
        "dup_ai.studio.subtitle": "Semantic duplicate verification, glossary-locked subject translation, and multi-language audit export",
        "dup_ai.studio.close": "Done",
        "dup_ai.studio.refresh_ai": "Re-Audit",
        "dup_ai.studio.ai_off_banner": "AI is currently disabled; showing deterministic safety analysis and built-in translations.",
        "dup_ai.studio.kpi_safe_reclaim": "Selected Safe Reclaim",
        "dup_ai.studio.kpi_protected_hold": "Protected / Held",
        "dup_ai.studio.kpi_bilingual": "Bilingual Subjects",
        "dup_ai.studio.kpi_fact_guard": "Fact Guard",
        "dup_ai.studio.kpi_fact_verified": "Verified (%lld groups)",
        "dup_ai.studio.keep_column": "Keep (Canonical Copy)",
        "dup_ai.studio.redundant_column": "Redundant (Candidate %lld)",
        "dup_ai.studio.size_identical": "Exact byte match",
        "dup_ai.studio.size_delta_fmt": "Size Δ %@",
        "dup_ai.studio.status_starred": "Starred",
        "dup_ai.studio.status_unread": "Unread",
        "dup_ai.studio.status_read": "Read",
        "dup_ai.studio.include_in_safe_purge": "Include in Safe Purge",
        "dup_ai.studio.clean_this_group": "Clean Group",
        "dup_ai.studio.select_all_safe": "Select Safe Only",
        "dup_ai.studio.clear_selection": "Clear Selection",
        "dup_ai.studio.clean_selected_cta": "Clean Selected (%lld · %@)",
        "dup_ai.studio.empty_filter": "No duplicate groups match this safety filter.",
        "dup_ai.studio.empty_groups": "No duplicate email groups are currently available to audit.",

        // Bilingual Brief & Export Tab
        "dup_ai.brief.language_label": "Report Language",
        "dup_ai.brief.glossary_badge": "%lld Glossary Terms",
        "dup_ai.brief.translate_ai": "Refine in Target Language",
        "dup_ai.brief.translating": "Translating audit brief…",
        "dup_ai.brief.copy_markdown": "Copy Markdown",
        "dup_ai.brief.copied_markdown": "Copied",
        "dup_ai.brief.toast_copied": "Copied bilingual cleanup audit Markdown to clipboard",
        "dup_ai.brief.toast_cleaned": "Cleaned %lld verified safe copies (%@)",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry & Header
        "dup_ai.entry.pill": "AI 安全审计",
        "dup_ai.entry.pill_hide": "收起 AI 审计",
        "dup_ai.entry.pill_help": "在删除重复邮件前运行 AI 语义差异与双语安全审计",
        "dup_ai.entry.summary_strip": "%lld 组安全可删（%@）· %lld 组需复核或暂缓",

        // Verdicts
        "dup_ai.verdict.safe_to_purge": "安全可删",
        "dup_ai.verdict.safe_to_purge.short": "安全",
        "dup_ai.verdict.review_divergence": "存在差异需复核",
        "dup_ai.verdict.review_divergence.short": "复核",
        "dup_ai.verdict.bilingual_or_context_keep": "跨语种/上下文保留",
        "dup_ai.verdict.bilingual_or_context_keep.short": "保留",
        "dup_ai.verdict.legal_or_starred_hold": "重要/星标暂缓",
        "dup_ai.verdict.legal_or_starred_hold.short": "暂缓",

        // Filters & Studio Tabs
        "dup_ai.filter.all": "全部",
        "dup_ai.filter.safe_to_purge": "安全可删",
        "dup_ai.filter.review": "需复核",
        "dup_ai.filter.hold": "重要暂缓",
        "dup_ai.studio.tab.group_comparison": "逐组双语对比",
        "dup_ai.studio.tab.bilingual_brief": "7 语种审计简报",

        // Divergence Flags
        "dup_ai.flag.cross_account": "跨账户",
        "dup_ai.flag.cross_folder": "跨文件夹",
        "dup_ai.flag.starred_redundant": "含星标副本",
        "dup_ai.flag.unread_redundant": "含未读副本",
        "dup_ai.flag.size_delta": "大小差异",
        "dup_ai.flag.high_value_keyword": "财务/合同词",
        "dup_ai.flag.foreign_or_mixed_language": "外语/双语",
        "dup_ai.flag.identical_mirror": "完全镜像",

        // Drawer
        "dup_ai.drawer.title": "AI 重复邮件语义与安全审计官",
        "dup_ai.drawer.badge_cached": "6h 缓存",
        "dup_ai.drawer.badge_demo": "演示模式",
        "dup_ai.drawer.badge_live": "实时 AI",
        "dup_ai.drawer.badge_local": "本地预审",
        "dup_ai.drawer.loading": "正在审计重复组字节差异、星标保护与外语主题…",
        "dup_ai.drawer.empty": "扫描重复邮件或点击“重新审计”以查看逐组安全判定。",
        "dup_ai.drawer.ai_off_title": "当前以本地确定性安全预审模式运行",
        "dup_ai.drawer.ai_off_desc": "在设置中启用 AI 后，可对非母语邮件主题进行术语锁定实时翻译与语义复核。",
        "dup_ai.drawer.open_settings": "AI 设置",
        "dup_ai.drawer.refresh": "重新审计",
        "dup_ai.drawer.collapse_help": "收起 AI 安全审计抽屉",
        "dup_ai.drawer.pill_safe": "%lld 组安全 (%@)",
        "dup_ai.drawer.pill_review": "%lld 组复核",
        "dup_ai.drawer.pill_hold": "%lld 组暂缓",
        "dup_ai.drawer.fact_ok": "事实守卫：%lld/%lld 组 · %@",
        "dup_ai.drawer.fact_warn": "事实守卫已修正 %lld 处偏差",
        "dup_ai.drawer.flagged_preview_title": "重点风险与外语主题对照",
        "dup_ai.drawer.translated_prefix": "译文：",
        "dup_ai.drawer.cta_clean_safe": "仅清理安全组 (%lld · %@)",
        "dup_ai.drawer.cta_no_safe": "暂无安全可删组",
        "dup_ai.drawer.cta_open_studio": "打开审计工作室",

        // Confirmation
        "dup_ai.confirm.safe_title": "确认仅清理 AI 认证的安全重复组？",
        "dup_ai.confirm.safe_message": "将移除 %lld 份经核验为完全镜像的安全冗余副本（共 %@），并自动跳过所有需复核与重要暂缓邮件组。",
        "dup_ai.confirm.safe_action": "清理安全组",
        "dup_ai.confirm.selected_title": "确认清理已选安全重复组？",
        "dup_ai.confirm.selected_message": "将移除当前已勾选组中的 %lld 份冗余副本（共 %@）。",

        // Studio Sheet
        "dup_ai.studio.title": "重复邮件清理 AI 语义与双语安全审计工作室",
        "dup_ai.studio.subtitle": "逐组保留/待删副本语义比对、术语锁定外语主题翻译与多语种合规报告导出",
        "dup_ai.studio.close": "完成",
        "dup_ai.studio.refresh_ai": "重新审计",
        "dup_ai.studio.ai_off_banner": "当前未开启远端 AI，以下展示本地确定性安全评估与内置双语对照。",
        "dup_ai.studio.kpi_safe_reclaim": "已选安全可回收",
        "dup_ai.studio.kpi_protected_hold": "暂缓保护空间",
        "dup_ai.studio.kpi_bilingual": "跨语种主题",
        "dup_ai.studio.kpi_fact_guard": "事实守卫",
        "dup_ai.studio.kpi_fact_verified": "已核验（%lld 组）",
        "dup_ai.studio.keep_column": "保留主副本 (Keep)",
        "dup_ai.studio.redundant_column": "待删候选副本 %lld",
        "dup_ai.studio.size_identical": "字节完全一致",
        "dup_ai.studio.size_delta_fmt": "体积差 %@",
        "dup_ai.studio.status_starred": "已星标",
        "dup_ai.studio.status_unread": "未读",
        "dup_ai.studio.status_read": "已读",
        "dup_ai.studio.include_in_safe_purge": "纳入安全清理",
        "dup_ai.studio.clean_this_group": "清理此组",
        "dup_ai.studio.select_all_safe": "仅全选安全组",
        "dup_ai.studio.clear_selection": "清空勾选",
        "dup_ai.studio.clean_selected_cta": "清理已选 (%lld · %@)",
        "dup_ai.studio.empty_filter": "当前筛选条件下没有匹配的重复邮件组。",
        "dup_ai.studio.empty_groups": "当前暂无可审计的重复邮件组。",

        // Bilingual Brief & Export Tab
        "dup_ai.brief.language_label": "报告语言",
        "dup_ai.brief.glossary_badge": "已锁定 %lld 条术语",
        "dup_ai.brief.translate_ai": "用目标语言精修简报",
        "dup_ai.brief.translating": "正在生成目标语种审计简报…",
        "dup_ai.brief.copy_markdown": "复制 Markdown",
        "dup_ai.brief.copied_markdown": "已复制",
        "dup_ai.brief.toast_copied": "已复制双语清理审计 Markdown 报告",
        "dup_ai.brief.toast_cleaned": "已安全清理 %lld 份认证冗余副本（%@）",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: arguments)
    }
}
