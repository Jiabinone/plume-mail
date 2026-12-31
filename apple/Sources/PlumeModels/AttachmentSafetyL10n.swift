import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// offline attachment safety checks, risk badges, and confirmation alerts.
public enum AttachmentSafetyL10n: Sendable {
    public static let enTable: [String: String] = [
        "attachment_safety.level.safe": "Verified Safe",
        "attachment_safety.level.caution": "Use Caution",
        "attachment_safety.level.high_risk": "High Risk",

        "attachment_safety.badge.safe": "Safe",
        "attachment_safety.badge.caution": "Caution",
        "attachment_safety.badge.high_risk": "High Risk",

        "attachment_safety.banner.safe_title": "No known attachment risks detected",
        "attachment_safety.banner.caution_title": "Review attachment before opening",
        "attachment_safety.banner.high_risk_title": "High-risk attachment requires confirmation",
        "attachment_safety.banner.safe_subtitle": "Offline check verified filename, real extension, and declared MIME type.",
        "attachment_safety.banner.extension_label": "Real Ext",
        "attachment_safety.banner.extension_none": "None",
        "attachment_safety.banner.mime_label": "MIME",
        "attachment_safety.banner.sanitized_name_label": "Sanitized Name",

        "attachment_safety.reason.bidi_override.title": "Hidden Unicode Direction Spoofing",
        "attachment_safety.reason.bidi_override.detail": "Filename contains invisible bidirectional control characters (e.g. RTLO) that can disguise the true extension.",
        "attachment_safety.reason.double_extension.title": "Double Extension Disguise",
        "attachment_safety.reason.double_extension.detail": "Uses a decoy document or image extension before a dangerous final extension.",
        "attachment_safety.reason.executable_or_script.title": "Executable, Script, or Installer",
        "attachment_safety.reason.executable_or_script.detail": "Opening this file may run code or install software on your Mac.",
        "attachment_safety.reason.macro_enabled_document.title": "Macro-Enabled Office Document",
        "attachment_safety.reason.macro_enabled_document.detail": "Macro-enabled files can execute embedded scripts if macros are enabled.",
        "attachment_safety.reason.archive_container.title": "Archive or Disk Image Container",
        "attachment_safety.reason.archive_container.detail": "Compressed archives and disk images can conceal nested executables; inspect contents before running.",
        "attachment_safety.reason.active_web_content.title": "Active Web / SVG Content",
        "attachment_safety.reason.active_web_content.detail": "Standalone HTML or SVG files can run embedded scripts or render deceptive phishing forms.",
        "attachment_safety.reason.mime_mismatch.title": "MIME & Extension Mismatch",
        "attachment_safety.reason.mime_mismatch.detail": "Declared content type conflicts with the actual file extension, a common spoofing tactic.",

        "attachment_safety.alert.title": "Open High-Risk Attachment?",
        "attachment_safety.alert.message": "\"%@\" (real extension: %@) was flagged as high risk:\n\n%@",
        "attachment_safety.alert.cancel": "Cancel",
        "attachment_safety.alert.open_anyway": "Open Anyway",

        "attachment_safety.tooltip.with_risk": "%@ — %@ (%@)",
    ]

    public static let zhHansTable: [String: String] = [
        "attachment_safety.level.safe": "安全体检通过",
        "attachment_safety.level.caution": "谨慎打开",
        "attachment_safety.level.high_risk": "高危附件",

        "attachment_safety.badge.safe": "安全",
        "attachment_safety.badge.caution": "注意",
        "attachment_safety.badge.high_risk": "高危",

        "attachment_safety.banner.safe_title": "未检测到常见附件风险",
        "attachment_safety.banner.caution_title": "打开前请核实此附件来源",
        "attachment_safety.banner.high_risk_title": "已拦截高危附件直接打开",
        "attachment_safety.banner.safe_subtitle": "已完成本地文件名、真实扩展名与 MIME 类型一致性检查。",
        "attachment_safety.banner.extension_label": "真实扩展名",
        "attachment_safety.banner.extension_none": "无扩展名",
        "attachment_safety.banner.mime_label": "MIME",
        "attachment_safety.banner.sanitized_name_label": "净化后文件名",

        "attachment_safety.reason.bidi_override.title": "隐藏双向字符伪装",
        "attachment_safety.reason.bidi_override.detail": "文件名包含不可见的 Unicode 双向控制字符（如 RTLO），可能用于反转并伪装真实扩展名。",
        "attachment_safety.reason.double_extension.title": "双扩展名伪装",
        "attachment_safety.reason.double_extension.detail": "文件名在危险扩展名前拼接了文档或图片扩展名以迷惑收件人。",
        "attachment_safety.reason.executable_or_script.title": "可执行程序、脚本或安装包",
        "attachment_safety.reason.executable_or_script.detail": "打开此类文件可能直接在 Mac 上执行代码或触发软件安装。",
        "attachment_safety.reason.macro_enabled_document.title": "含宏 Office 文档",
        "attachment_safety.reason.macro_enabled_document.detail": "此类文档可能包含可执行的宏脚本，请在信任发件人后再启用宏。",
        "attachment_safety.reason.archive_container.title": "压缩包或磁盘镜像容器",
        "attachment_safety.reason.archive_container.detail": "压缩归档或镜像内可能包含隐藏的可执行文件，解压后请先核验内容。",
        "attachment_safety.reason.active_web_content.title": "可执行脚本的网页或 SVG 文件",
        "attachment_safety.reason.active_web_content.detail": "独立的 HTML 或 SVG 附件可能包含嵌入式脚本或仿冒登录页面。",
        "attachment_safety.reason.mime_mismatch.title": "MIME 与扩展名严重不匹配",
        "attachment_safety.reason.mime_mismatch.detail": "附件声明的 MIME 类型与真实文件扩展名冲突，常见于恶意文件伪装。",

        "attachment_safety.alert.title": "确认打开高危附件？",
        "attachment_safety.alert.message": "「%@」（真实扩展名：%@）被识别为高危附件：\n\n%@",
        "attachment_safety.alert.cancel": "取消",
        "attachment_safety.alert.open_anyway": "仍要打开",

        "attachment_safety.tooltip.with_risk": "%@ — %@（%@）",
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
