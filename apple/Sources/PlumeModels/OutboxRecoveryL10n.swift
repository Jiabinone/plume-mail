import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Outbox Failed-Delivery Diagnostics & Recovery Console.
public enum OutboxRecoveryL10n: Sendable {
    public static let enTable: [String: String] = [
        "outbox.recovery.banner.title": "%lld failed",
        "outbox.recovery.banner.retry_all": "Retry All",
        "outbox.recovery.banner.retrying": "Retrying…",
        "outbox.recovery.card.title": "Delivery Failed",
        "outbox.recovery.card.attempts": "Attempts: %lld",
        "outbox.recovery.card.show_raw_error": "Show technical error",
        "outbox.recovery.card.hide_raw_error": "Hide technical error",
        "outbox.recovery.action.retry": "Retry Send",
        "outbox.recovery.action.restore_draft": "Restore to Draft",
        "outbox.recovery.action.discard": "Discard",
        "outbox.recovery.action.cancel": "Cancel",
        "outbox.recovery.discard_confirm.title": "Discard Failed Send?",
        "outbox.recovery.discard_confirm.message": "This removes the unsent message permanently. Restore it to Draft first if you want to keep a copy.",
        "outbox.recovery.discard_confirm.confirm": "Discard Permanently",
        "outbox.recovery.toast.retried": "Message re-queued for sending",
        "outbox.recovery.toast.retried_all": "Re-queued %lld failed messages",
        "outbox.recovery.toast.retried_partial": "Re-queued %lld of %lld messages",
        "outbox.recovery.toast.discarded": "Failed message discarded",
        "outbox.recovery.toast.restored_draft": "Restored to Drafts",
        "outbox.recovery.category.authentication.title": "Authentication Failed",
        "outbox.recovery.category.authentication.hint": "Your account credentials or OAuth token may have expired. Reconnect the account in Settings → Accounts, then retry sending.",
        "outbox.recovery.category.network_timeout.title": "Network Timeout",
        "outbox.recovery.category.network_timeout.hint": "The mail server did not respond in time. Once your connection is stable, it is safe to retry now.",
        "outbox.recovery.category.recipient_rejected.title": "Recipient Rejected",
        "outbox.recovery.category.recipient_rejected.hint": "The destination server rejected one or more addresses. Restore to Draft to verify the recipient list before resending.",
        "outbox.recovery.category.message_too_large.title": "Message Too Large",
        "outbox.recovery.category.message_too_large.hint": "The message or attachments exceed the server size limit. Restore to Draft to shrink or remove attachments.",
        "outbox.recovery.category.rate_limited.title": "Rate Limited",
        "outbox.recovery.category.rate_limited.hint": "The mail provider temporarily throttled sending for this account. Wait a few minutes before retrying.",
        "outbox.recovery.category.server_temporary.title": "Temporary Server Error",
        "outbox.recovery.category.server_temporary.hint": "The remote mail server reported a transient error. It is generally safe to retry shortly.",
        "outbox.recovery.category.unknown.title": "Delivery Error",
        "outbox.recovery.category.unknown.hint": "Review the technical error below. You can retry sending or restore this message to Drafts.",
    ]

    public static let zhHansTable: [String: String] = [
        "outbox.recovery.banner.title": "%lld 封失败",
        "outbox.recovery.banner.retry_all": "全部重试",
        "outbox.recovery.banner.retrying": "重试中…",
        "outbox.recovery.card.title": "发送失败诊断",
        "outbox.recovery.card.attempts": "已尝试 %lld 次",
        "outbox.recovery.card.show_raw_error": "展开原始错误",
        "outbox.recovery.card.hide_raw_error": "收起原始错误",
        "outbox.recovery.action.retry": "重试发送",
        "outbox.recovery.action.restore_draft": "恢复为草稿",
        "outbox.recovery.action.discard": "丢弃",
        "outbox.recovery.action.cancel": "取消",
        "outbox.recovery.discard_confirm.title": "丢弃失败的发送记录？",
        "outbox.recovery.discard_confirm.message": "此操作将永久删除这封未发出的邮件。如需保留内容，请先点击「恢复为草稿」。",
        "outbox.recovery.discard_confirm.confirm": "永久丢弃",
        "outbox.recovery.toast.retried": "已重新加入发送队列",
        "outbox.recovery.toast.retried_all": "已重新排队 %lld 封失败邮件",
        "outbox.recovery.toast.retried_partial": "已重新排队 %lld / %lld 封邮件",
        "outbox.recovery.toast.discarded": "已丢弃失败邮件",
        "outbox.recovery.toast.restored_draft": "已恢复至草稿箱",
        "outbox.recovery.category.authentication.title": "身份验证失败",
        "outbox.recovery.category.authentication.hint": "账号密码或 OAuth 授权令牌可能已过期。请前往「设置 → 账号」重新授权连接后重试发送。",
        "outbox.recovery.category.network_timeout.title": "网络连接超时",
        "outbox.recovery.category.network_timeout.hint": "邮件服务器未能及时响应。确认网络恢复稳定后，可直接安全重试发送。",
        "outbox.recovery.category.recipient_rejected.title": "收件人被拒收",
        "outbox.recovery.category.recipient_rejected.hint": "目标服务器拒收了部分收件地址。请先「恢复为草稿」核对收件人拼写后再发送。",
        "outbox.recovery.category.message_too_large.title": "邮件体积超限",
        "outbox.recovery.category.message_too_large.hint": "邮件正文或附件超出服务器大小限制。请「恢复为草稿」压缩或移除部分附件。",
        "outbox.recovery.category.rate_limited.title": "触发发送限流",
        "outbox.recovery.category.rate_limited.hint": "邮件服务商暂时限制了该账号的发信频率，请稍等几分钟后再重试。",
        "outbox.recovery.category.server_temporary.title": "服务器临时错误",
        "outbox.recovery.category.server_temporary.hint": "远端邮件服务器返回了暂时性故障，通常稍后重试即可成功。",
        "outbox.recovery.category.unknown.title": "投递异常",
        "outbox.recovery.category.unknown.hint": "请查看下方原始错误详情，可选择重试发送或将其恢复至草稿箱。",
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

    public static func failureSummary(count: Int, localeCode: String) -> String {
        format("outbox.recovery.banner.title", localeCode: localeCode, Int64(count))
    }

    public static func technicalDetails(from rawError: String?) -> String? {
        guard let details = rawError?.trimmingCharacters(in: .whitespacesAndNewlines), !details.isEmpty else {
            return nil
        }
        return details
    }
}
