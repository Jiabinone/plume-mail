import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Local `.eml` / `.mbox` Archive AI Bilingual Historian, Instant Translator & Q&A Studio.
public enum LocalArchiveAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(
            format: string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    public static let enTable: [String: String] = [
        // Toolbar & Detail Toggle
        "local_archive_ai.toolbar.historian": "AI Historian",
        "local_archive_ai.toolbar.historian_help": "Open Cross-Archive Bilingual Historian & Q&A Studio",
        "local_archive_ai.detail.translate_toggle": "AI Translate",
        "local_archive_ai.detail.translate_toggle_help": "Toggle instant bilingual paragraph translation and executive brief",

        // Layouts & Fact Kinds
        "local_archive_ai.layout.bilingual": "Bilingual",
        "local_archive_ai.layout.translatedOnly": "Translated Only",
        "local_archive_ai.fact_kind.amount": "Amount",
        "local_archive_ai.fact_kind.date": "Date",
        "local_archive_ai.fact_kind.owner": "Owner",
        "local_archive_ai.fact_kind.decision": "Decision",
        "local_archive_ai.fact_kind.risk": "Risk / Security",
        "local_archive_ai.fact_kind.reference": "Reference",

        // Status Badges & AI-Disabled Banner
        "local_archive_ai.badge.cached": "Cached",
        "local_archive_ai.badge.demo": "Demo AI",
        "local_archive_ai.badge.local": "Local Scan",
        "local_archive_ai.badge.live": "Live AI",
        "local_archive_ai.badge.source_lang": "Source: %@",
        "local_archive_ai.badge.glossary": "%lld glossary terms",
        "local_archive_ai.ai_disabled.banner": "Cloud AI is disabled — showing local archive heuristics. Enable AI in Settings for live bilingual translation & Q&A.",
        "local_archive_ai.ai_disabled.open_settings": "Open AI Settings…",

        // Fact Guard
        "local_archive_ai.guard.clean": "Fact Guard: All %lld tokens preserved",
        "local_archive_ai.guard.empty": "Fact Guard: No figures/dates to verify",
        "local_archive_ai.guard.warning": "Fact Guard: %1$lld / %2$lld preserved (missing: %3$@)",
        "local_archive_ai.guard.short_ok": "Facts %1$lld/%2$lld OK",
        "local_archive_ai.guard.short_warn": "Facts %1$lld/%2$lld",

        // Inline Message Drawer
        "local_archive_ai.drawer.title": "AI Bilingual Brief & Translation",
        "local_archive_ai.drawer.language_help": "Target translation language",
        "local_archive_ai.drawer.refresh_help": "Re-translate selected archive message",
        "local_archive_ai.drawer.close_help": "Hide AI translation card",
        "local_archive_ai.drawer.loading": "Translating message paragraphs and verifying facts…",
        "local_archive_ai.drawer.empty": "Translate this archived message paragraph by paragraph with glossary preservation.",
        "local_archive_ai.drawer.run_now": "Translate Message",
        "local_archive_ai.drawer.retry": "Retry",
        "local_archive_ai.drawer.brief_heading": "Executive Brief & Key Facts",
        "local_archive_ai.drawer.subject_label": "Translated Subject",
        "local_archive_ai.drawer.source_label": "Original",
        "local_archive_ai.drawer.translated_label": "Translation",
        "local_archive_ai.drawer.truncated_notice": "Long message truncated to the first 24 paragraphs (10,000 chars).",
        "local_archive_ai.drawer.copy_translation": "Copy Bilingual",
        "local_archive_ai.drawer.export_menu": "Export",
        "local_archive_ai.drawer.export_md": "Export Markdown (.md)",
        "local_archive_ai.drawer.export_txt": "Export Plain Text (.txt)",
        "local_archive_ai.drawer.export_saved": "Saved %@",
        "local_archive_ai.drawer.export_failed": "Export failed: %@",
        "local_archive_ai.drawer.open_historian": "Archive Historian",

        // Historian Sheet
        "local_archive_ai.historian.title": "AI Archive Historian & Q&A Studio",
        "local_archive_ai.historian.subtitle": "Bilingual chronological dossier, key figures ledger, and cited cross-archive Q&A",
        "local_archive_ai.historian.scope_pill": "%1$lld / %2$lld msgs",
        "local_archive_ai.historian.tab.dossier": "Bilingual Dossier & Timeline",
        "local_archive_ai.historian.tab.qa": "Cross-Archive Q&A",
        "local_archive_ai.historian.close": "Close",
        "local_archive_ai.historian.done": "Done",
        "local_archive_ai.historian.refresh_help": "Regenerate archive dossier",
        "local_archive_ai.historian.loading": "Synthesizing archive chronology, decisions, and figures…",
        "local_archive_ai.historian.empty": "Generate a bilingual dossier and timeline across this archive.",
        "local_archive_ai.historian.generate_now": "Generate Dossier",
        "local_archive_ai.historian.overview_heading": "Executive Overview",
        "local_archive_ai.historian.timeline_heading": "Chronological Milestones & Decisions",
        "local_archive_ai.historian.timeline_empty": "No milestones extracted from the current archive filter.",
        "local_archive_ai.historian.facts_heading": "Key Entities & Figures Ledger",
        "local_archive_ai.historian.facts_empty": "No structured amounts, dates, or reference numbers found.",
        "local_archive_ai.historian.cite_chip": "#%lld",
        "local_archive_ai.historian.cite_help": "Jump to archived message #%lld in inspector",
        "local_archive_ai.historian.copy_md": "Copy Bilingual Dossier (MD)",
        "local_archive_ai.historian.save_md": "Save Dossier (.md)",

        // Cross-Archive Q&A
        "local_archive_ai.qa.starter_heading": "Quick Cross-Archive Prompts",
        "local_archive_ai.qa.prompt.decisions": "Summarize all decisions & amounts",
        "local_archive_ai.qa.prompt.commitments": "Find unresolved commitments",
        "local_archive_ai.qa.prompt.senders": "List all senders, roles & risks",
        "local_archive_ai.qa.empty_title": "Ask Anything Across This Archive",
        "local_archive_ai.qa.empty_desc": "Ask in Chinese, English, Japanese, or any language. Answers cite exact archived messages [#N] you can click to inspect.",
        "local_archive_ai.qa.placeholder": "Ask about timelines, amounts, senders, or commitments across the archive…",
        "local_archive_ai.qa.send": "Ask",
        "local_archive_ai.qa.stop": "Stop",
        "local_archive_ai.qa.clear": "Clear",
        "local_archive_ai.qa.thinking": "Searching archive digest and verifying citations…",
        "local_archive_ai.qa.role_user": "You",
        "local_archive_ai.qa.role_assistant": "Archive Historian",

        // Feedback & Markdown Export
        "local_archive_ai.feedback.copied_translation": "Copied bilingual translation to clipboard",
        "local_archive_ai.feedback.copied_dossier": "Copied bilingual archive dossier Markdown",
        "local_archive_ai.feedback.saved_dossier": "Saved %@",
        "local_archive_ai.feedback.jumped_citation": "Selected cited message #%1$lld: %2$@",
        "local_archive_ai.error.empty_message": "This archived message has no readable text to translate.",
        "local_archive_ai.error.generic": "AI Historian error: %@",
        "local_archive_ai.md.dossier_title": "Local Archive Bilingual Historian Dossier",
        "local_archive_ai.md.archive": "Archive",
        "local_archive_ai.md.scope": "Messages Analyzed",
        "local_archive_ai.md.language": "Language",
        "local_archive_ai.md.qa_heading": "Cross-Archive Q&A Transcript",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar & Detail Toggle
        "local_archive_ai.toolbar.historian": "AI 史官工作台",
        "local_archive_ai.toolbar.historian_help": "打开跨档案双语史官、时间线与引用问答工作室",
        "local_archive_ai.detail.translate_toggle": "AI 翻译",
        "local_archive_ai.detail.translate_toggle_help": "展开或收起选中归档邮件的即时双语对照翻译与执行简报",

        // Layouts & Fact Kinds
        "local_archive_ai.layout.bilingual": "双语对照",
        "local_archive_ai.layout.translatedOnly": "仅看译文",
        "local_archive_ai.fact_kind.amount": "金额",
        "local_archive_ai.fact_kind.date": "日期",
        "local_archive_ai.fact_kind.owner": "责任方",
        "local_archive_ai.fact_kind.decision": "关键决策",
        "local_archive_ai.fact_kind.risk": "风险/安全",
        "local_archive_ai.fact_kind.reference": "编号/凭据",

        // Status Badges & AI-Disabled Banner
        "local_archive_ai.badge.cached": "已缓存",
        "local_archive_ai.badge.demo": "演示 AI",
        "local_archive_ai.badge.local": "本地分析",
        "local_archive_ai.badge.live": "实时 AI",
        "local_archive_ai.badge.source_lang": "源语言：%@",
        "local_archive_ai.badge.glossary": "术语表 %lld 条",
        "local_archive_ai.ai_disabled.banner": "云端 AI 当前未启用，已展示本地启发式档案分析。在设置中启用 AI 可解锁实时双语翻译与跨档案问答。",
        "local_archive_ai.ai_disabled.open_settings": "打开 AI 设置…",

        // Fact Guard
        "local_archive_ai.guard.clean": "事实守卫：全部 %lld 项关键数值/日期均已保真",
        "local_archive_ai.guard.empty": "事实守卫：正文未检测到需校验的金额或编号",
        "local_archive_ai.guard.warning": "事实守卫：已保真 %1$lld / %2$lld（缺失：%3$@）",
        "local_archive_ai.guard.short_ok": "事实保真 %1$lld/%2$lld",
        "local_archive_ai.guard.short_warn": "事实缺失 %1$lld/%2$lld",

        // Inline Message Drawer
        "local_archive_ai.drawer.title": "AI 即时双语翻译与简报",
        "local_archive_ai.drawer.language_help": "选择目标翻译语言",
        "local_archive_ai.drawer.refresh_help": "重新翻译当前归档邮件",
        "local_archive_ai.drawer.close_help": "收起 AI 翻译卡片",
        "local_archive_ai.drawer.loading": "正在逐段翻译归档邮件并校验关键事实…",
        "local_archive_ai.drawer.empty": "按段落生成双语对照译文并应用自定义术语表。",
        "local_archive_ai.drawer.run_now": "立即翻译本封邮件",
        "local_archive_ai.drawer.retry": "重试",
        "local_archive_ai.drawer.brief_heading": "执行简报与关键事实",
        "local_archive_ai.drawer.subject_label": "主题译文",
        "local_archive_ai.drawer.source_label": "原文",
        "local_archive_ai.drawer.translated_label": "译文",
        "local_archive_ai.drawer.truncated_notice": "长邮件已安全截断至前 24 段（10,000 字符）以保证极速响应。",
        "local_archive_ai.drawer.copy_translation": "复制双语译文",
        "local_archive_ai.drawer.export_menu": "导出",
        "local_archive_ai.drawer.export_md": "导出 Markdown (.md)",
        "local_archive_ai.drawer.export_txt": "导出纯文本 (.txt)",
        "local_archive_ai.drawer.export_saved": "已导出 %@",
        "local_archive_ai.drawer.export_failed": "导出失败：%@",
        "local_archive_ai.drawer.open_historian": "跨档案史官",

        // Historian Sheet
        "local_archive_ai.historian.title": "本地档案 AI 双语史官与问答工作室",
        "local_archive_ai.historian.subtitle": "跨邮件时间线还原、关键实体与金额台账及可点击引用问答",
        "local_archive_ai.historian.scope_pill": "已分析 %1$lld / %2$lld 封",
        "local_archive_ai.historian.tab.dossier": "双语史官简报与时间线",
        "local_archive_ai.historian.tab.qa": "跨档案双语问答",
        "local_archive_ai.historian.close": "关闭",
        "local_archive_ai.historian.done": "完成",
        "local_archive_ai.historian.refresh_help": "重新生成档案双语史官简报",
        "local_archive_ai.historian.loading": "正在梳理档案时间线、关键决策与金额数据…",
        "local_archive_ai.historian.empty": "点击生成跨档案双语时间线与关键实体台账。",
        "local_archive_ai.historian.generate_now": "生成史官简报",
        "local_archive_ai.historian.overview_heading": "档案执行总览",
        "local_archive_ai.historian.timeline_heading": "关键里程碑与决策时间线",
        "local_archive_ai.historian.timeline_empty": "当前筛选范围下暂未提取到时间线里程碑。",
        "local_archive_ai.historian.facts_heading": "关键实体、金额与风险台账",
        "local_archive_ai.historian.facts_empty": "暂未检测到结构化金额、日期或单据编号。",
        "local_archive_ai.historian.cite_chip": "第 %lld 封",
        "local_archive_ai.historian.cite_help": "点击跳转至归档浏览器中的第 %lld 封引用邮件",
        "local_archive_ai.historian.copy_md": "复制双语档案简报 (MD)",
        "local_archive_ai.historian.save_md": "导出简报 (.md)",

        // Cross-Archive Q&A
        "local_archive_ai.qa.starter_heading": "快捷跨语言提问",
        "local_archive_ai.qa.prompt.decisions": "汇总所有关键决策与金额",
        "local_archive_ai.qa.prompt.commitments": "找出尚未完结的待办与承诺",
        "local_archive_ai.qa.prompt.senders": "列出所有发件人、角色与风险信号",
        "local_archive_ai.qa.empty_title": "跨档案自然语言提问",
        "local_archive_ai.qa.empty_desc": "支持用中文、英文、日文等任意语言针对当前 .eml/.mbox 档案提问，回答附带可点击跳转的 [#N] 原文引用。",
        "local_archive_ai.qa.placeholder": "输入跨档案问题（例如：哪封邮件提到未完结的 Q1 行动项或金额上限？）…",
        "local_archive_ai.qa.send": "提问",
        "local_archive_ai.qa.stop": "停止",
        "local_archive_ai.qa.clear": "清空",
        "local_archive_ai.qa.thinking": "正在检索档案摘要并校验引用证据…",
        "local_archive_ai.qa.role_user": "我的提问",
        "local_archive_ai.qa.role_assistant": "AI 档案史官",

        // Feedback & Markdown Export
        "local_archive_ai.feedback.copied_translation": "已复制双语对照译文到剪贴板",
        "local_archive_ai.feedback.copied_dossier": "已复制双语档案史官简报 (Markdown)",
        "local_archive_ai.feedback.saved_dossier": "已保存 %@",
        "local_archive_ai.feedback.jumped_citation": "已定位引用邮件 [#%1$lld]：%2$@",
        "local_archive_ai.error.empty_message": "当前归档邮件没有可翻译的正文内容。",
        "local_archive_ai.error.generic": "AI 档案史官出错：%@",
        "local_archive_ai.md.dossier_title": "本地邮件归档 AI 双语史官简报",
        "local_archive_ai.md.archive": "归档文件",
        "local_archive_ai.md.scope": "分析邮件数",
        "local_archive_ai.md.language": "输出语言",
        "local_archive_ai.md.qa_heading": "跨档案双语问答记录",
    ]
}
