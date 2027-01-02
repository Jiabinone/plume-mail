import Foundation

/// Complete EN & ZH-Hans localization dictionary for the Reader AI Bilingual Parallel Print & Dossier Studio.
public enum BilingualExportAiL10n {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        "bilingual_export.menu.title": "Bilingual Print & Export…",
        "bilingual_export.menu.help": "Open AI Bilingual Parallel Print & Dossier Export Studio",

        "bilingual_export.sheet.title": "Bilingual Parallel Print & Export Studio",
        "bilingual_export.sheet.subtitle": "Paragraph-aligned translation, numeric Fact-Guard, terminology footnotes, and publication PDF/HTML/Markdown.",
        "bilingual_export.sheet.close": "Done",
        "bilingual_export.lang.detected": "Detected",
        "bilingual_export.lang.target": "Target",
        "bilingual_export.action.regenerate": "Regenerate with AI",
        "bilingual_export.action.regenerating": "Translating & Auditing…",

        "bilingual_export.source.ai": "AI Aligned",
        "bilingual_export.source.demo": "Demo Dossier",
        "bilingual_export.source.fallback": "Fast Fallback",

        "bilingual_export.layout.side_by_side": "Side-by-Side",
        "bilingual_export.layout.side_by_side.desc": "Two-column original & translation grid",
        "bilingual_export.layout.interleaved": "Interleaved",
        "bilingual_export.layout.interleaved.desc": "Original paragraph followed by translation card",
        "bilingual_export.layout.translation_first": "Translation + Appendix",
        "bilingual_export.layout.translation_first.desc": "Clean translated briefing with verbatim original appendix",

        "bilingual_export.option.abstract": "Abstract",
        "bilingual_export.option.glossary": "Glossary",
        "bilingual_export.option.metadata": "Metadata",
        "bilingual_export.option.strip_routing": "Strip Routing",

        "bilingual_export.ai_disabled.banner": "Live AI is disabled in Settings. Showing baseline preview — enable AI for full paragraph alignment & glossary extraction.",
        "bilingual_export.ai_disabled.settings": "AI Settings",
        "bilingual_export.demo.banner": "Demo Mode: Deterministic bilingual parallel dossier loaded with Fact-Guard and terminology footnotes.",
        "bilingual_export.error.prefix": "AI fallback applied: %@",

        "bilingual_export.fact.verified_title": "Fact-Guard Verified",
        "bilingual_export.fact.verified_subtitle": "All numbers, dates, percentages, and currency amounts across %d paragraphs match the source email.",
        "bilingual_export.fact.warning_title": "Fact-Guard: %d Numeric / Date Checks Need Review",
        "bilingual_export.fact.warning_subtitle": "Click a flagged token to edit that paragraph inline before printing or exporting.",
        "bilingual_export.fact.paragraph_badge": "¶%d",
        "bilingual_export.fact.kind.number": "Number",
        "bilingual_export.fact.kind.currency": "Currency",
        "bilingual_export.fact.kind.date": "Date",
        "bilingual_export.fact.kind.percentage": "Percent",

        "bilingual_export.preview.abstract_title": "Executive Bilingual Abstract",
        "bilingual_export.preview.original_col": "Original Source",
        "bilingual_export.preview.translated_col": "Translation",
        "bilingual_export.preview.appendix_title": "Verbatim Original Appendix",
        "bilingual_export.preview.glossary_title": "Terminology & Glossary Footnotes",
        "bilingual_export.preview.glossary_col_source": "Source Term",
        "bilingual_export.preview.glossary_col_target": "Translation",
        "bilingual_export.preview.glossary_col_note": "Context Note",
        "bilingual_export.preview.nuance_title": "Translator Cultural & Legal Nuance",
        "bilingual_export.preview.edit_btn": "Edit",
        "bilingual_export.preview.edit_done": "Save Edit",
        "bilingual_export.preview.edit_reset": "Reset",
        "bilingual_export.preview.edited_badge": "Edited",
        "bilingual_export.preview.empty_body": "No textual paragraphs found in this message.",

        "bilingual_export.action.print": "Print…",
        "bilingual_export.action.export_pdf": "PDF…",
        "bilingual_export.action.export_html": "HTML…",
        "bilingual_export.action.export_markdown": "Markdown…",
        "bilingual_export.action.copy_markdown": "Copy MD",

        "bilingual_export.toast.copied_markdown": "Copied bilingual Markdown to clipboard",
        "bilingual_export.toast.saved_file": "Saved %@",
        "bilingual_export.toast.printed": "Sent bilingual dossier to printer",
        "bilingual_export.toast.failed": "Export failed: %@",

        "bilingual_export.doc.from": "From",
        "bilingual_export.doc.to": "To",
        "bilingual_export.doc.cc": "Cc",
        "bilingual_export.doc.date": "Date",
        "bilingual_export.doc.message_id": "Message-ID",
        "bilingual_export.doc.labels": "Labels",
        "bilingual_export.doc.attachments": "Attachments",
        "bilingual_export.doc.subject_pair": "Bilingual Subject",
        "bilingual_export.export.generated_by": "Generated by Plume Mail · Bilingual Parallel Dossier",
    ]

    private static let zhHans: [String: String] = [
        "bilingual_export.menu.title": "双语对照打印与导出…",
        "bilingual_export.menu.help": "打开 AI 双语对照打印、PDF/HTML/Markdown 导出与术语脚注工作室",

        "bilingual_export.sheet.title": "双语对照打印与档案导出工作室",
        "bilingual_export.sheet.subtitle": "AI 段落对齐翻译、数字/日期事实核验、专业术语脚注与出版级 PDF/HTML/Markdown。",
        "bilingual_export.sheet.close": "完成",
        "bilingual_export.lang.detected": "识别源语",
        "bilingual_export.lang.target": "目标语言",
        "bilingual_export.action.regenerate": "AI 重新生成",
        "bilingual_export.action.regenerating": "正在对齐翻译与核验…",

        "bilingual_export.source.ai": "AI 精译对齐",
        "bilingual_export.source.demo": "演示双语档案",
        "bilingual_export.source.fallback": "快速回退译文",

        "bilingual_export.layout.side_by_side": "左右双栏对照",
        "bilingual_export.layout.side_by_side.desc": "左栏原文、右栏译文，打印防跨页断裂",
        "bilingual_export.layout.interleaved": "逐段交错对照",
        "bilingual_export.layout.interleaved.desc": "原文段落紧接译文卡片，适合 Markdown 与窄屏阅读",
        "bilingual_export.layout.translation_first": "译文正文 + 原文附录",
        "bilingual_export.layout.translation_first.desc": "译文前置精读，末附完整原文供合规留档",

        "bilingual_export.option.abstract": "双语摘要",
        "bilingual_export.option.glossary": "术语脚注",
        "bilingual_export.option.metadata": "邮件元信息",
        "bilingual_export.option.strip_routing": "脱敏路由头",

        "bilingual_export.ai_disabled.banner": "设置中尚未启用 AI。当前显示基础对照预览——启用 AI 可解锁智能段落对齐、摘要与术语脚注提取。",
        "bilingual_export.ai_disabled.settings": "前往 AI 设置",
        "bilingual_export.demo.banner": "演示模式：已加载双语对照档案、数字事实核验与术语脚注示例。",
        "bilingual_export.error.prefix": "已启用快速回退：%@",

        "bilingual_export.fact.verified_title": "事实核验已通过",
        "bilingual_export.fact.verified_subtitle": "全部 %d 个段落中的数字、日期、百分比与货币金额均与原文一致。",
        "bilingual_export.fact.warning_title": "事实核验：发现 %d 处数字/日期差异待复核",
        "bilingual_export.fact.warning_subtitle": "点击下方标记项可直接在线修订对应段落译文，再打印或导出。",
        "bilingual_export.fact.paragraph_badge": "第 %d 段",
        "bilingual_export.fact.kind.number": "数字",
        "bilingual_export.fact.kind.currency": "金额",
        "bilingual_export.fact.kind.date": "日期",
        "bilingual_export.fact.kind.percentage": "百分比",

        "bilingual_export.preview.abstract_title": "执行双语摘要",
        "bilingual_export.preview.original_col": "原文",
        "bilingual_export.preview.translated_col": "译文",
        "bilingual_export.preview.appendix_title": "原文对照附录",
        "bilingual_export.preview.glossary_title": "专业术语与脚注表",
        "bilingual_export.preview.glossary_col_source": "原文术语",
        "bilingual_export.preview.glossary_col_target": "标准译法",
        "bilingual_export.preview.glossary_col_note": "语境说明",
        "bilingual_export.preview.nuance_title": "译者文化与法务语境提示",
        "bilingual_export.preview.edit_btn": "微调",
        "bilingual_export.preview.edit_done": "保存修改",
        "bilingual_export.preview.edit_reset": "恢复AI译文",
        "bilingual_export.preview.edited_badge": "已手工修订",
        "bilingual_export.preview.empty_body": "该邮件未检测到可导出的正文段落。",

        "bilingual_export.action.print": "打印…",
        "bilingual_export.action.export_pdf": "导出 PDF…",
        "bilingual_export.action.export_html": "导出 HTML…",
        "bilingual_export.action.export_markdown": "导出 Markdown…",
        "bilingual_export.action.copy_markdown": "复制 Markdown",

        "bilingual_export.toast.copied_markdown": "已复制双语对照 Markdown 到剪贴板",
        "bilingual_export.toast.saved_file": "已保存 %@",
        "bilingual_export.toast.printed": "已发送双语对照档案至打印机",
        "bilingual_export.toast.failed": "导出失败：%@",

        "bilingual_export.doc.from": "发件人",
        "bilingual_export.doc.to": "收件人",
        "bilingual_export.doc.cc": "抄送",
        "bilingual_export.doc.date": "日期",
        "bilingual_export.doc.message_id": "邮件 ID",
        "bilingual_export.doc.labels": "标签",
        "bilingual_export.doc.attachments": "附件",
        "bilingual_export.doc.subject_pair": "双语主题",
        "bilingual_export.export.generated_by": "由 Plume Mail · AI 双语对照档案工作室生成",
    ]
}
