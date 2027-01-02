import Foundation

/// Symmetrical EN / ZH-Hans localization dictionary for the
/// AI Bilingual Spotlight Semantic Enrichment & Recall Studio.
public enum SpotlightAiBilingualL10n {
    public static let en: [String: String] = [
        "spotlight_ai.pack.zh_en": "Chinese ↔ English (中英双语)",
        "spotlight_ai.pack.zh_en_ja": "Chinese ↔ English ↔ Japanese",
        "spotlight_ai.pack.en_de_fr": "English ↔ German / French",
        "spotlight_ai.pack.en_es_ko": "English ↔ Spanish / Korean",

        "spotlight_ai.strip.title": "AI Bilingual Semantic Index",
        "spotlight_ai.strip.subtitle": "Enrich Spotlight with cross-language aliases & keywords so ⌘Space finds English, Chinese & CJK mail in one query.",
        "spotlight_ai.strip.enriched_count": "%lld / %lld Enriched",
        "spotlight_ai.strip.not_enriched": "Not Enriched",
        "spotlight_ai.strip.privacy_badge": "Privacy-Safe",
        "spotlight_ai.strip.open_studio": "Bilingual Studio",

        "spotlight_ai.studio.title": "AI Bilingual Spotlight Studio",
        "spotlight_ai.studio.subtitle": "Cross-language semantic keyword enrichment & CoreSpotlight recall lab",
        "spotlight_ai.studio.close": "Close",
        "spotlight_ai.studio.language_pack": "Language Pack",
        "spotlight_ai.studio.privacy_on": "Privacy Guard ON · Subject & Sender Only",
        "spotlight_ai.studio.privacy_off": "Full Context · Subject + Snippet",
        "spotlight_ai.studio.tab.entries": "Bilingual Index Entries",
        "spotlight_ai.studio.tab.recall": "Cross-Language Recall Lab",
        "spotlight_ai.studio.ai_disabled_banner": "AI provider is off in Settings; local deterministic multilingual enrichment remains active.",
        "spotlight_ai.studio.open_ai_settings": "AI Settings",
        "spotlight_ai.studio.demo_banner": "Demo Mode: enrichments and simulated Spotlight records stay strictly in memory.",

        "spotlight_ai.action.run_ai": "Run AI Enrichment",
        "spotlight_ai.action.running_ai": "Enriching…",
        "spotlight_ai.action.rerun_ai": "Re-run AI",
        "spotlight_ai.action.apply": "Apply to Spotlight",
        "spotlight_ai.action.applying": "Applying…",
        "spotlight_ai.action.clear": "Clear",
        "spotlight_ai.action.preview_fallback": "Generate Local Preview",

        "spotlight_ai.entries.filter_placeholder": "Filter by subject, sender, or AI keyword…",
        "spotlight_ai.entries.filter_all": "All",
        "spotlight_ai.entries.filter_ai": "AI",
        "spotlight_ai.entries.filter_local": "Local",
        "spotlight_ai.entries.summary_stats": "%lld messages · %lld AI · %lld Local",
        "spotlight_ai.entries.empty_title": "No Bilingual Enrichments Yet",
        "spotlight_ai.entries.empty_subtitle": "Click Run AI Enrichment to generate cross-language keywords and title aliases for recent messages.",
        "spotlight_ai.entries.no_matches": "No entries match your current filter.",
        "spotlight_ai.entries.bilingual_title_label": "Bilingual Alias",
        "spotlight_ai.entries.keywords_label": "Cross-Language Keywords",
        "spotlight_ai.entries.add_keyword_placeholder": "Add keyword…",
        "spotlight_ai.entries.add_keyword_btn": "Add",
        "spotlight_ai.entries.snippet_redacted": "Bilingual snippet omitted — Privacy Mode (Subject & Sender Only) is active.",
        "spotlight_ai.entries.source_ai": "AI",
        "spotlight_ai.entries.source_local": "Local",
        "spotlight_ai.entries.privacy_shield": "Subject-Only",
        "spotlight_ai.entries.id_preserved": "IDs Guarded",

        "spotlight_ai.recall.search_placeholder": "Type a cross-language Spotlight query (e.g. 发票, invoice, 签证, contract)…",
        "spotlight_ai.recall.quick_probes": "Sample Bilingual Queries",
        "spotlight_ai.recall.raw_hits": "Raw CoreSpotlight",
        "spotlight_ai.recall.ai_hits": "AI Bilingual Index",
        "spotlight_ai.recall.net_gain": "Rescued by AI",
        "spotlight_ai.recall.rescued_badge": "Rescued by AI",
        "spotlight_ai.recall.direct_badge": "Direct Match",
        "spotlight_ai.recall.raw_fields_label": "Raw Fields",
        "spotlight_ai.recall.ai_keywords_label": "Matched AI Keywords",
        "spotlight_ai.recall.empty_prompt": "Enter or click a bilingual query above to compare Raw Spotlight vs. AI-Enriched recall.",
        "spotlight_ai.recall.no_hits": "No messages matched this query in either Raw or AI-Enriched Spotlight.",
        "spotlight_ai.recall.field.title": "Title",
        "spotlight_ai.recall.field.snippet": "Snippet",
        "spotlight_ai.recall.field.sender_labels": "Sender / Labels",

        "spotlight_ai.toast.ai_done": "Enriched %lld messages (%lld AI, %lld local fallback)",
        "spotlight_ai.toast.fallback_used": "AI unavailable (%@); generated %lld local bilingual entries",
        "spotlight_ai.toast.applied": "Applied %lld bilingual entries to Spotlight index",
        "spotlight_ai.toast.cleared": "Cleared AI bilingual enrichments from Spotlight",
        "spotlight_ai.toast.no_messages": "No mailbox messages available to enrich",
    ]

    public static let zhHans: [String: String] = [
        "spotlight_ai.pack.zh_en": "中文 ↔ 英文（中英双语）",
        "spotlight_ai.pack.zh_en_ja": "中文 ↔ 英文 ↔ 日文",
        "spotlight_ai.pack.en_de_fr": "英文 ↔ 德文 / 法文",
        "spotlight_ai.pack.en_es_ko": "英文 ↔ 西班牙文 / 韩文",

        "spotlight_ai.strip.title": "AI 双语语义增强索引",
        "spotlight_ai.strip.subtitle": "为 Spotlight 注入跨语种别名与关键词，用 ⌘Space 搜中文也能直接召回英文与多语种邮件。",
        "spotlight_ai.strip.enriched_count": "已增强 %lld / %lld 封",
        "spotlight_ai.strip.not_enriched": "未增强",
        "spotlight_ai.strip.privacy_badge": "隐私合规",
        "spotlight_ai.strip.open_studio": "双语增强工作室",

        "spotlight_ai.studio.title": "AI 双语 Spotlight 语义工作室",
        "spotlight_ai.studio.subtitle": "跨语种语义关键词增强与 CoreSpotlight 双语召回实验室",
        "spotlight_ai.studio.close": "关闭",
        "spotlight_ai.studio.language_pack": "双语语种包",
        "spotlight_ai.studio.privacy_on": "隐私保护已开启 · 仅限主题与发件人",
        "spotlight_ai.studio.privacy_off": "完整语义 · 主题 + 摘要",
        "spotlight_ai.studio.tab.entries": "双语索引词条",
        "spotlight_ai.studio.tab.recall": "跨语种召回实验室",
        "spotlight_ai.studio.ai_disabled_banner": "AI 服务尚未在设置中开启；本地确定性多语种语义词典仍可立即预览与增强。",
        "spotlight_ai.studio.open_ai_settings": "AI 设置",
        "spotlight_ai.studio.demo_banner": "演示模式：双语增强词条与模拟 Spotlight 索引全程隔离在内存中。",

        "spotlight_ai.action.run_ai": "运行 AI 语义增强",
        "spotlight_ai.action.running_ai": "增强中…",
        "spotlight_ai.action.rerun_ai": "重新 AI 增强",
        "spotlight_ai.action.apply": "写入 Spotlight",
        "spotlight_ai.action.applying": "写入中…",
        "spotlight_ai.action.clear": "清空",
        "spotlight_ai.action.preview_fallback": "生成本地预览",

        "spotlight_ai.entries.filter_placeholder": "按主题、发件人或 AI 关键词筛选…",
        "spotlight_ai.entries.filter_all": "全部",
        "spotlight_ai.entries.filter_ai": "AI",
        "spotlight_ai.entries.filter_local": "本地",
        "spotlight_ai.entries.summary_stats": "共 %lld 封 · AI %lld · 本地 %lld",
        "spotlight_ai.entries.empty_title": "尚未生成双语语义词条",
        "spotlight_ai.entries.empty_subtitle": "点击「运行 AI 语义增强」，为近期邮件生成跨语种关键词与双语标题别名。",
        "spotlight_ai.entries.no_matches": "没有符合当前筛选条件的词条。",
        "spotlight_ai.entries.bilingual_title_label": "双语标题别名",
        "spotlight_ai.entries.keywords_label": "跨语种检索关键词",
        "spotlight_ai.entries.add_keyword_placeholder": "新增关键词…",
        "spotlight_ai.entries.add_keyword_btn": "添加",
        "spotlight_ai.entries.snippet_redacted": "已省略双语正文摘要 — 当前开启了「仅索引主题与发件人」隐私模式。",
        "spotlight_ai.entries.source_ai": "AI",
        "spotlight_ai.entries.source_local": "本地",
        "spotlight_ai.entries.privacy_shield": "仅主题",
        "spotlight_ai.entries.id_preserved": "编号校验通过",

        "spotlight_ai.recall.search_placeholder": "输入跨语种 Spotlight 检索词（如：发票、invoice、签证、contract）…",
        "spotlight_ai.recall.quick_probes": "快捷双语测试词",
        "spotlight_ai.recall.raw_hits": "原始 CoreSpotlight",
        "spotlight_ai.recall.ai_hits": "AI 双语增强后",
        "spotlight_ai.recall.net_gain": "AI 新增召回",
        "spotlight_ai.recall.rescued_badge": "AI 跨语种捞回",
        "spotlight_ai.recall.direct_badge": "原文直接命中",
        "spotlight_ai.recall.raw_fields_label": "原始命中字段",
        "spotlight_ai.recall.ai_keywords_label": "命中 AI 跨语种词",
        "spotlight_ai.recall.empty_prompt": "在上方输入或点选双语查询词，即时对比增强前后的 Spotlight 召回率。",
        "spotlight_ai.recall.no_hits": "原始索引与 AI 增强索引均未命中该查询词。",
        "spotlight_ai.recall.field.title": "主题",
        "spotlight_ai.recall.field.snippet": "摘要",
        "spotlight_ai.recall.field.sender_labels": "发件人 / 标签",

        "spotlight_ai.toast.ai_done": "已完成 %lld 封邮件增强（AI %lld · 本地兜底 %lld）",
        "spotlight_ai.toast.fallback_used": "AI 暂不可用（%@），已生成 %lld 封本地双语词条",
        "spotlight_ai.toast.applied": "已将 %lld 封双语语义词条写入 Spotlight 索引",
        "spotlight_ai.toast.cleared": "已从 Spotlight 索引清空 AI 双语增强词条",
        "spotlight_ai.toast.no_messages": "当前邮箱暂无可增强的邮件",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
