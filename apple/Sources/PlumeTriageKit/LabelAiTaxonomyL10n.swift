import Foundation

/// Complete symmetric English and Simplified Chinese localization dictionary for the
/// AI Cross-Language Label Taxonomy Architect & Bilingual Auto-Tagger Studio.
public enum LabelAiTaxonomyL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Drawer Chrome
        "labels_ai.header.toggle": "AI Architect",
        "labels_ai.header.toggle_help": "Open AI Cross-Language Label Taxonomy Architect & Auto-Tagger",
        "labels_ai.drawer.title": "AI Taxonomy Architect",
        "labels_ai.drawer.subtitle": "Cross-language deduplication & bilingual naming",
        "labels_ai.drawer.refresh": "Refresh AI Audit",
        "labels_ai.drawer.close": "Close AI Drawer",
        "labels_ai.drawer.lang_label": "Target Language",
        "labels_ai.tab.taxonomy": "Taxonomy",
        "labels_ai.tab.bilingual": "Bilingual",

        // Source Badges
        "labels_ai.badge.demo": "Demo",
        "labels_ai.badge.cached": "Cached",
        "labels_ai.badge.heuristic": "Local",
        "labels_ai.badge.live": "AI Live",

        // AI Disabled CTA
        "labels_ai.disabled.title": "AI Assistant is turned off",
        "labels_ai.disabled.body": "Showing local cross-language heuristics. Enable AI in Settings to run deep semantic audits and auto-tagging.",
        "labels_ai.disabled.cta": "Open AI Settings",

        // Empty / Loading States
        "labels_ai.loading.taxonomy": "Auditing labels & recent mailbox themes…",
        "labels_ai.loading.bilingual": "Generating bilingual label glosses…",
        "labels_ai.empty.labels": "Create or import at least one label to run AI taxonomy audits.",

        // Taxonomy Tab
        "labels_ai.taxonomy.score_label": "Taxonomy Health",
        "labels_ai.taxonomy.score_value": "%lld/100",
        "labels_ai.taxonomy.merges_title": "Cross-Language Duplicates (%lld)",
        "labels_ai.taxonomy.merges_empty": "No cross-language semantic duplicates detected.",
        "labels_ai.taxonomy.merge_target_prefix": "Keep:",
        "labels_ai.taxonomy.merge_action": "Merge…",
        "labels_ai.taxonomy.confidence_pct": "%lld%% match",
        "labels_ai.taxonomy.suggested_title": "Recommended Missing Labels (%lld)",
        "labels_ai.taxonomy.suggested_empty": "Your label taxonomy covers recent inbox themes well.",
        "labels_ai.taxonomy.sample_msgs": "~%lld recent emails",
        "labels_ai.taxonomy.create_action": "Create",
        "labels_ai.taxonomy.created_badge": "Added",

        // Bilingual Tab
        "labels_ai.bilingual.glossary_badge": "%lld glossary term(s)",
        "labels_ai.bilingual.empty": "No labels available to translate.",
        "labels_ai.bilingual.original_label": "Current",
        "labels_ai.bilingual.gloss_label": "Gloss (%@)",
        "labels_ai.bilingual.standard_label": "Standardized:",
        "labels_ai.bilingual.rename_action": "Apply Name",
        "labels_ai.bilingual.msg_count": "%lld msgs",

        // Drawer Footer & Toasts
        "labels_ai.footer.copy_guide": "Copy Guide",
        "labels_ai.footer.autotag_inbox": "Auto-Tag Inbox…",
        "labels_ai.toast.copied_guide": "Copied Bilingual Taxonomy Guide (Markdown).",
        "labels_ai.toast.created_label": "Created label “%@”.",
        "labels_ai.toast.renamed_label": "Standardized label to “%@”.",
        "labels_ai.error.invalid_name": "Suggested label name is invalid or too long.",

        // Auto-Tagger Sheet
        "labels_ai.autotag.title": "AI Inbox Auto-Tagger Studio",
        "labels_ai.autotag.subtitle": "Preview cross-language label recommendations against your existing taxonomy before batch applying.",
        "labels_ai.autotag.done": "Close",
        "labels_ai.autotag.scope.label": "Scope",
        "labels_ai.autotag.scope.unlabeled_first": "Unlabeled First",
        "labels_ai.autotag.scope.all_recent": "All Recent",
        "labels_ai.autotag.lang_label": "Rationale Language",
        "labels_ai.autotag.refresh": "Re-Analyze",
        "labels_ai.autotag.loading": "Analyzing up to 18 recent messages against your labels…",
        "labels_ai.autotag.empty_labels": "Create at least one label before running AI Inbox Auto-Tagger.",
        "labels_ai.autotag.empty_messages": "No inbox messages available to classify right now.",
        "labels_ai.autotag.empty_proposals": "All recent messages already have fitting labels or no confident tags matched.",
        "labels_ai.autotag.select_high": "Select ≥ 80%",
        "labels_ai.autotag.select_all": "Select All",
        "labels_ai.autotag.clear": "Clear",
        "labels_ai.autotag.selected_count": "%1$lld of %2$lld selected",
        "labels_ai.autotag.evaluated_meta": "Evaluated %lld recent message(s)",
        "labels_ai.autotag.existing_prefix": "Current:",
        "labels_ai.autotag.recommended_prefix": "Add:",
        "labels_ai.autotag.no_subject": "(No Subject)",
        "labels_ai.autotag.confidence": "%lld%%",
        "labels_ai.autotag.apply_button": "Apply Selected Tags (%lld)",
        "labels_ai.autotag.applying": "Applying Tags…",
        "labels_ai.autotag.toast_applied": "Applied %1$lld tag assignment(s) across %2$lld label(s).",

        // Markdown Export
        "labels_ai.export.heading": "# Plume Mail — Bilingual Label Taxonomy Guide",
        "labels_ai.export.meta": "- Target Language: %1$@ (%2$@) · Total Labels: %3$lld",
        "labels_ai.export.audit_section": "## Taxonomy Health Audit",
        "labels_ai.export.health_line": "- Health Score: **%lld/100**",
        "labels_ai.export.merges_section": "### Cross-Language Merge Suggestions",
        "labels_ai.export.suggested_section": "### Recommended Missing Labels",
        "labels_ai.export.bilingual_section": "## Bilingual Label Glossary",
        "labels_ai.export.table_header": "| Label | Color | Messages | Gloss (%@) | Standardized Name |",
        "labels_ai.export.table_sep": "| :--- | :--- | ---: | :--- | :--- |",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Drawer Chrome
        "labels_ai.header.toggle": "AI 架构师",
        "labels_ai.header.toggle_help": "打开标签体系 AI 跨语言架构师与智能批打标工具",
        "labels_ai.drawer.title": "AI 标签体系架构师",
        "labels_ai.drawer.subtitle": "跨语言语义去重与双语规范命名",
        "labels_ai.drawer.refresh": "重新诊断",
        "labels_ai.drawer.close": "收起 AI 侧栏",
        "labels_ai.drawer.lang_label": "目标语言",
        "labels_ai.tab.taxonomy": "体系诊断",
        "labels_ai.tab.bilingual": "双语对照",

        // Source Badges
        "labels_ai.badge.demo": "演示",
        "labels_ai.badge.cached": "缓存",
        "labels_ai.badge.heuristic": "本地规则",
        "labels_ai.badge.live": "AI 实时",

        // AI Disabled CTA
        "labels_ai.disabled.title": "AI 助手尚未开启",
        "labels_ai.disabled.body": "当前使用本地跨语言同义词规则。前往「设置 → AI」启用后可运行深度语义诊断与智能批打标。",
        "labels_ai.disabled.cta": "前往 AI 设置",

        // Empty / Loading States
        "labels_ai.loading.taxonomy": "正在分析现有标签与近期邮件主题…",
        "labels_ai.loading.bilingual": "正在生成双语标签释义与规范命名…",
        "labels_ai.empty.labels": "请先新建或导入至少一个标签，再运行 AI 体系诊断。",

        // Taxonomy Tab
        "labels_ai.taxonomy.score_label": "体系健康分",
        "labels_ai.taxonomy.score_value": "%lld/100",
        "labels_ai.taxonomy.merges_title": "跨语言语义重复 (%lld)",
        "labels_ai.taxonomy.merges_empty": "暂未发现跨语言语义重复的标签。",
        "labels_ai.taxonomy.merge_target_prefix": "保留：",
        "labels_ai.taxonomy.merge_action": "去合并…",
        "labels_ai.taxonomy.confidence_pct": "%lld%% 匹配",
        "labels_ai.taxonomy.suggested_title": "推荐补充标签 (%lld)",
        "labels_ai.taxonomy.suggested_empty": "现有标签体系已较好覆盖近期高频邮件主题。",
        "labels_ai.taxonomy.sample_msgs": "约 %lld 封近期邮件",
        "labels_ai.taxonomy.create_action": "一键创建",
        "labels_ai.taxonomy.created_badge": "已存在",

        // Bilingual Tab
        "labels_ai.bilingual.glossary_badge": "已应用 %lld 条术语",
        "labels_ai.bilingual.empty": "暂无可翻译的标签。",
        "labels_ai.bilingual.original_label": "当前名称",
        "labels_ai.bilingual.gloss_label": "释义（%@）",
        "labels_ai.bilingual.standard_label": "建议规范名：",
        "labels_ai.bilingual.rename_action": "应用规范名",
        "labels_ai.bilingual.msg_count": "%lld 封",

        // Drawer Footer & Toasts
        "labels_ai.footer.copy_guide": "复制双语指南",
        "labels_ai.footer.autotag_inbox": "智能批打标…",
        "labels_ai.toast.copied_guide": "已复制双语标签体系指南（Markdown）。",
        "labels_ai.toast.created_label": "已创建标签“%@”。",
        "labels_ai.toast.renamed_label": "已将标签规范命名为“%@”。",
        "labels_ai.error.invalid_name": "推荐的标签名称无效或超出长度限制。",

        // Auto-Tagger Sheet
        "labels_ai.autotag.title": "收件箱 AI 智能批打标工作室",
        "labels_ai.autotag.subtitle": "基于现有标签体系预览跨语种邮件的智能打标建议，确认后再批量写入。",
        "labels_ai.autotag.done": "关闭",
        "labels_ai.autotag.scope.label": "扫描范围",
        "labels_ai.autotag.scope.unlabeled_first": "未打标优先",
        "labels_ai.autotag.scope.all_recent": "近期全部",
        "labels_ai.autotag.lang_label": "理由语言",
        "labels_ai.autotag.refresh": "重新扫描",
        "labels_ai.autotag.loading": "正在结合现有标签分析最多 18 封近期邮件…",
        "labels_ai.autotag.empty_labels": "请先创建至少一个自定义标签，再使用智能批打标。",
        "labels_ai.autotag.empty_messages": "当前收件箱暂无可分类的邮件。",
        "labels_ai.autotag.empty_proposals": "近期邮件均已有合适标签，或暂无高置信度补充建议。",
        "labels_ai.autotag.select_high": "选中 ≥ 80%",
        "labels_ai.autotag.select_all": "全选",
        "labels_ai.autotag.clear": "清空",
        "labels_ai.autotag.selected_count": "已选 %1$lld / %2$lld 封",
        "labels_ai.autotag.evaluated_meta": "已评估 %lld 封近期邮件",
        "labels_ai.autotag.existing_prefix": "已有：",
        "labels_ai.autotag.recommended_prefix": "推荐：",
        "labels_ai.autotag.no_subject": "（无主题）",
        "labels_ai.autotag.confidence": "%lld%%",
        "labels_ai.autotag.apply_button": "批量应用标签 (%lld)",
        "labels_ai.autotag.applying": "正在写入标签…",
        "labels_ai.autotag.toast_applied": "已成功跨 %2$lld 个标签批量写入 %1$lld 条打标关联。",

        // Markdown Export
        "labels_ai.export.heading": "# Plume Mail — 双语标签体系指南",
        "labels_ai.export.meta": "- 目标语言：%1$@ (%2$@) · 标签总数：%3$lld",
        "labels_ai.export.audit_section": "## 标签体系健康诊断",
        "labels_ai.export.health_line": "- 体系健康分：**%lld/100**",
        "labels_ai.export.merges_section": "### 跨语言语义合并建议",
        "labels_ai.export.suggested_section": "### 推荐补充标签",
        "labels_ai.export.bilingual_section": "## 双语标签术语对照表",
        "labels_ai.export.table_header": "| 标签名称 | 颜色 | 邮件数 | 双语释义 (%@) | 规范命名建议 |",
        "labels_ai.export.table_sep": "| :--- | :--- | ---: | :--- | :--- |",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys).union(zhHansTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isChinese = localeCode.lowercased().hasPrefix("zh")
        if isChinese, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(format: string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
