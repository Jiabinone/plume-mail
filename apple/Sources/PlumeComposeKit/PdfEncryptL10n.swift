import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Compose PDF Password Encryption & Leak Guard.
public enum PdfEncryptL10n: Sendable {
    public static let enTable: [String: String] = [
        "pdf_encrypt.chip.action": "Encrypt PDF",
        "pdf_encrypt.chip.locked": "PDF Locked",
        "pdf_encrypt.chip.leak_alert": "Password Leak",
        "pdf_encrypt.chip.compact": "Lock",
        "pdf_encrypt.chip.help": "Password-protect attached PDFs, lock print/copy permissions, and guard against leaking passwords in the email",
        "pdf_encrypt.popover.title": "PDF Encryption & Guard",
        "pdf_encrypt.popover.subtitle": "Password lock & anti-leak guard",
        "pdf_encrypt.popover.subtitle_locked": "%lld of %lld PDF(s) encrypted",
        "pdf_encrypt.popover.empty": "Attach a PDF file to configure password encryption.",
        "pdf_encrypt.target.locked_badge": "Locked",
        "pdf_encrypt.target.unencrypted_badge": "Plaintext",
        "pdf_encrypt.password.label": "Open Password",
        "pdf_encrypt.password.placeholder": "Enter at least 6 characters…",
        "pdf_encrypt.password.show_help": "Show password",
        "pdf_encrypt.password.hide_help": "Hide password",
        "pdf_encrypt.generate.passphrase": "Passphrase",
        "pdf_encrypt.generate.token": "Random Token",
        "pdf_encrypt.strength.label": "Strength",
        "pdf_encrypt.strength.weak": "Weak",
        "pdf_encrypt.strength.fair": "Fair",
        "pdf_encrypt.strength.good": "Good",
        "pdf_encrypt.strength.strong": "Strong",
        "pdf_encrypt.strength.min_hint": "Minimum 6 characters required",
        "pdf_encrypt.permissions.label": "Recipient Permissions",
        "pdf_encrypt.permissions.allow_printing": "Allow printing",
        "pdf_encrypt.permissions.allow_copying": "Allow copying text & images",
        "pdf_encrypt.permissions.owner_auto_note": "A separate random owner password is auto-generated to lock permissions.",
        "pdf_encrypt.oob.tip": "Send the password separately via Signal, iMessage, or SMS — never inside this email.",
        "pdf_encrypt.action.copy_password": "Copy Password Only",
        "pdf_encrypt.action.copied_password": "Copied",
        "pdf_encrypt.action.encrypt": "Encrypt & Lock",
        "pdf_encrypt.action.reencrypt": "Re-encrypt",
        "pdf_encrypt.action.encrypting": "Encrypting…",
        "pdf_encrypt.result.verified": "Verified Encrypted",
        "pdf_encrypt.result.print_allowed": "Print ON",
        "pdf_encrypt.result.print_locked": "Print OFF",
        "pdf_encrypt.result.copy_allowed": "Copy ON",
        "pdf_encrypt.result.copy_locked": "Copy OFF",
        "pdf_encrypt.result.size_delta": "%@ (%@)",
        "pdf_encrypt.feedback.success": "Encrypted & verified · %@",
        "pdf_encrypt.feedback.copied": "Password copied — share out-of-band",
        "pdf_encrypt.leak.title": "Password Leak Risk",
        "pdf_encrypt.leak.banner_single": "Warning: The password for \"%@\" appears in your %@. Remove it before sending and share via another channel.",
        "pdf_encrypt.leak.banner_multi": "Warning: Passwords for %lld encrypted PDFs appear in this email (%@). Remove them before sending.",
        "pdf_encrypt.leak.location.subject": "subject",
        "pdf_encrypt.leak.location.body": "body",
        "pdf_encrypt.leak.location.subject_and_body": "subject & body",
        "pdf_encrypt.error.invalid_pdf": "Selected attachment is not a valid readable PDF.",
        "pdf_encrypt.error.already_encrypted": "This PDF is already password-encrypted.",
        "pdf_encrypt.error.empty_password": "Enter an open password before encrypting.",
        "pdf_encrypt.error.password_too_short": "Password must be at least 6 characters.",
        "pdf_encrypt.error.write_failed": "Failed to write encrypted PDF data.",
        "pdf_encrypt.error.verification_failed": "Encrypted PDF failed lock verification.",
        "pdf_encrypt.error.source_unavailable": "Original PDF source bytes are unavailable.",
        "pdf_encrypt.error.upload_failed": "Failed to upload encrypted PDF: %@",
        "pdf_encrypt.demo.pdf_filename": "Tax-Return-2026-Confidential.pdf",
    ]

    public static let zhHansTable: [String: String] = [
        "pdf_encrypt.chip.action": "PDF 加密",
        "pdf_encrypt.chip.locked": "PDF 已加密",
        "pdf_encrypt.chip.leak_alert": "口令外泄风险",
        "pdf_encrypt.chip.compact": "加密",
        "pdf_encrypt.chip.help": "为 PDF 附件设置打开密码、锁定打印/复制权限，并防密码同信外泄",
        "pdf_encrypt.popover.title": "PDF 加密与权限锁",
        "pdf_encrypt.popover.subtitle": "密码保护与防同信外泄护栏",
        "pdf_encrypt.popover.subtitle_locked": "已加密 %lld / %lld 个 PDF",
        "pdf_encrypt.popover.empty": "请先添加 PDF 附件以配置密码加密。",
        "pdf_encrypt.target.locked_badge": "已锁定",
        "pdf_encrypt.target.unencrypted_badge": "未加密",
        "pdf_encrypt.password.label": "打开密码",
        "pdf_encrypt.password.placeholder": "输入至少 6 位密码…",
        "pdf_encrypt.password.show_help": "显示密码",
        "pdf_encrypt.password.hide_help": "隐藏密码",
        "pdf_encrypt.generate.passphrase": "随机口令",
        "pdf_encrypt.generate.token": "随机密钥",
        "pdf_encrypt.strength.label": "口令强度",
        "pdf_encrypt.strength.weak": "弱",
        "pdf_encrypt.strength.fair": "中",
        "pdf_encrypt.strength.good": "良",
        "pdf_encrypt.strength.strong": "强",
        "pdf_encrypt.strength.min_hint": "至少需要 6 位字符",
        "pdf_encrypt.permissions.label": "收件人权限控制",
        "pdf_encrypt.permissions.allow_printing": "允许打印",
        "pdf_encrypt.permissions.allow_copying": "允许复制文本与图片",
        "pdf_encrypt.permissions.owner_auto_note": "将自动生成独立高强度所有者密钥以锁定上述权限。",
        "pdf_encrypt.oob.tip": "请通过微信、短信、Signal 等带外渠道单独发送密码，切勿写入本邮件。",
        "pdf_encrypt.action.copy_password": "仅复制密码",
        "pdf_encrypt.action.copied_password": "已复制",
        "pdf_encrypt.action.encrypt": "加密并锁定",
        "pdf_encrypt.action.reencrypt": "重新加密",
        "pdf_encrypt.action.encrypting": "正在加密…",
        "pdf_encrypt.result.verified": "已校验加密",
        "pdf_encrypt.result.print_allowed": "允许打印",
        "pdf_encrypt.result.print_locked": "禁止打印",
        "pdf_encrypt.result.copy_allowed": "允许复制",
        "pdf_encrypt.result.copy_locked": "禁止复制",
        "pdf_encrypt.result.size_delta": "%@ (%@)",
        "pdf_encrypt.feedback.success": "已加密并校验 · %@",
        "pdf_encrypt.feedback.copied": "已复制密码，请通过其他渠道发送",
        "pdf_encrypt.leak.title": "检测到密码同信外泄风险",
        "pdf_encrypt.leak.banner_single": "警告：“%@”的加密密码出现在邮件%@中！请删除后再发送，并改用其他渠道告知收件人。",
        "pdf_encrypt.leak.banner_multi": "警告：有 %lld 个加密 PDF 的密码出现在本邮件%@中！请移除后再发送。",
        "pdf_encrypt.leak.location.subject": "主题",
        "pdf_encrypt.leak.location.body": "正文",
        "pdf_encrypt.leak.location.subject_and_body": "主题与正文",
        "pdf_encrypt.error.invalid_pdf": "所选附件不是有效的可读 PDF 文件。",
        "pdf_encrypt.error.already_encrypted": "该 PDF 文件已加密，无法重复加密。",
        "pdf_encrypt.error.empty_password": "请先输入打开密码。",
        "pdf_encrypt.error.password_too_short": "密码长度至少为 6 位字符。",
        "pdf_encrypt.error.write_failed": "写入加密 PDF 数据失败。",
        "pdf_encrypt.error.verification_failed": "加密后的 PDF 未通过锁定校验。",
        "pdf_encrypt.error.source_unavailable": "无法读取 PDF 原始文件数据。",
        "pdf_encrypt.error.upload_failed": "上传加密 PDF 失败：%@",
        "pdf_encrypt.demo.pdf_filename": "2026年度税务申报表-机密.pdf",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = AppLanguage.from(code: localeCode) == .zhHans
            ? Locale(identifier: "zh_Hans")
            : Locale(identifier: "en_US_POSIX")
        return String(format: template, locale: locale, arguments: args)
    }
}
