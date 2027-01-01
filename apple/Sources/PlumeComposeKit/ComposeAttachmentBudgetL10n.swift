import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the compose attachment size budget meter, safety inspector badges, and quick actions.
public enum ComposeAttachmentBudgetL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.budget.title": "Attachments",
        "compose.budget.usage": "%@ / %@",
        "compose.budget.count_single": "1 file",
        "compose.budget.count": "%lld files",
        "compose.budget.tier.healthy": "Within limit",
        "compose.budget.tier.warning": "Near 25 MB limit",
        "compose.budget.tier.exceeded": "Exceeds 25 MB limit",
        "compose.budget.strict_provider": "20 MB+ provider limit",
        "compose.budget.risk.summary_single": "1 warning",
        "compose.budget.risk.summary_plural": "%lld warnings",
        "compose.budget.risk.sensitive": "Sensitive credential",
        "compose.budget.risk.sensitive_detail": "May contain private keys, certificates, or secrets",
        "compose.budget.risk.executable": "Executable or script",
        "compose.budget.risk.executable_detail": "Often blocked by recipient mail servers",
        "compose.budget.risk.duplicate": "Duplicate filename",
        "compose.budget.risk.duplicate_detail": "Another attachment has the same filename",
        "compose.budget.sort.largest_first": "Largest First",
        "compose.budget.sort.largest_first_help": "Sort attachments by size (largest first) to trim heavy files",
        "compose.budget.clear_failed": "Clear Failed (%lld)",
        "compose.budget.clear_failed_help": "Remove failed attachment uploads",
        "compose.budget.uploading_count": "%lld uploading",
        "compose.budget.demo_badge": "Demo",
        "compose.budget.demo_upload_error": "Upload timed out",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.budget.title": "附件",
        "compose.budget.usage": "%@ / %@",
        "compose.budget.count_single": "1 个文件",
        "compose.budget.count": "%lld 个文件",
        "compose.budget.tier.healthy": "空间充足",
        "compose.budget.tier.warning": "接近 25 MB 上限",
        "compose.budget.tier.exceeded": "超出 25 MB 上限",
        "compose.budget.strict_provider": "可能超出 20 MB 邮箱限制",
        "compose.budget.risk.summary_single": "1 项提醒",
        "compose.budget.risk.summary_plural": "%lld 项提醒",
        "compose.budget.risk.sensitive": "敏感凭据文件",
        "compose.budget.risk.sensitive_detail": "可能包含私钥、证书或环境变量密钥",
        "compose.budget.risk.executable": "可执行文件或脚本",
        "compose.budget.risk.executable_detail": "收件方邮件服务器通常会拦截此类文件",
        "compose.budget.risk.duplicate": "文件名重复",
        "compose.budget.risk.duplicate_detail": "存在相同文件名的附件",
        "compose.budget.sort.largest_first": "按体积降序",
        "compose.budget.sort.largest_first_help": "按体积从大到小排序，方便快速精简大附件",
        "compose.budget.clear_failed": "清除失败 (%lld)",
        "compose.budget.clear_failed_help": "移除所有上传失败的附件",
        "compose.budget.uploading_count": "%lld 个上传中",
        "compose.budget.demo_badge": "演示",
        "compose.budget.demo_upload_error": "上传超时",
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
