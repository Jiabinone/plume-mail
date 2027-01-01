import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the OTP Vault Live Command Bar, hero countdown card, filters, and hygiene actions.
public enum OtpVaultL10n: Sendable {
    public static let enTable: [String: String] = [
        "otp.vault.hero.eyebrow": "LATEST ACTIVE CODE",
        "otp.vault.hero.copy": "Copy",
        "otp.vault.hero.copied": "Copied",
        "otp.vault.hero.copy_help": "Copy verification code to clipboard",
        "otp.vault.hero.copy_and_archive_help": "Copy verification code and archive this email",
        "otp.vault.hero.no_active_title": "No active codes right now",
        "otp.vault.hero.no_active_subtitle": "All codes below have expired. Clean up expired emails to keep your vault tidy.",
        "otp.vault.fresh.minutes_left": "%lldm left",
        "otp.vault.fresh.expiring_soon": "<1m left",
        "otp.vault.recent.just_now": "Just now",
        "otp.vault.recent.minutes_ago": "%lldm ago",
        "otp.vault.expired.badge": "Expired",
        "otp.vault.row.new": "New",
        "otp.vault.row.new.accessibility": "New verification email",
        "otp.vault.row.recent": "Recent",
        "otp.vault.row.recent.accessibility": "Recent verification email",
        "otp.vault.row.older": "Older",
        "otp.vault.row.older.accessibility": "Older verification email",
        "otp.vault.filter.all": "All",
        "otp.vault.filter.active": "Active",
        "otp.vault.filter.expired": "Expired",
        "otp.vault.sort.active_first": "Active First",
        "otp.vault.sort.newest": "Newest",
        "otp.vault.sort.tooltip": "Switch verification code sort order",
        "otp.vault.auto_archive": "Auto-archive",
        "otp.vault.auto_archive_help": "Automatically mark read and archive after copying a code",
        "otp.vault.clean_expired": "Clean Expired (%lld)",
        "otp.vault.clean_expired_help": "Mark all expired verification emails as read and archive them",
        "otp.vault.filtered_empty.title": "No %@ verification codes",
        "otp.vault.filtered_empty.subtitle": "Switch back to All to inspect your remaining verification codes.",
        "otp.vault.filtered_empty.show_all": "Show All",
        "otp.vault.empty.title": "No verification codes",
        "otp.vault.empty.subtitle": "Incoming one-time passcodes and login codes will appear here automatically.",
    ]

    public static let zhHansTable: [String: String] = [
        "otp.vault.hero.eyebrow": "最新有效验证码",
        "otp.vault.hero.copy": "复制",
        "otp.vault.hero.copied": "已复制",
        "otp.vault.hero.copy_help": "复制验证码到剪贴板",
        "otp.vault.hero.copy_and_archive_help": "复制验证码并自动归档该邮件",
        "otp.vault.hero.no_active_title": "当前暂无有效验证码",
        "otp.vault.hero.no_active_subtitle": "列表中的验证码均已过期，可一键清理保持收件箱整洁。",
        "otp.vault.fresh.minutes_left": "剩余 %lld 分钟",
        "otp.vault.fresh.expiring_soon": "不足 1 分钟",
        "otp.vault.recent.just_now": "刚刚",
        "otp.vault.recent.minutes_ago": "%lld 分钟前",
        "otp.vault.expired.badge": "已过期",
        "otp.vault.row.new": "新到",
        "otp.vault.row.new.accessibility": "新收到的验证码邮件",
        "otp.vault.row.recent": "近期",
        "otp.vault.row.recent.accessibility": "近期收到的验证码邮件",
        "otp.vault.row.older": "较早",
        "otp.vault.row.older.accessibility": "较早收到的验证码邮件",
        "otp.vault.filter.all": "全部",
        "otp.vault.filter.active": "有效",
        "otp.vault.filter.expired": "已过期",
        "otp.vault.sort.active_first": "有效优先",
        "otp.vault.sort.newest": "最新接收",
        "otp.vault.sort.tooltip": "切换验证码排序方式",
        "otp.vault.auto_archive": "复制后归档",
        "otp.vault.auto_archive_help": "复制验证码后自动标为已读并归档邮件",
        "otp.vault.clean_expired": "清理已过期 (%lld)",
        "otp.vault.clean_expired_help": "将所有已过期验证码邮件标为已读并归档",
        "otp.vault.filtered_empty.title": "暂无「%@」验证码",
        "otp.vault.filtered_empty.subtitle": "可切换回「全部」查看其余验证码邮件。",
        "otp.vault.filtered_empty.show_all": "查看全部",
        "otp.vault.empty.title": "暂无验证码邮件",
        "otp.vault.empty.subtitle": "收到的登录与安全验证码邮件将自动归集到此处。",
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
