import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// AI Multilingual FTS5 Search Recall & Cross-Language Index Doctor Studio.
public enum SearchIndexAiDoctorL10n: Sendable {
    public static let enTable: [String: String] = [
        // Severities & CJK Recall Grades
        "fts_ai.severity.optimal": "Optimal Recall",
        "fts_ai.severity.advisory": "Advisory",
        "fts_ai.severity.critical": "Action Required",
        "fts_ai.cjk_grade.high": "High CJK Recall",
        "fts_ai.cjk_grade.medium": "Moderate CJK Recall",
        "fts_ai.cjk_grade.limited": "Boundary-Limited CJK",

        // Tabs
        "fts_ai.tab.diagnosis": "Multilingual Index Diagnosis",
        "fts_ai.tab.query_lab": "Cross-Language Query Lab",
        "fts_ai.tab.audit_export": "Bilingual Audit Export",

        // Entry Card
        "fts_ai.entry.recall_pill": "AI Recall %lld",
        "fts_ai.entry.doctor_button": "AI Recall Doctor…",
        "fts_ai.entry.doctor_help": "Open AI Multilingual FTS5 Search Recall & Cross-Language Index Doctor Studio",

        // Header & Inline Drawer
        "fts_ai.header.button": "AI Recall Doctor",
        "fts_ai.header.help": "Open AI Multilingual Search Recall & Query Studio",
        "fts_ai.drawer.title": "AI Multilingual Search Recall Doctor",
        "fts_ai.drawer.recall_score": "Recall %lld/100",
        "fts_ai.drawer.cjk_badge": "CJK: %@",
        "fts_ai.drawer.badge.demo": "Demo Sample",
        "fts_ai.drawer.badge.cached": "Cached",
        "fts_ai.drawer.badge.live": "Live AI",
        "fts_ai.drawer.badge.local": "Local Engine",
        "fts_ai.drawer.no_findings": "No multilingual tokenizer or index coverage bottlenecks detected.",
        "fts_ai.drawer.recommended_action": "Run %@",
        "fts_ai.drawer.open_studio": "Open AI Search Recall Doctor",
        "fts_ai.drawer.collapse": "Collapse",
        "fts_ai.drawer.expand": "Expand",
        "fts_ai.drawer.refresh": "Re-diagnose",
        "fts_ai.drawer.loading": "Diagnosing multilingual tokenizer & FTS5 coverage…",

        // Studio Modal Shell
        "fts_ai.studio.title": "AI Multilingual Search Recall Doctor Studio",
        "fts_ai.studio.subtitle": "Diagnose FTS5 CJK/Latin recall blind spots, compile cross-language search packs, and export bilingual audits.",
        "fts_ai.studio.close": "Close",
        "fts_ai.studio.ai_off_banner": "Cloud AI is off — using deterministic multilingual tokenizer diagnostics and local query compilation. Enable AI in Settings for live synonym expansion.",
        "fts_ai.studio.open_settings": "AI Settings",
        "fts_ai.studio.refresh_ai": "Refresh AI Diagnosis",
        "fts_ai.studio.analyzing": "Running multilingual recall diagnosis…",

        // Tab 1: Diagnosis
        "fts_ai.diag.summary_title": "Bilingual Recall Assessment",
        "fts_ai.diag.tokenizer_title": "Tokenizer & Substring Profile",
        "fts_ai.diag.bilingual_zh_label": "简体中文诊断",
        "fts_ai.diag.bilingual_en_label": "English Diagnosis",
        "fts_ai.diag.findings_title": "Multilingual Findings & Blast Radius",
        "fts_ai.diag.accounts_title": "Per-Account Recall Blind Spots",
        "fts_ai.diag.accounts_blindspot": "%lld missing FTS · %lld uncached bodies",
        "fts_ai.diag.accounts_ready": "Full body & FTS coverage",
        "fts_ai.diag.sequence_title": "Recommended Maintenance Sequence",
        "fts_ai.diag.run_action": "Run %@",
        "fts_ai.diag.action_done": "Completed",

        // Tab 2: Cross-Language Query Lab
        "fts_ai.lab.presets_title": "Multilingual Intent Presets",
        "fts_ai.lab.intent_title": "Natural-Language Search Intent (ZH / EN / JA)",
        "fts_ai.lab.intent_placeholder": "Describe what you are looking for in Chinese, English, or Japanese (include emails, domains, or invoice IDs to test Fact Guard)…",
        "fts_ai.lab.compile_button": "Compile FTS5 Query Pack",
        "fts_ai.lab.compiling": "Compiling cross-language pack…",
        "fts_ai.lab.compiled_title": "FTS5-Safe Compiled Query",
        "fts_ai.lab.keywords_zh_title": "Chinese Keywords (中文关键词)",
        "fts_ai.lab.keywords_en_title": "English Synonyms",
        "fts_ai.lab.cjk_fallback_title": "CJK Safe Fallback Terms (≥3 chars for trigram)",
        "fts_ai.lab.reasoning_title": "Cross-Language Strategy Note",
        "fts_ai.lab.explanation_title": "Bilingual Match Breakdown",
        "fts_ai.lab.copy_query": "Copy Query",
        "fts_ai.lab.copied_query": "Copied",
        "fts_ai.lab.apply_search": "Apply to Mailbox Search",
        "fts_ai.lab.toast_applied": "Applied cross-language query to mailbox search",
        "fts_ai.lab.toast_copied": "Copied FTS5 query to clipboard",
        "fts_ai.lab.empty_state": "Pick a preset above or type a bilingual intent, then click Compile FTS5 Query Pack.",
        "fts_ai.lab.glossary_locked": "Glossary Locked (%lld)",

        // Fact Guard
        "fts_ai.guard.verified": "Fact Guard Verified · All explicit emails, domains, IDs & quoted tokens preserved",
        "fts_ai.guard.verified_counts": "Fact Guard Verified · %lld/%lld exact tokens preserved",
        "fts_ai.guard.warning": "Fact Guard Alert: %@",
        "fts_ai.guard.missing_email": "Missing email %@",
        "fts_ai.guard.missing_domain": "Missing domain %@",
        "fts_ai.guard.missing_id": "Missing ID/number %@",
        "fts_ai.guard.missing_quote": "Missing quoted token %@",

        // Tab 3: Audit Export
        "fts_ai.export.title": "Bilingual FTS5 Search Recall Audit (ZH / EN)",
        "fts_ai.export.subtitle": "Privacy-safe Markdown brief containing only tokenizer, coverage, and maintenance metadata — zero email subjects or bodies.",
        "fts_ai.export.copy_brief": "Copy Bilingual Brief",
        "fts_ai.export.copied_brief": "Copied Brief",
        "fts_ai.export.toast_copied": "Copied bilingual search recall audit brief",
    ]

    public static let zhHansTable: [String: String] = [
        // Severities & CJK Recall Grades
        "fts_ai.severity.optimal": "召回极佳",
        "fts_ai.severity.advisory": "建议优化",
        "fts_ai.severity.critical": "需立即修复",
        "fts_ai.cjk_grade.high": "CJK 召回率高",
        "fts_ai.cjk_grade.medium": "CJK 召回中等",
        "fts_ai.cjk_grade.limited": "CJK 分词受限",

        // Tabs
        "fts_ai.tab.diagnosis": "多语种索引诊断",
        "fts_ai.tab.query_lab": "跨语言查询实验室",
        "fts_ai.tab.audit_export": "双语审计导出",

        // Entry Card
        "fts_ai.entry.recall_pill": "AI 召回 %lld",
        "fts_ai.entry.doctor_button": "AI 召回诊断…",
        "fts_ai.entry.doctor_help": "打开 FTS5 多语种搜索召回 AI 诊断师与跨语言索引优化工作室",

        // Header & Inline Drawer
        "fts_ai.header.button": "AI 召回诊断师",
        "fts_ai.header.help": "打开多语种搜索召回诊断与跨语言查询工作室",
        "fts_ai.drawer.title": "AI 多语种搜索召回诊断师",
        "fts_ai.drawer.recall_score": "召回评分 %lld/100",
        "fts_ai.drawer.cjk_badge": "中文/日文：%@",
        "fts_ai.drawer.badge.demo": "演示样本",
        "fts_ai.drawer.badge.cached": "已缓存",
        "fts_ai.drawer.badge.live": "实时 AI",
        "fts_ai.drawer.badge.local": "本地引擎",
        "fts_ai.drawer.no_findings": "未检测到多语种分词边界风险或索引覆盖缺口。",
        "fts_ai.drawer.recommended_action": "执行%@",
        "fts_ai.drawer.open_studio": "打开 AI 搜索召回诊断工作室",
        "fts_ai.drawer.collapse": "收起",
        "fts_ai.drawer.expand": "展开",
        "fts_ai.drawer.refresh": "重新诊断",
        "fts_ai.drawer.loading": "正在诊断多语种分词器与 FTS5 索引覆盖率…",

        // Studio Modal Shell
        "fts_ai.studio.title": "AI 多语种搜索召回诊断与优化工作室",
        "fts_ai.studio.subtitle": "诊断 FTS5 中日韩/西文分词盲区，编译跨语言安全搜索包，并导出双语索引审计简报。",
        "fts_ai.studio.close": "关闭",
        "fts_ai.studio.ai_off_banner": "云端 AI 未开启 — 当前使用确定性多语种分词诊断与本地查询编译器；在设置中启用 AI 可获得实时同义词扩展。",
        "fts_ai.studio.open_settings": "AI 设置",
        "fts_ai.studio.refresh_ai": "刷新 AI 诊断",
        "fts_ai.studio.analyzing": "正在执行多语种召回诊断…",

        // Tab 1: Diagnosis
        "fts_ai.diag.summary_title": "双语召回健康评估",
        "fts_ai.diag.tokenizer_title": "分词器与子串召回画像",
        "fts_ai.diag.bilingual_zh_label": "简体中文诊断",
        "fts_ai.diag.bilingual_en_label": "English Diagnosis",
        "fts_ai.diag.findings_title": "多语种问题发现与影响范围",
        "fts_ai.diag.accounts_title": "按账户检索盲区分布",
        "fts_ai.diag.accounts_blindspot": "漏索引 %lld 封 · 未缓存正文 %lld 封",
        "fts_ai.diag.accounts_ready": "正文与 FTS 覆盖完整",
        "fts_ai.diag.sequence_title": "推荐维护执行顺序",
        "fts_ai.diag.run_action": "执行%@",
        "fts_ai.diag.action_done": "已完成",

        // Tab 2: Cross-Language Query Lab
        "fts_ai.lab.presets_title": "多语种意图预设",
        "fts_ai.lab.intent_title": "自然语言搜索意图（支持中 / 英 / 日混合）",
        "fts_ai.lab.intent_placeholder": "输入中文、英文或日文搜索意图（可包含邮箱、域名或发票号以验证事实守卫）…",
        "fts_ai.lab.compile_button": "编译 FTS5 跨语言查询包",
        "fts_ai.lab.compiling": "正在编译跨语言查询包…",
        "fts_ai.lab.compiled_title": "FTS5 安全编译查询串",
        "fts_ai.lab.keywords_zh_title": "中文核心词",
        "fts_ai.lab.keywords_en_title": "英文同义扩展词",
        "fts_ai.lab.cjk_fallback_title": "CJK 兜底安全词组（适配 trigram ≥3 字符）",
        "fts_ai.lab.reasoning_title": "跨语言召回策略说明",
        "fts_ai.lab.explanation_title": "双语匹配拆解",
        "fts_ai.lab.copy_query": "复制查询串",
        "fts_ai.lab.copied_query": "已复制",
        "fts_ai.lab.apply_search": "应用到邮箱搜索",
        "fts_ai.lab.toast_applied": "已将跨语言查询串应用到邮箱搜索",
        "fts_ai.lab.toast_copied": "已复制 FTS5 查询串到剪贴板",
        "fts_ai.lab.empty_state": "选择上方预设或输入双语搜索意图，然后点击「编译 FTS5 跨语言查询包」。",
        "fts_ai.lab.glossary_locked": "已锁定术语词库（%lld 条）",

        // Fact Guard
        "fts_ai.guard.verified": "事实守卫已校验 · 所有邮箱、域名、编号与引号词元均原样保留",
        "fts_ai.guard.verified_counts": "事实守卫已校验 · %lld/%lld 关键精确词元完整保留",
        "fts_ai.guard.warning": "事实守卫告警：%@",
        "fts_ai.guard.missing_email": "缺少邮箱 %@",
        "fts_ai.guard.missing_domain": "缺少域名 %@",
        "fts_ai.guard.missing_id": "缺少编号/数字 %@",
        "fts_ai.guard.missing_quote": "缺少引号词元 %@",

        // Tab 3: Audit Export
        "fts_ai.export.title": "双语 FTS5 搜索召回审计简报（ZH / EN）",
        "fts_ai.export.subtitle": "隐私安全 Markdown 报告，仅包含分词器、覆盖率与维护元数据，不包含任何邮件主题或正文。",
        "fts_ai.export.copy_brief": "复制双语审计简报",
        "fts_ai.export.copied_brief": "已复制简报",
        "fts_ai.export.toast_copied": "已复制双语搜索召回审计简报",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en_US")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
