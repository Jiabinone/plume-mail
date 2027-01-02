import Foundation

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Search History AI Bilingual Query Strategist, Zero-Hit Rewriter & Smart View Studio.
public enum SearchHistoryAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header toggle & badges
        "search_ai.header.toggle": "AI Strategist",
        "search_ai.header.toggle_help": "Toggle AI Bilingual Query Strategist & Zero-Hit Doctor",
        "search_ai.badge.live": "Live AI",
        "search_ai.badge.demo": "Demo",
        "search_ai.badge.local": "Local",
        "search_ai.badge.cached": "Cached",
        "search_ai.badge.glossary": "Glossary %lld",

        // Target languages
        "search_ai.lang.en": "English (EN)",
        "search_ai.lang.zh-Hans": "Chinese (ZH)",
        "search_ai.lang.ja": "Japanese (JA)",
        "search_ai.lang.de": "German (DE)",
        "search_ai.lang.fr": "French (FR)",
        "search_ai.lang.ko": "Korean (KO)",
        "search_ai.lang.es": "Spanish (ES)",

        // Drawer inside SearchHistoryPopoverView
        "search_ai.drawer.title": "AI Query Strategist",
        "search_ai.drawer.loading": "Synthesizing bilingual queries…",
        "search_ai.drawer.refresh": "Refresh AI analysis",
        "search_ai.drawer.collapse": "Hide AI drawer",
        "search_ai.drawer.zero_hit_banner": "Zero hits for \"%@\" — rescue queries ready",
        "search_ai.drawer.narrow_hit_banner": "\"%@\" — only %lld hits, expand recall",
        "search_ai.drawer.rescue_pill": "Diagnose",
        "search_ai.drawer.suggestions_label": "Instant Bilingual Rewrites",
        "search_ai.drawer.apply_help": "Apply query to inbox search",
        "search_ai.drawer.open_studio": "Open AI Query Studio",
        "search_ai.drawer.empty": "Run a search or pick a history item to generate bilingual rewrites.",
        "search_ai.drawer.ai_off_hint": "AI is off — showing deterministic bilingual expansion. Enable AI in Settings for live Responses API.",

        // Studio Sheet Header & Controls
        "search_ai.studio.title": "AI Bilingual Query Strategist Studio",
        "search_ai.studio.subtitle": "Cross-language query rewrites, zero-hit diagnostics, and Smart View memory clusters",
        "search_ai.studio.close": "Done",
        "search_ai.studio.focus_label": "Focus Query",
        "search_ai.studio.focus_active": "Active: %@",
        "search_ai.studio.focus_empty": "(All Inbox / Recent Memory)",
        "search_ai.studio.target_label": "Target Language",
        "search_ai.studio.refresh": "Refresh",
        "search_ai.studio.loading": "Running AI bilingual query strategy…",
        "search_ai.studio.open_ai_settings": "AI Settings…",
        "search_ai.studio.footer_live": "Powered by Plume Responses API + active glossary",
        "search_ai.studio.footer_demo": "Demo mode: deterministic 7-language strategist & Smart View synthesizer",
        "search_ai.studio.footer_local": "Local mode: enable AI in Settings for live semantic query expansion",

        // Tabs
        "search_ai.tab.rewrites": "Bilingual Rewrites",
        "search_ai.tab.zero_hit": "Zero-Hit Doctor",
        "search_ai.tab.clusters": "Topic Memory & Smart Views",

        // Tab 1: Rewrites
        "search_ai.rewrites.section_title": "Ranked Bilingual & Operator Rewrites",
        "search_ai.rewrites.empty": "No rewrites available yet. Pick a recent search or type keywords to analyze.",
        "search_ai.rewrites.run_search": "Run Search",
        "search_ai.rewrites.copy_query": "Copy Query",
        "search_ai.rewrites.operators_prefix": "Operators",

        // Tab 2: Zero-Hit Doctor
        "search_ai.zero_hit.status_zero": "0 hits for active query",
        "search_ai.zero_hit.status_narrow": "%lld hits (narrow recall)",
        "search_ai.zero_hit.status_healthy": "%lld hits (proactive recall guard)",
        "search_ai.zero_hit.causes_title": "Diagnosed Bottlenecks",
        "search_ai.zero_hit.recovery_title": "Ranked Recovery Queries",
        "search_ai.zero_hit.try_query": "Try Query",
        "search_ai.zero_hit.empty": "Enter or select a query above to diagnose zero-hit or over-constrained filters.",

        // Tab 3: Topic Memory & Smart Views
        "search_ai.clusters.section_title": "Synthesized Search Memory Clusters",
        "search_ai.clusters.empty": "Search history is empty. Run a few searches to synthesize Smart View clusters.",
        "search_ai.clusters.sources_label": "Clustered History",
        "search_ai.clusters.combined_label": "Combined Bilingual Query",
        "search_ai.clusters.smart_view_label": "Smart View Preset: %@",
        "search_ai.clusters.run_cluster": "Run Cluster",
        "search_ai.clusters.save_view": "Save Smart View",
        "search_ai.clusters.saved_view": "Saved",
        "search_ai.clusters.copy_ask": "Copy Ask-Inbox Prompt",

        // Toasts & Errors
        "search_ai.toast.copied_query": "Copied search query",
        "search_ai.toast.copied_ask": "Copied Ask My Inbox prompt",
        "search_ai.toast.saved_view": "Saved Smart View \"%@\"",
        "search_ai.error.save_view": "Failed to save Smart View: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Header toggle & badges
        "search_ai.header.toggle": "AI 策略官",
        "search_ai.header.toggle_help": "展开/收起 AI 双语搜索策略官与零命中诊断",
        "search_ai.badge.live": "实时 AI",
        "search_ai.badge.demo": "演示",
        "search_ai.badge.local": "本地",
        "search_ai.badge.cached": "已缓存",
        "search_ai.badge.glossary": "术语表 %lld",

        // Target languages
        "search_ai.lang.en": "英语 (EN)",
        "search_ai.lang.zh-Hans": "简体中文 (ZH)",
        "search_ai.lang.ja": "日语 (JA)",
        "search_ai.lang.de": "德语 (DE)",
        "search_ai.lang.fr": "法语 (FR)",
        "search_ai.lang.ko": "韩语 (KO)",
        "search_ai.lang.es": "西班牙语 (ES)",

        // Drawer inside SearchHistoryPopoverView
        "search_ai.drawer.title": "AI 查询策略官",
        "search_ai.drawer.loading": "正在生成双语改写策略…",
        "search_ai.drawer.refresh": "刷新 AI 分析",
        "search_ai.drawer.collapse": "收起 AI 抽屉",
        "search_ai.drawer.zero_hit_banner": "“%@” 当前 0 命中 — 已生成救援检索式",
        "search_ai.drawer.narrow_hit_banner": "“%@” — 仅命中 %lld 封，可一键扩召回",
        "search_ai.drawer.rescue_pill": "诊断救援",
        "search_ai.drawer.suggestions_label": "即时双语改写建议",
        "search_ai.drawer.apply_help": "应用该搜索式到收件箱",
        "search_ai.drawer.open_studio": "打开 AI 查询工作室",
        "search_ai.drawer.empty": "输入搜索词或选择历史记录即可生成双语改写建议。",
        "search_ai.drawer.ai_off_hint": "AI 未启用 — 当前使用本地双语词库推演；可在设置中开启实时 AI。",

        // Studio Sheet Header & Controls
        "search_ai.studio.title": "搜索历史 AI 双语策略工作室",
        "search_ai.studio.subtitle": "跨语种查询改写、零命中诊断修复与一键智能视图沉淀",
        "search_ai.studio.close": "完成",
        "search_ai.studio.focus_label": "聚焦查询",
        "search_ai.studio.focus_active": "当前：%@",
        "search_ai.studio.focus_empty": "（全部历史记忆模式）",
        "search_ai.studio.target_label": "目标语种",
        "search_ai.studio.refresh": "重新分析",
        "search_ai.studio.loading": "正在推演双语搜索策略…",
        "search_ai.studio.open_ai_settings": "AI 设置…",
        "search_ai.studio.footer_live": "由 Plume Responses API 与活动术语表实时驱动",
        "search_ai.studio.footer_demo": "演示模式：确定性 7 语种策略推演与智能视图聚类引擎",
        "search_ai.studio.footer_local": "本地模式：在设置中启用 AI 后可获得实时语义级跨语种扩展",

        // Tabs
        "search_ai.tab.rewrites": "双语改写",
        "search_ai.tab.zero_hit": "零命中诊断",
        "search_ai.tab.clusters": "记忆聚类与视图",

        // Tab 1: Rewrites
        "search_ai.rewrites.section_title": "推荐双语与运算符改写",
        "search_ai.rewrites.empty": "暂无可改写的查询，请在上方选择历史记录或输入关键词。",
        "search_ai.rewrites.run_search": "立即搜索",
        "search_ai.rewrites.copy_query": "复制检索式",
        "search_ai.rewrites.operators_prefix": "运算符",

        // Tab 2: Zero-Hit Doctor
        "search_ai.zero_hit.status_zero": "当前检索式命中 0 封邮件",
        "search_ai.zero_hit.status_narrow": "仅命中 %lld 封（召回偏窄）",
        "search_ai.zero_hit.status_healthy": "当前命中 %lld 封（主动防漏检巡检）",
        "search_ai.zero_hit.causes_title": "诊断瓶颈",
        "search_ai.zero_hit.recovery_title": "分级救援检索式",
        "search_ai.zero_hit.try_query": "尝试检索",
        "search_ai.zero_hit.empty": "请在上方输入或选择一个查询以进行零命中与过严条件诊断。",

        // Tab 3: Topic Memory & Smart Views
        "search_ai.clusters.section_title": "搜索历史主题聚类",
        "search_ai.clusters.empty": "搜索历史为空，先执行几次搜索即可自动聚合为智能视图。",
        "search_ai.clusters.sources_label": "关联历史记录",
        "search_ai.clusters.combined_label": "融合双语检索式",
        "search_ai.clusters.smart_view_label": "智能视图预设：%@",
        "search_ai.clusters.run_cluster": "运行聚类检索",
        "search_ai.clusters.save_view": "存为智能视图",
        "search_ai.clusters.saved_view": "已保存",
        "search_ai.clusters.copy_ask": "复制 Ask-Inbox 提问",

        // Toasts & Errors
        "search_ai.toast.copied_query": "已复制搜索表达式",
        "search_ai.toast.copied_ask": "已复制 Ask My Inbox 提问词",
        "search_ai.toast.saved_view": "已保存智能视图“%@”",
        "search_ai.error.save_view": "保存智能视图失败：%@",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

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
