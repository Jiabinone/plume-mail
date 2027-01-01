import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Knowledge Vault & Obsidian Markdown Export Studio.
public enum KnowledgeVaultL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry Points
        "vault.entry.settings_button": "Vault Export",
        "vault.entry.batch_button": "Export Vault",
        "vault.entry.settings_help": "Compile messages into an Obsidian-ready Markdown knowledge vault",
        "vault.entry.batch_help": "Export selected messages into a structured Markdown knowledge vault",

        // Sheet Header
        "vault.sheet.title": "Knowledge Vault Studio",
        "vault.sheet.subtitle": "Compile threads into Obsidian YAML frontmatter, [[wikilinks]], and index.md MOC",
        "vault.sheet.demo_badge": "Demo Dataset",
        "vault.sheet.load_demo": "Load Demo",
        "vault.sheet.done": "Done",

        // Scope
        "vault.section.scope": "Source Scope",
        "vault.scope.provided_selection": "Selected (%1$lld)",
        "vault.scope.current_list": "Current List",
        "vault.scope.unread_only": "Unread Only",
        "vault.scope.starred_only": "Starred Only",

        // Structure & Naming
        "vault.section.structure": "Structure & Links",
        "vault.label.grouping": "Grouping",
        "vault.grouping.per_thread": "Per Thread",
        "vault.grouping.per_message": "Per Message",
        "vault.label.link_style": "Link Style",
        "vault.link_style.obsidian_wikilink": "[[Wikilinks]]",
        "vault.link_style.plain_text": "Plain Text",
        "vault.label.filename_pattern": "Filenames",
        "vault.filename.date_and_subject": "Date - Subject",
        "vault.filename.subject_first": "Subject - Date",

        // Compilation Toggles
        "vault.section.options": "Markdown Options",
        "vault.toggle.frontmatter": "YAML Frontmatter",
        "vault.toggle.strip_quotes": "Strip Quoted Replies",
        "vault.toggle.attachments": "Attachments Table",
        "vault.toggle.deep_link": "plume:// Deep Links",
        "vault.toggle.index_moc": "Generate index.md MOC",
        "vault.toggle.redact_pii": "Redact PII & Secrets",

        // Summary Pills
        "vault.stats.notes": "%1$lld notes",
        "vault.stats.messages": "%1$lld emails",
        "vault.stats.bytes": "%1$@",

        // Preview Pane
        "vault.preview.file_picker": "Preview File",
        "vault.preview.copy": "Copy Markdown",
        "vault.preview.copied": "Copied",
        "vault.preview.empty_title": "No Matching Messages",
        "vault.preview.empty_desc": "Adjust your scope filter or load the bilingual demo dataset to preview Markdown output.",
        "vault.preview.index_label": "index.md (MOC Overview)",
        "vault.preview.hydrating": "Loading full message bodies (%1$lld/%2$lld)…",

        // Footer & Export Feedback
        "vault.action.export": "Choose Folder & Export…",
        "vault.action.reveal_finder": "Reveal in Finder",
        "vault.status.ready": "Ready to export %1$lld Markdown file(s)",
        "vault.status.exported": "Exported %1$lld file(s) (%2$@) to %3$@",
        "vault.status.error": "Export failed: %1$@",

        // Generated Markdown Content Strings
        "vault.md.no_subject": "(No Subject)",
        "vault.md.unknown_sender": "Unknown Sender",
        "vault.md.from": "From",
        "vault.md.to": "To",
        "vault.md.cc": "Cc",
        "vault.md.date": "Date",
        "vault.md.open_in_plume": "Open in Plume",
        "vault.md.attachments_heading": "Attachments",
        "vault.md.col_filename": "File",
        "vault.md.col_type": "Type",
        "vault.md.col_size": "Size",
        "vault.md.moc_title": "Email Knowledge Vault",
        "vault.md.moc_summary": "Compiled %1$lld note(s) from %2$lld message(s) on %3$@.",
        "vault.md.moc_notes_heading": "Notes Index",
        "vault.md.moc_col_date": "Date",
        "vault.md.moc_col_note": "Note",
        "vault.md.moc_col_senders": "Senders",
        "vault.md.moc_col_count": "Messages",
        "vault.md.moc_senders_heading": "Top Senders",
        "vault.md.moc_sender_count": "%1$lld note(s)",
        "vault.md.moc_tags_heading": "Tags",
        "vault.md.warning.partial_body": "Some messages used preview snippets because full bodies were unavailable.",
        "vault.md.empty_body_fallback": "_No plain-text content._",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry Points
        "vault.entry.settings_button": "知识库导出",
        "vault.entry.batch_button": "导出知识库",
        "vault.entry.settings_help": "将邮件批量编译为 Obsidian 兼容 Markdown 知识库目录",
        "vault.entry.batch_help": "将当前选中的邮件导出为结构化 Obsidian Markdown 知识库",

        // Sheet Header
        "vault.sheet.title": "邮件知识库导出工坊",
        "vault.sheet.subtitle": "批量编译为 YAML 前言属性、[[双链]] 与 index.md MOC 总览索引",
        "vault.sheet.demo_badge": "演示样本",
        "vault.sheet.load_demo": "加载示例",
        "vault.sheet.done": "完成",

        // Scope
        "vault.section.scope": "导出范围",
        "vault.scope.provided_selection": "已选邮件（%1$lld）",
        "vault.scope.current_list": "当前列表",
        "vault.scope.unread_only": "仅未读",
        "vault.scope.starred_only": "仅星标",

        // Structure & Naming
        "vault.section.structure": "结构与双链",
        "vault.label.grouping": "分组方式",
        "vault.grouping.per_thread": "按会话合并",
        "vault.grouping.per_message": "按单封拆分",
        "vault.label.link_style": "双链风格",
        "vault.link_style.obsidian_wikilink": "[[双链]]",
        "vault.link_style.plain_text": "纯文本",
        "vault.label.filename_pattern": "文件命名",
        "vault.filename.date_and_subject": "日期 - 主题",
        "vault.filename.subject_first": "主题 - 日期",

        // Compilation Toggles
        "vault.section.options": "编译选项",
        "vault.toggle.frontmatter": "YAML 前言属性",
        "vault.toggle.strip_quotes": "剥离引用回复链",
        "vault.toggle.attachments": "附件元信息清单",
        "vault.toggle.deep_link": "plume:// 深度链接",
        "vault.toggle.index_moc": "生成 index.md 总览",
        "vault.toggle.redact_pii": "导出时自动隐私脱敏",

        // Summary Pills
        "vault.stats.notes": "%1$lld 篇笔记",
        "vault.stats.messages": "%1$lld 封邮件",
        "vault.stats.bytes": "%1$@",

        // Preview Pane
        "vault.preview.file_picker": "预览文件",
        "vault.preview.copy": "复制 Markdown",
        "vault.preview.copied": "已复制",
        "vault.preview.empty_title": "没有匹配的邮件",
        "vault.preview.empty_desc": "请调整上方导出范围，或点击加载双语演示样本以实时预览生成效果。",
        "vault.preview.index_label": "index.md（MOC 总览索引）",
        "vault.preview.hydrating": "正在读取完整邮件正文（%1$lld/%2$lld）…",

        // Footer & Export Feedback
        "vault.action.export": "选择目录并导出…",
        "vault.action.reveal_finder": "在 Finder 中显示",
        "vault.status.ready": "已就绪，将导出 %1$lld 个 Markdown 文件",
        "vault.status.exported": "已导出 %1$lld 个文件（%2$@）至 %3$@",
        "vault.status.error": "导出失败：%1$@",

        // Generated Markdown Content Strings
        "vault.md.no_subject": "（无主题）",
        "vault.md.unknown_sender": "未知发件人",
        "vault.md.from": "发件人",
        "vault.md.to": "收件人",
        "vault.md.cc": "抄送",
        "vault.md.date": "时间",
        "vault.md.open_in_plume": "在 Plume 中打开",
        "vault.md.attachments_heading": "附件清单",
        "vault.md.col_filename": "文件名",
        "vault.md.col_type": "类型",
        "vault.md.col_size": "大小",
        "vault.md.moc_title": "邮件知识库总览",
        "vault.md.moc_summary": "于 %3$@ 从 %2$lld 封邮件编译生成 %1$lld 篇知识笔记。",
        "vault.md.moc_notes_heading": "笔记目录",
        "vault.md.moc_col_date": "日期",
        "vault.md.moc_col_note": "笔记",
        "vault.md.moc_col_senders": "发件人",
        "vault.md.moc_col_count": "邮件数",
        "vault.md.moc_senders_heading": "高频发件人",
        "vault.md.moc_sender_count": "%1$lld 篇笔记",
        "vault.md.moc_tags_heading": "标签索引",
        "vault.md.warning.partial_body": "部分邮件未能读取完整正文，已回退使用摘要片段。",
        "vault.md.empty_body_fallback": "_暂无纯文本正文。_",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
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
