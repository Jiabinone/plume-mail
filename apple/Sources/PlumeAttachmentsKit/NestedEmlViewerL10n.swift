import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Nested `.eml` (`message/rfc822`) Safe Viewer & Extractor workshop.
public enum NestedEmlViewerL10n: Sendable {
    public static let enTable: [String: String] = [
        "nested_eml.hub.button": "Inspect .eml",
        "nested_eml.hub.button_help": "Safely inspect nested .eml message, security headers, and embedded attachments offline",

        "nested_eml.sheet.title": "Nested .eml Safe Viewer",
        "nested_eml.sheet.subtitle": "Offline RFC 5322 inspection · remote images & scripts blocked",

        "nested_eml.demo.badge": "Demo Sample",
        "nested_eml.demo.banner": "Loaded built-in demo .eml because live attachment bytes are unavailable in demo mode.",
        "nested_eml.depth.badge": "Depth %1$lld / %2$lld",
        "nested_eml.truncated.badge": "Truncated (>16 MB)",

        "nested_eml.loading": "Inspecting nested .eml message safely…",
        "nested_eml.error.load_failed": "Unable to load this .eml attachment (%@).",
        "nested_eml.error.empty_data": "The .eml attachment is empty.",
        "nested_eml.error.max_depth": "Maximum nesting depth (%lld) reached; deeper .eml recursion was blocked.",
        "nested_eml.error.parse_failed": "Unable to parse a valid RFC 5322 message from this attachment.",

        "nested_eml.meta.from": "From",
        "nested_eml.meta.to": "To",
        "nested_eml.meta.cc": "Cc",
        "nested_eml.meta.date": "Date",
        "nested_eml.meta.size": "Size",
        "nested_eml.meta.message_id": "Message-ID",
        "nested_eml.meta.no_subject": "(No Subject)",
        "nested_eml.meta.unknown_sender": "(Unknown Sender)",

        "nested_eml.security.clean": "No remote trackers or spoofing cues detected",
        "nested_eml.security.blocked_images": "%lld remote image(s) blocked",
        "nested_eml.security.blocked_scripts": "%lld script(s) blocked",
        "nested_eml.security.reply_to_mismatch": "Reply-To domain mismatch: %@",
        "nested_eml.security.punycode_hint": "Punycode host detected: %@",
        "nested_eml.security.auth_label": "Auth",

        "nested_eml.tab.preview": "Clean Preview",
        "nested_eml.tab.headers": "Headers",
        "nested_eml.tab.attachments": "Attachments",
        "nested_eml.tab.raw_source": "Raw Source",

        "nested_eml.preview.empty": "No readable plain text or sanitized body in this message.",
        "nested_eml.preview.safe_notice": "HTML scripts and remote images were stripped locally before rendering.",

        "nested_eml.headers.search_placeholder": "Filter headers by name or value…",
        "nested_eml.headers.security_only": "Security & Auth Only",
        "nested_eml.headers.security_badge": "Auth / Security",
        "nested_eml.headers.empty": "No headers match the current filter.",
        "nested_eml.headers.copy_value": "Copy Value",

        "nested_eml.attachments.empty": "No embedded attachments found inside this .eml.",
        "nested_eml.attachments.inspect_nested": "Inspect Nested .eml",
        "nested_eml.attachments.depth_limit_hint": "Max depth reached",
        "nested_eml.attachments.save": "Save…",

        "nested_eml.raw.search_placeholder": "Search raw RFC 5322 source…",
        "nested_eml.raw.copy": "Copy Raw",
        "nested_eml.raw.no_matches": "No lines match \"%@\".",

        "nested_eml.action.back": "Back",
        "nested_eml.action.copy_markdown": "Copy Markdown Summary",
        "nested_eml.action.export_eml": "Export .eml…",
        "nested_eml.action.close": "Close",

        "nested_eml.save_panel.export_eml": "Export .eml Message",
        "nested_eml.save_panel.save_attachment": "Save Nested Attachment",

        "nested_eml.feedback.copied_markdown": "Copied Markdown summary to clipboard",
        "nested_eml.feedback.copied_header": "Copied header \"%@\" to clipboard",
        "nested_eml.feedback.copied_raw": "Copied raw RFC 5322 source to clipboard",
        "nested_eml.feedback.saved_file": "Saved %1$@ (%2$@)",
        "nested_eml.feedback.save_failed": "Failed to save file: %@",

        "nested_eml.md.file": "File",
        "nested_eml.md.depth": "Nesting Depth",
        "nested_eml.md.size": "Size",
        "nested_eml.md.privacy": "Security & Privacy",
        "nested_eml.md.auth": "Authentication-Results",
        "nested_eml.md.punycode": "Suspicious Hosts",
        "nested_eml.md.attachments": "Embedded Attachments",
        "nested_eml.md.body": "Safe Body Preview",
    ]

    public static let zhHansTable: [String: String] = [
        "nested_eml.hub.button": "透视 .eml",
        "nested_eml.hub.button_help": "纯本地安全透视嵌套 .eml 邮件正文、认证头与内嵌附件，自动拦截远程追踪",

        "nested_eml.sheet.title": "嵌套 .eml 安全透视工坊",
        "nested_eml.sheet.subtitle": "纯本地 RFC 5322 解析 · 自动拦截远程图片与脚本",

        "nested_eml.demo.badge": "演示样本",
        "nested_eml.demo.banner": "演示模式下暂无法获取实时附件字节，已自动加载内置示范 .eml 供完整体验。",
        "nested_eml.depth.badge": "嵌套 %1$lld / %2$lld 层",
        "nested_eml.truncated.badge": "已截断（>16 MB）",

        "nested_eml.loading": "正在本地安全解析嵌套 .eml 邮件…",
        "nested_eml.error.load_failed": "无法加载该 .eml 附件（%@）。",
        "nested_eml.error.empty_data": "该 .eml 附件内容为空。",
        "nested_eml.error.max_depth": "已达到最大嵌套深度（%lld 层），已阻止继续下钻以防递归载荷。",
        "nested_eml.error.parse_failed": "无法从该附件中解析出有效的 RFC 5322 邮件内容。",

        "nested_eml.meta.from": "发件人",
        "nested_eml.meta.to": "收件人",
        "nested_eml.meta.cc": "抄送",
        "nested_eml.meta.date": "时间",
        "nested_eml.meta.size": "大小",
        "nested_eml.meta.message_id": "Message-ID",
        "nested_eml.meta.no_subject": "（无主题）",
        "nested_eml.meta.unknown_sender": "（未知发件人）",

        "nested_eml.security.clean": "未检测到远程追踪或伪造线索",
        "nested_eml.security.blocked_images": "已拦截 %lld 个远程图片",
        "nested_eml.security.blocked_scripts": "已拦截 %lld 个脚本",
        "nested_eml.security.reply_to_mismatch": "Reply-To 域名不一致：%@",
        "nested_eml.security.punycode_hint": "检测到 Punycode 域名：%@",
        "nested_eml.security.auth_label": "认证摘要",

        "nested_eml.tab.preview": "安全正文",
        "nested_eml.tab.headers": "邮件头",
        "nested_eml.tab.attachments": "内嵌附件",
        "nested_eml.tab.raw_source": "原始源码",

        "nested_eml.preview.empty": "该邮件未包含可安全展示的纯文本或净化正文。",
        "nested_eml.preview.safe_notice": "HTML 脚本与远程追踪图片已在本地剥离后再渲染。",

        "nested_eml.headers.search_placeholder": "按字段名或值检索邮件头…",
        "nested_eml.headers.security_only": "仅看安全/认证头",
        "nested_eml.headers.security_badge": "安全/认证",
        "nested_eml.headers.empty": "没有匹配当前筛选条件的邮件头。",
        "nested_eml.headers.copy_value": "复制值",

        "nested_eml.attachments.empty": "该 .eml 邮件内未包含内嵌附件。",
        "nested_eml.attachments.inspect_nested": "透视子 .eml",
        "nested_eml.attachments.depth_limit_hint": "已达深度上限",
        "nested_eml.attachments.save": "保存…",

        "nested_eml.raw.search_placeholder": "检索原始 RFC 5322 源码…",
        "nested_eml.raw.copy": "复制源码",
        "nested_eml.raw.no_matches": "未找到包含“%@”的源码行。",

        "nested_eml.action.back": "返回上一层",
        "nested_eml.action.copy_markdown": "复制 Markdown 摘要",
        "nested_eml.action.export_eml": "导出 .eml…",
        "nested_eml.action.close": "关闭",

        "nested_eml.save_panel.export_eml": "导出 .eml 邮件",
        "nested_eml.save_panel.save_attachment": "安全保存内嵌附件",

        "nested_eml.feedback.copied_markdown": "已复制 Markdown 摘要到剪贴板",
        "nested_eml.feedback.copied_header": "已复制邮件头“%@”到剪贴板",
        "nested_eml.feedback.copied_raw": "已复制原始 RFC 5322 源码",
        "nested_eml.feedback.saved_file": "已安全保存 %1$@（%2$@）",
        "nested_eml.feedback.save_failed": "保存文件失败：%@",

        "nested_eml.md.file": "文件名",
        "nested_eml.md.depth": "嵌套层级",
        "nested_eml.md.size": "大小",
        "nested_eml.md.privacy": "安全与隐私",
        "nested_eml.md.auth": "认证结果",
        "nested_eml.md.punycode": "可疑 Punycode 域名",
        "nested_eml.md.attachments": "内嵌附件",
        "nested_eml.md.body": "安全正文预览",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
