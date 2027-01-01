import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// cross-inbox attachment full-text indexing, search, and snippet preview.
public enum AttachmentContentIndexL10n: Sendable {
    public static let enTable: [String: String] = [
        "attachment_index.toggle.content": "Content",
        "attachment_index.toggle.content_label": "Search indexed attachment text",
        "attachment_index.toggle.content_help": "Include indexed attachment text in searches",
        "attachment_index.toggle.on": "On",
        "attachment_index.toggle.off": "Off",
        "attachment_index.search.details_prompt": "File, sender, subject",
        "attachment_index.search.content_prompt": "Details + indexed text",
        "attachment_index.search.content_help": "Search by filename, sender, subject, or indexed attachment text",
        "attachment_index.search.account": "Attachment account",
        "attachment_index.toggle.ocr": "OCR",
        "attachment_index.toggle.ocr_help": "Recognize text in scanned PDFs and image attachments locally using Apple Vision",

        "attachment_index.action.index_contents": "Index Contents",
        "attachment_index.action.index_contents_help": "Extract and index text locally from supported attachments",
        "attachment_index.action.cancel": "Cancel Indexing",
        "attachment_index.action.index_now": "Index Now",
        "attachment_index.action.reindex": "Re-index",
        "attachment_index.action.copy_text": "Copy Text",

        "attachment_index.progress.running": "Indexing %1$lld / %2$lld…",

        "attachment_index.badge.indexed": "Indexed",
        "attachment_index.badge.content_match": "Content match",
        "attachment_index.badge.ocr": "OCR",
        "attachment_index.badge.ocr_page_single": "OCR · 1 page",
        "attachment_index.badge.ocr_pages": "OCR · %lld pages",
        "attachment_index.badge.no_text": "No selectable text",
        "attachment_index.badge.too_large": "Too large",
        "attachment_index.badge.unsafe_skipped": "Unsafe skipped",
        "attachment_index.badge.unsupported": "Unsupported",
        "attachment_index.badge.failed": "Extraction failed",
        "attachment_index.badge.not_indexed": "Not indexed",

        "attachment_index.detail.section": "Extracted Content",
        "attachment_index.detail.pages_count": "%lld pages",
        "attachment_index.detail.page_single": "1 page",
        "attachment_index.detail.chars_count": "%lld chars",
        "attachment_index.detail.empty_prompt": "Extract text locally using PDFKit, Apple Vision OCR, and built-in parsers to search inside this attachment.",
        "attachment_index.detail.no_text_hint": "This file contains no selectable or recognizable text.",
        "attachment_index.detail.ocr_disabled_hint": "Local Vision OCR is off. Enable OCR to index scanned PDFs and images.",
        "attachment_index.detail.unsafe_hint": "Automatic content extraction was skipped because safety checks flagged this file.",
        "attachment_index.detail.unsupported_hint": "Content indexing supports PDF, images (PNG, JPEG, HEIC, TIFF, WebP), Markdown, plain text, CSV, TSV, JSON, YAML, XML, HTML, and RTF.",
        "attachment_index.detail.too_large_hint": "This attachment exceeds the 15 MB local content indexing limit.",
        "attachment_index.detail.failed_hint": "Could not extract readable text from this attachment.",
        "attachment_index.detail.truncated_notice": "Showing first %lld characters.",

        "attachment_index.toast.copied": "Copied extracted text (%lld chars) to clipboard.",
        "attachment_index.toast.batch_done": "Indexed %1$lld attachment(s) locally.",
        "attachment_index.toast.batch_none": "All supported attachments are already indexed.",
    ]

    public static let zhHansTable: [String: String] = [
        "attachment_index.toggle.content": "搜正文",
        "attachment_index.toggle.content_label": "搜索已索引的附件正文",
        "attachment_index.toggle.content_help": "搜索时同时匹配已索引的附件正文",
        "attachment_index.toggle.on": "已开启",
        "attachment_index.toggle.off": "已关闭",
        "attachment_index.search.details_prompt": "文件名、发件人、主题",
        "attachment_index.search.content_prompt": "资料及已索引正文",
        "attachment_index.search.content_help": "按文件名、发件人、主题或已索引的附件正文搜索",
        "attachment_index.search.account": "附件账户",
        "attachment_index.toggle.ocr": "OCR",
        "attachment_index.toggle.ocr_help": "使用本地 Apple Vision 识别扫描件 PDF 与图片附件中的文字",

        "attachment_index.action.index_contents": "索引正文",
        "attachment_index.action.index_contents_help": "在本地从支持的附件中抽取并索引文本内容",
        "attachment_index.action.cancel": "取消索引",
        "attachment_index.action.index_now": "立即索引",
        "attachment_index.action.reindex": "重新索引",
        "attachment_index.action.copy_text": "复制正文",

        "attachment_index.progress.running": "正在索引 %1$lld / %2$lld…",

        "attachment_index.badge.indexed": "已索引",
        "attachment_index.badge.content_match": "正文命中",
        "attachment_index.badge.ocr": "OCR",
        "attachment_index.badge.ocr_page_single": "OCR · 1 页",
        "attachment_index.badge.ocr_pages": "OCR · %lld 页",
        "attachment_index.badge.no_text": "无可选文本",
        "attachment_index.badge.too_large": "文件过大",
        "attachment_index.badge.unsafe_skipped": "高风险已跳过",
        "attachment_index.badge.unsupported": "暂不支持",
        "attachment_index.badge.failed": "解析失败",
        "attachment_index.badge.not_indexed": "未索引",

        "attachment_index.detail.section": "附件正文内容",
        "attachment_index.detail.pages_count": "%lld 页",
        "attachment_index.detail.page_single": "1 页",
        "attachment_index.detail.chars_count": "%lld 字符",
        "attachment_index.detail.empty_prompt": "使用本地 PDFKit、Apple Vision OCR 与内置解析器抽取正文，即可直接搜索附件内部文字。",
        "attachment_index.detail.no_text_hint": "该文件中未检测到可选中或可识别的文本。",
        "attachment_index.detail.ocr_disabled_hint": "本地 Vision OCR 已关闭。开启 OCR 后可识别扫描件 PDF 与图片中的文字。",
        "attachment_index.detail.unsafe_hint": "由于安全检测标记了潜在风险，已跳过自动正文抽取。",
        "attachment_index.detail.unsupported_hint": "正文索引支持 PDF、图片（PNG、JPEG、HEIC、TIFF、WebP）、Markdown、纯文本、CSV、TSV、JSON、YAML、XML、HTML 与 RTF。",
        "attachment_index.detail.too_large_hint": "该附件超过 15 MB 本地正文索引大小上限。",
        "attachment_index.detail.failed_hint": "未能从该附件中提取可读文本。",
        "attachment_index.detail.truncated_notice": "仅展示前 %lld 个字符。",

        "attachment_index.toast.copied": "已复制附件正文（共 %lld 字符）到剪贴板。",
        "attachment_index.toast.batch_done": "已在本地完成 %1$lld 个附件的正文索引。",
        "attachment_index.toast.batch_none": "所有支持的附件均已完成本地索引。",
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

package extension AttachmentContentIndexL10n {
    static func searchToggleValue(isOn: Bool, localeCode: String) -> String {
        string(isOn ? "attachment_index.toggle.on" : "attachment_index.toggle.off", localeCode: localeCode)
    }

    struct BatchAction {
        package let title: String
        package let progress: String?
        package let help: String

        package init(isIndexing: Bool, done: Int, total: Int, localeCode: String) {
            if isIndexing {
                let progressText = AttachmentContentIndexL10n.format(
                    "attachment_index.progress.running", localeCode: localeCode, Int64(done), Int64(total)
                )
                title = AttachmentContentIndexL10n.string("attachment_index.action.cancel", localeCode: localeCode)
                progress = progressText
                help = "\(title) · \(progressText)"
            } else {
                title = AttachmentContentIndexL10n.string("attachment_index.action.index_contents", localeCode: localeCode)
                progress = nil
                help = AttachmentContentIndexL10n.string("attachment_index.action.index_contents_help", localeCode: localeCode)
            }
        }
    }
}
