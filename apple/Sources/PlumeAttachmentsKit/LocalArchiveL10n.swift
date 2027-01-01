import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Local `.eml` / `.mbox` Archive Inspector & Safe Preview Studio.
public enum LocalArchiveL10n: Sendable {
    public static let enTable: [String: String] = [
        "local_archive.card.title": "Local Archive Inspector",
        "local_archive.card.subtitle": "Open, search, and safely preview .eml messages or .mbox archives offline with automatic script & tracker blocking.",
        "local_archive.card.badge": "Offline · Zero Network",
        "local_archive.card.open_button": "Open Archive Inspector",
        "local_archive.card.footer": "Reads files strictly in-memory up to 64 MB (500 messages max per preview) without importing into your active mailboxes or making network requests.",
        "local_archive.card.pill_formats": ".eml / .mbox",
        "local_archive.card.pill_privacy": "Tracker Blocker",
        "local_archive.card.pill_export": "Markdown & MBOX Export",

        "local_archive.kind.eml": "EML Message",
        "local_archive.kind.mbox": "MBOX Archive",

        "local_archive.sort.newest": "Newest First",
        "local_archive.sort.oldest": "Oldest First",
        "local_archive.sort.largest": "Largest First",

        "local_archive.sheet.title": "Local Archive Inspector",
        "local_archive.sheet.subtitle": "Offline .eml & .mbox viewer with tracker blocking",

        "local_archive.action.open_file": "Open File…",
        "local_archive.action.load_sample": "Load Sample",
        "local_archive.action.export_mbox": "Export .mbox",
        "local_archive.action.done": "Done",
        "local_archive.action.copy_markdown": "Copy Markdown",
        "local_archive.action.export_eml": "Export .eml",
        "local_archive.action.save_attachment": "Save",

        "local_archive.summary.messages": "%1$lld of %2$lld messages",
        "local_archive.summary.truncated": "Preview limit reached",
        "local_archive.summary.trackers_blocked": "%1$lld trackers blocked",

        "local_archive.filter.search_placeholder": "Search subject, sender, body, or attachment…",
        "local_archive.filter.attachments_only": "Attachments",
        "local_archive.filter.clear": "Clear",

        "local_archive.list.empty_title": "No Matching Messages",
        "local_archive.list.empty_desc": "Try clearing the search query or turning off the attachment filter.",

        "local_archive.empty.title": "Drop an .eml or .mbox file here",
        "local_archive.empty.desc": "Inspect Gmail Takeout exports, Apple Mail archives, or forensic .eml files offline. Remote images and scripts are blocked automatically.",
        "local_archive.drop.overlay": "Release to Inspect Archive",

        "local_archive.header.from": "From",
        "local_archive.header.to": "To",
        "local_archive.header.cc": "Cc",
        "local_archive.header.date": "Date",
        "local_archive.header.message_id": "Message-ID",
        "local_archive.header.no_subject": "(No Subject)",
        "local_archive.header.unknown_sender": "(Unknown Sender)",

        "local_archive.privacy.blocked_summary": "Blocked %1$lld remote image(s) & %2$lld script(s)",
        "local_archive.privacy.clean": "No remote trackers · Safe offline preview",

        "local_archive.view.safe_text": "Safe Preview",
        "local_archive.view.raw_source": "Raw Source",

        "local_archive.attachments.title": "Attachments (%1$lld)",

        "local_archive.feedback.loaded": "Loaded %1$@ (%2$lld messages)",
        "local_archive.feedback.sample_loaded": "Loaded 5-message sample archive",
        "local_archive.feedback.copied_markdown": "Copied Markdown summary to clipboard",
        "local_archive.feedback.saved_file": "Saved %1$@",
        "local_archive.feedback.error_open": "Could not read archive: %1$@",
        "local_archive.feedback.error_save": "Could not save file: %1$@",

        "local_archive.warning.size_limit": "Archive exceeded %1$@ read limit; showing partial preview.",
        "local_archive.warning.message_limit": "Reached preview cap of %1$lld messages; remaining messages omitted.",

        "local_archive.markdown.subject": "Subject",
        "local_archive.markdown.privacy": "Privacy Shield",
        "local_archive.markdown.attachments": "Attachments",
        "local_archive.markdown.body": "Safe Plain Text",

        "local_archive.detail.select_prompt": "Select a message to inspect",
    ]

    public static let zhHansTable: [String: String] = [
        "local_archive.card.title": "本地归档浏览器",
        "local_archive.card.subtitle": "离线打开、检索并安全预览磁盘上的 .eml 邮件或 .mbox 归档，自动拦截追踪像素与脚本并支持导出。",
        "local_archive.card.badge": "离线 · 零联网",
        "local_archive.card.open_button": "打开归档浏览器",
        "local_archive.card.footer": "仅在内存中安全读取（单文件上限 64 MB，单次最多预览 500 封），不会写入现有邮箱账户或发起任何网络请求。",
        "local_archive.card.pill_formats": ".eml / .mbox",
        "local_archive.card.pill_privacy": "追踪拦截",
        "local_archive.card.pill_export": "Markdown 与 MBOX 导出",

        "local_archive.kind.eml": "EML 单封邮件",
        "local_archive.kind.mbox": "MBOX 归档",

        "local_archive.sort.newest": "最新优先",
        "local_archive.sort.oldest": "最早优先",
        "local_archive.sort.largest": "最大优先",

        "local_archive.sheet.title": "本地归档浏览器",
        "local_archive.sheet.subtitle": "离线 .eml / .mbox 安全预览与检索工坊",

        "local_archive.action.open_file": "打开文件…",
        "local_archive.action.load_sample": "加载示例",
        "local_archive.action.export_mbox": "导出筛选 .mbox",
        "local_archive.action.done": "完成",
        "local_archive.action.copy_markdown": "复制 Markdown",
        "local_archive.action.export_eml": "导出 .eml",
        "local_archive.action.save_attachment": "保存",

        "local_archive.summary.messages": "显示 %1$lld / %2$lld 封邮件",
        "local_archive.summary.truncated": "已达预览上限",
        "local_archive.summary.trackers_blocked": "已拦截 %1$lld 个追踪项",

        "local_archive.filter.search_placeholder": "搜索主题、发件人、正文或附件…",
        "local_archive.filter.attachments_only": "仅含附件",
        "local_archive.filter.clear": "清除",

        "local_archive.list.empty_title": "没有匹配的邮件",
        "local_archive.list.empty_desc": "尝试清空搜索关键词或取消“仅含附件”筛选条件。",

        "local_archive.empty.title": "拖入 .eml 或 .mbox 文件到此处",
        "local_archive.empty.desc": "支持离线检视 Gmail Takeout 导出、Apple Mail 归档或单封 .eml 邮件；系统将自动拦截所有远程追踪图片与脚本。",
        "local_archive.drop.overlay": "松手即可安全解析归档",

        "local_archive.header.from": "发件人",
        "local_archive.header.to": "收件人",
        "local_archive.header.cc": "抄送",
        "local_archive.header.date": "时间",
        "local_archive.header.message_id": "邮件 ID",
        "local_archive.header.no_subject": "（无主题）",
        "local_archive.header.unknown_sender": "（未知发件人）",

        "local_archive.privacy.blocked_summary": "已拦截 %1$lld 个远程追踪图片、%2$lld 段脚本",
        "local_archive.privacy.clean": "未发现远程追踪器 · 离线安全预览",

        "local_archive.view.safe_text": "安全纯文本",
        "local_archive.view.raw_source": "原始源码",

        "local_archive.attachments.title": "附件清单（%1$lld）",

        "local_archive.feedback.loaded": "已加载 %1$@（共 %2$lld 封邮件）",
        "local_archive.feedback.sample_loaded": "已加载 5 封示例归档邮件",
        "local_archive.feedback.copied_markdown": "已复制 Markdown 纪要到剪贴板",
        "local_archive.feedback.saved_file": "已保存 %1$@",
        "local_archive.feedback.error_open": "无法读取归档文件：%1$@",
        "local_archive.feedback.error_save": "保存文件失败：%1$@",

        "local_archive.warning.size_limit": "归档超过 %1$@ 读取上限，仅展示前段安全预览。",
        "local_archive.warning.message_limit": "已达到单次 %1$lld 封预览上限，其余邮件已省略。",

        "local_archive.markdown.subject": "主题",
        "local_archive.markdown.privacy": "隐私拦截",
        "local_archive.markdown.attachments": "附件",
        "local_archive.markdown.body": "安全正文",

        "local_archive.detail.select_prompt": "选择左侧邮件以安全预览",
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
