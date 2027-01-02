import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// AI Knowledge Vault Bilingual Wiki Synthesizer & Frontmatter Architect Studio.
public enum KnowledgeVaultAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Toolbar Triggers
        "vault_ai.trigger.title": "AI Wiki Synthesizer",
        "vault_ai.trigger.count": "AI Wiki (%1$lld)",
        "vault_ai.trigger.help": "Synthesize bilingual wiki summaries, frontmatter tags, and [[wikilinks]] before export",
        "vault_ai.preview_mode.raw": "Raw",
        "vault_ai.preview_mode.ai_enriched": "AI Enriched",

        // Styles
        "vault_ai.style.executive_bilingual": "Executive Brief",
        "vault_ai.style.executive_bilingual.desc": "TL;DR, key decisions, action items & bilingual quotes",
        "vault_ai.style.study_digest": "Study Digest",
        "vault_ai.style.study_digest.desc": "Deep bilingual summary, takeaways & domain glossary",
        "vault_ai.style.moc_cross_synthesis": "Vault MOC",
        "vault_ai.style.moc_cross_synthesis.desc": "Cross-note themes, stakeholders & index.md synthesis",

        // Drawer Header & Badges
        "vault_ai.drawer.title": "Bilingual Wiki Synthesizer",
        "vault_ai.drawer.subtitle": "Enrich YAML frontmatter, decisions & bilingual wiki sections",
        "vault_ai.drawer.badge_demo": "Demo",
        "vault_ai.drawer.badge_cached": "Cached",
        "vault_ai.drawer.badge_local": "Local",
        "vault_ai.drawer.badge_live": "Live AI",
        "vault_ai.drawer.enriched_count": "%1$lld/%2$lld enriched",
        "vault_ai.drawer.close": "Hide AI Synthesizer",
        "vault_ai.drawer.lang_help": "Target synthesis language",

        // Drawer Controls & Actions
        "vault_ai.drawer.style_label": "Style",
        "vault_ai.drawer.yaml_toggle": "Auto-Enrich YAML Frontmatter",
        "vault_ai.drawer.yaml_help": "Safely add ai_summary, ai_language, ai_tags, ai_entities, and ai_decisions_count into YAML frontmatter",
        "vault_ai.drawer.enrich_note": "Enrich Note",
        "vault_ai.drawer.reenrich_note": "Re-Enrich Note",
        "vault_ai.drawer.enrich_moc": "Synthesize MOC",
        "vault_ai.drawer.enrich_all": "Enrich All (%1$lld)",
        "vault_ai.drawer.stop_batch": "Stop",
        "vault_ai.drawer.batch_progress": "Synthesizing %1$lld/%2$lld: %3$@",
        "vault_ai.drawer.inspect_edit": "Inspect & Edit…",
        "vault_ai.drawer.clear_note": "Clear",
        "vault_ai.drawer.ai_disabled_banner": "Cloud AI is off — using deterministic local bilingual extraction. Enable AI in Settings for full Responses API synthesis.",
        "vault_ai.drawer.open_ai_settings": "AI Settings",
        "vault_ai.drawer.pii_guarded": "PII Redacted Before AI",

        // Fact Guard Badges
        "vault_ai.guard.verified": "Facts & Links Verified",
        "vault_ai.guard.review": "%1$lld fact(s) to check",
        "vault_ai.guard.links_count": "%1$lld plume:// link(s)",

        // Inspection & Editing Modal Sheet (840x580)
        "vault_ai.preview_sheet.title": "Frontmatter Architect & Bilingual Preview",
        "vault_ai.preview_sheet.subtitle": "Inspect AI metadata, verify fact preservation, and customize tags before exporting",
        "vault_ai.preview_sheet.bilingual_title": "Bilingual Title",
        "vault_ai.preview_sheet.exec_summary": "Executive Summary (ai_summary)",
        "vault_ai.preview_sheet.bilingual_summary": "Bilingual Synthesis",
        "vault_ai.preview_sheet.tags_label": "YAML Tags (ai_tags)",
        "vault_ai.preview_sheet.add_tag_placeholder": "Add tag…",
        "vault_ai.preview_sheet.add_btn": "Add",
        "vault_ai.preview_sheet.wikilinks_label": "Entities & [[WikiLinks]] (ai_entities)",
        "vault_ai.preview_sheet.add_link_placeholder": "Add wiki entity…",
        "vault_ai.preview_sheet.decisions_label": "Key Decisions (%1$lld)",
        "vault_ai.preview_sheet.actions_label": "Action Items (%1$lld)",
        "vault_ai.preview_sheet.glossary_label": "Domain Glossary (%1$lld)",
        "vault_ai.preview_sheet.col_source": "Source",
        "vault_ai.preview_sheet.col_target": "Translation",
        "vault_ai.preview_sheet.col_note": "Context",
        "vault_ai.preview_sheet.fact_guard_title": "Fact & Deep Link Preservation Guard",
        "vault_ai.preview_sheet.fact_guard_ok": "All extracted dates, amounts, and IDs appear in the synthesis; %1$lld plume:// link(s) preserved.",
        "vault_ai.preview_sheet.fact_guard_warn": "%1$lld token(s) from the source note were omitted from the brief; %2$lld plume:// link(s) remain intact in the archived body.",
        "vault_ai.preview_sheet.missing_tokens": "Omitted from brief:",
        "vault_ai.preview_sheet.checked_tokens": "Verified tokens:",
        "vault_ai.preview_sheet.view_side_by_side": "Side-by-Side",
        "vault_ai.preview_sheet.view_enriched": "AI Enriched",
        "vault_ai.preview_sheet.view_raw": "Raw",
        "vault_ai.preview_sheet.raw_pane_title": "Raw Compiled Markdown",
        "vault_ai.preview_sheet.enriched_pane_title": "AI-Enriched Wiki Markdown",
        "vault_ai.preview_sheet.copy_enriched": "Copy Enriched",
        "vault_ai.preview_sheet.copied": "Copied",
        "vault_ai.preview_sheet.clear_enrichment": "Clear AI Enrichment",
        "vault_ai.preview_sheet.cancel": "Cancel",
        "vault_ai.preview_sheet.apply": "Apply to Export",

        // Generated Markdown Section Headings
        "vault_ai.md.callout_title": "AI Bilingual Wiki Brief",
        "vault_ai.md.callout_moc_title": "AI Cross-Vault Theme Synthesis",
        "vault_ai.md.exec_summary": "Executive Summary",
        "vault_ai.md.bilingual_summary": "Bilingual Synthesis",
        "vault_ai.md.decisions": "Key Decisions",
        "vault_ai.md.action_items": "Action Items",
        "vault_ai.md.bilingual_quotes": "Bilingual Key Quotes",
        "vault_ai.md.glossary": "Domain Glossary",
        "vault_ai.md.col_source": "Source Term",
        "vault_ai.md.col_target": "Target Translation",
        "vault_ai.md.col_context": "Context",
        "vault_ai.md.semantic_links": "Related Entities & Tags",
        "vault_ai.md.archived_thread": "Archived Thread",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Toolbar Triggers
        "vault_ai.trigger.title": "AI 双语维基工坊",
        "vault_ai.trigger.count": "AI 维基（%1$lld）",
        "vault_ai.trigger.help": "导出前使用 AI 生成双语维基摘要、YAML 标签与 [[双链]] 实体",
        "vault_ai.preview_mode.raw": "原始 Markdown",
        "vault_ai.preview_mode.ai_enriched": "AI 增强版",

        // Styles
        "vault_ai.style.executive_bilingual": "高管双语简报",
        "vault_ai.style.executive_bilingual.desc": "一句话摘要、关键决策、行动项与双语原话摘录",
        "vault_ai.style.study_digest": "深度研读笔记",
        "vault_ai.style.study_digest.desc": "分节双语精要、知识要点与领域双语术语表",
        "vault_ai.style.moc_cross_synthesis": "全库 MOC 综述",
        "vault_ai.style.moc_cross_synthesis.desc": "跨笔记主题串联、干系人脉络与 index.md 综合索引",

        // Drawer Header & Badges
        "vault_ai.drawer.title": "AI 双语维基合成器",
        "vault_ai.drawer.subtitle": "自动增强 YAML 前言属性、决策行动项与双语知识结构",
        "vault_ai.drawer.badge_demo": "演示",
        "vault_ai.drawer.badge_cached": "已缓存",
        "vault_ai.drawer.badge_local": "本地提取",
        "vault_ai.drawer.badge_live": "实时 AI",
        "vault_ai.drawer.enriched_count": "已增强 %1$lld/%2$lld 篇",
        "vault_ai.drawer.close": "收起 AI 合成器",
        "vault_ai.drawer.lang_help": "选择双语合成目标语言",

        // Drawer Controls & Actions
        "vault_ai.drawer.style_label": "合成模板",
        "vault_ai.drawer.yaml_toggle": "自动增强 YAML 前言属性",
        "vault_ai.drawer.yaml_help": "安全注入 ai_summary、ai_language、ai_tags、ai_entities 与 ai_decisions_count",
        "vault_ai.drawer.enrich_note": "增强当前笔记",
        "vault_ai.drawer.reenrich_note": "重新增强",
        "vault_ai.drawer.enrich_moc": "合成 MOC 总览",
        "vault_ai.drawer.enrich_all": "批量增强全部（%1$lld）",
        "vault_ai.drawer.stop_batch": "停止",
        "vault_ai.drawer.batch_progress": "正在合成 %1$lld/%2$lld：%3$@",
        "vault_ai.drawer.inspect_edit": "检视与编辑…",
        "vault_ai.drawer.clear_note": "清除",
        "vault_ai.drawer.ai_disabled_banner": "云端 AI 未开启，当前使用确定性本地双语提取；在「AI 设置」启用后可使用完整 Responses API 深度合成。",
        "vault_ai.drawer.open_ai_settings": "AI 设置",
        "vault_ai.drawer.pii_guarded": "已先脱敏再送 AI",

        // Fact Guard Badges
        "vault_ai.guard.verified": "事实与深链已校验",
        "vault_ai.guard.review": "%1$lld 项事实待复核",
        "vault_ai.guard.links_count": "%1$lld 条 plume:// 深链",

        // Inspection & Editing Modal Sheet (840x580)
        "vault_ai.preview_sheet.title": "Frontmatter 架构师与双语预览",
        "vault_ai.preview_sheet.subtitle": "核查 AI 提取的元信息与事实保真度，并微调标签后应用到导出计划",
        "vault_ai.preview_sheet.bilingual_title": "双语标题",
        "vault_ai.preview_sheet.exec_summary": "核心摘要（ai_summary）",
        "vault_ai.preview_sheet.bilingual_summary": "双语深度综述",
        "vault_ai.preview_sheet.tags_label": "YAML 标签（ai_tags）",
        "vault_ai.preview_sheet.add_tag_placeholder": "添加标签…",
        "vault_ai.preview_sheet.add_btn": "添加",
        "vault_ai.preview_sheet.wikilinks_label": "实体与 [[双链]]（ai_entities）",
        "vault_ai.preview_sheet.add_link_placeholder": "添加双链实体…",
        "vault_ai.preview_sheet.decisions_label": "关键决策（%1$lld）",
        "vault_ai.preview_sheet.actions_label": "行动项（%1$lld）",
        "vault_ai.preview_sheet.glossary_label": "领域双语术语表（%1$lld）",
        "vault_ai.preview_sheet.col_source": "原词",
        "vault_ai.preview_sheet.col_target": "译文",
        "vault_ai.preview_sheet.col_note": "语境",
        "vault_ai.preview_sheet.fact_guard_title": "事实与深度链接保真护栏",
        "vault_ai.preview_sheet.fact_guard_ok": "提取到的关键日期、金额与编号均已保留在摘要中；%1$lld 条 plume:// 深链完整无损。",
        "vault_ai.preview_sheet.fact_guard_warn": "有 %1$lld 项原文细节未在精简摘要中提及；归档正文中 %2$lld 条 plume:// 深链仍完整保留。",
        "vault_ai.preview_sheet.missing_tokens": "摘要未提及：",
        "vault_ai.preview_sheet.checked_tokens": "已核验要素：",
        "vault_ai.preview_sheet.view_side_by_side": "双栏对比",
        "vault_ai.preview_sheet.view_enriched": "AI 增强版",
        "vault_ai.preview_sheet.view_raw": "原始版",
        "vault_ai.preview_sheet.raw_pane_title": "原始编译 Markdown",
        "vault_ai.preview_sheet.enriched_pane_title": "AI 增强双语维基 Markdown",
        "vault_ai.preview_sheet.copy_enriched": "复制增强版",
        "vault_ai.preview_sheet.copied": "已复制",
        "vault_ai.preview_sheet.clear_enrichment": "清除 AI 增强",
        "vault_ai.preview_sheet.cancel": "取消",
        "vault_ai.preview_sheet.apply": "应用到导出计划",

        // Generated Markdown Section Headings
        "vault_ai.md.callout_title": "AI 双语维基简报",
        "vault_ai.md.callout_moc_title": "AI 全库跨笔记主题综述",
        "vault_ai.md.exec_summary": "核心摘要",
        "vault_ai.md.bilingual_summary": "双语综述",
        "vault_ai.md.decisions": "关键决策",
        "vault_ai.md.action_items": "行动项",
        "vault_ai.md.bilingual_quotes": "双语关键原话",
        "vault_ai.md.glossary": "领域双语术语表",
        "vault_ai.md.col_source": "原术语",
        "vault_ai.md.col_target": "目标译文",
        "vault_ai.md.col_context": "语境说明",
        "vault_ai.md.semantic_links": "关联实体与标签",
        "vault_ai.md.archived_thread": "原始归档邮件",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        KnowledgeVaultL10n.resolvedLocaleCode(from: localeCode)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
