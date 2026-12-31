import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the local PII & Secret Redaction Studio (`MessageRedactionEngine` and `MessageRedactionSheetView`).
public enum MessageRedactionL10n: Sendable {
    public static let enTable: [String: String] = [
        "redaction.menu.title": "Redact & Share…",

        "redaction.sheet.title": "Privacy Redaction Studio",
        "redaction.sheet.subtitle": "100% local scan — mask sensitive data before sharing or forwarding.",
        "redaction.sheet.close": "Done",

        "redaction.summary.detected_and_active": "%lld detected · %lld masked",
        "redaction.summary.clean_title": "No sensitive data detected",
        "redaction.summary.clean_subtitle": "Subject and message body appear clean for sharing or forwarding.",

        "redaction.category.secret": "API Keys & Tokens",
        "redaction.category.otp_code": "OTP Codes",
        "redaction.category.payment_card": "Payment Cards",
        "redaction.category.phone": "Phone Numbers",
        "redaction.category.email": "Email Addresses",
        "redaction.category.government_id": "Gov IDs / SSN",
        "redaction.category.ip_address": "IPv4 Addresses",

        "redaction.style.label": "Mask Style",
        "redaction.style.labeled_tag": "Tagged",
        "redaction.style.bullets": "Bullets",
        "redaction.style.partial_last4": "Last 4",

        "redaction.preview_mode.redacted": "Redacted Preview",
        "redaction.preview_mode.original": "Highlighted Original",
        "redaction.preview.subject_label": "Subject",
        "redaction.preview.body_label": "Message Body",

        "redaction.findings.title": "Detected Items",
        "redaction.findings.count": "%lld/%lld active",
        "redaction.findings.reset_all": "Mask All",
        "redaction.findings.location_subject": "Subject",
        "redaction.findings.location_body": "Body",
        "redaction.findings.category_disabled": "Category off",

        "redaction.action.copy_markdown": "Copy Redacted Markdown",
        "redaction.action.export_markdown": "Export .md…",
        "redaction.action.safe_forward": "Safe Forward",

        "redaction.toast.copied_markdown": "Copied redacted Markdown to clipboard",
        "redaction.toast.saved_markdown": "Saved redacted Markdown: %@",
        "redaction.toast.export_failed": "Export failed: %@",
        "redaction.toast.safe_forward_ready": "Opened Compose with redacted content",

        "redaction.markdown.from": "From",
        "redaction.markdown.to": "To",
        "redaction.markdown.cc": "Cc",
        "redaction.markdown.date": "Date",
        "redaction.markdown.labels": "Labels",
        "redaction.markdown.redacted_note": "Redacted locally by Plume Mail",
        "redaction.forward.header": "---------- Forwarded message ----------\nFrom: %@\nDate: %@\nSubject: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "redaction.menu.title": "隐私脱敏分享…",

        "redaction.sheet.title": "隐私脱敏工作室",
        "redaction.sheet.subtitle": "纯本地离线识别 — 分享或转发前自动打码敏感信息。",
        "redaction.sheet.close": "完成",

        "redaction.summary.detected_and_active": "识别 %lld 项 · 已脱敏 %lld 项",
        "redaction.summary.clean_title": "未检测到敏感信息",
        "redaction.summary.clean_subtitle": "当前邮件主题与正文未发现常见敏感凭据或个人隐私，可安全分享。",

        "redaction.category.secret": "密钥与令牌",
        "redaction.category.otp_code": "验证码",
        "redaction.category.payment_card": "银行卡号",
        "redaction.category.phone": "手机/电话",
        "redaction.category.email": "邮箱地址",
        "redaction.category.government_id": "身份证/SSN",
        "redaction.category.ip_address": "IPv4 地址",

        "redaction.style.label": "打码样式",
        "redaction.style.labeled_tag": "类型标签",
        "redaction.style.bullets": "星点遮罩",
        "redaction.style.partial_last4": "保留末四位",

        "redaction.preview_mode.redacted": "脱敏预览",
        "redaction.preview_mode.original": "原文高亮",
        "redaction.preview.subject_label": "主题",
        "redaction.preview.body_label": "正文",

        "redaction.findings.title": "敏感项清单",
        "redaction.findings.count": "已启用 %lld/%lld",
        "redaction.findings.reset_all": "全部脱敏",
        "redaction.findings.location_subject": "主题",
        "redaction.findings.location_body": "正文",
        "redaction.findings.category_disabled": "类别已关",

        "redaction.action.copy_markdown": "复制脱敏 Markdown",
        "redaction.action.export_markdown": "导出 .md…",
        "redaction.action.safe_forward": "安全转发",

        "redaction.toast.copied_markdown": "已复制脱敏 Markdown 到剪贴板",
        "redaction.toast.saved_markdown": "已保存脱敏 Markdown：%@",
        "redaction.toast.export_failed": "导出失败：%@",
        "redaction.toast.safe_forward_ready": "已在写信窗口填入脱敏内容",

        "redaction.markdown.from": "发件人",
        "redaction.markdown.to": "收件人",
        "redaction.markdown.cc": "抄送",
        "redaction.markdown.date": "时间",
        "redaction.markdown.labels": "标签",
        "redaction.markdown.redacted_note": "已由 Plume Mail 本地脱敏",
        "redaction.forward.header": "---------- 转发邮件 ----------\n发件人：%@\n时间：%@\n主题：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
