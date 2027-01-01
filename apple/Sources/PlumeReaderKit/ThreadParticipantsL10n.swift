import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Thread Participants Radar & External-Domain Strip UI.
public enum ThreadParticipantsL10n: Sendable {
    public static let enTable: [String: String] = [
        "participants.strip.count_singular": "%lld participant",
        "participants.strip.count_plural": "%lld participants",
        "participants.strip.external_badge": "%lld external",
        "participants.strip.help": "Inspect all thread participants and external domains",
        "participants.strip.accessibility": "Thread participants",
        "participants.popover.title": "Thread Participants",
        "participants.popover.subtitle_count": "%lld people",
        "participants.popover.subtitle_external": "%lld external",
        "participants.popover.copy_all": "Copy All",
        "participants.popover.copied_all": "Copied",
        "participants.popover.copy_all_help": "Copy all participant email addresses",
        "participants.group.external": "External Domains",
        "participants.group.internal": "Internal",
        "participants.group.all": "Participants",
        "participants.role.from": "From",
        "participants.role.to": "To",
        "participants.role.cc": "CC",
        "participants.badge.vip": "VIP",
        "participants.badge.self": "You",
        "participants.badge.external": "External",
        "participants.badge.msg_count": "%lld×",
        "participants.action.copy_email": "Copy email address",
        "participants.action.copied_email": "Copied",
        "participants.action.compose_to": "Compose email to %@",
        "participants.action.filter_from": "Filter emails from %@",
        "participants.footer.external_hint": "External domains are surfaced first to prevent accidental Reply All.",
    ]

    public static let zhHansTable: [String: String] = [
        "participants.strip.count_singular": "%lld 位参与者",
        "participants.strip.count_plural": "%lld 位参与者",
        "participants.strip.external_badge": "%lld 位外部",
        "participants.strip.help": "查看会话全部参与者与外部域名预警",
        "participants.strip.accessibility": "会话参与者",
        "participants.popover.title": "会话参与者",
        "participants.popover.subtitle_count": "共 %lld 人",
        "participants.popover.subtitle_external": "%lld 位外部",
        "participants.popover.copy_all": "复制全部",
        "participants.popover.copied_all": "已复制",
        "participants.popover.copy_all_help": "复制全部参与者邮箱地址",
        "participants.group.external": "外部域名",
        "participants.group.internal": "内部成员",
        "participants.group.all": "参与者",
        "participants.role.from": "发件",
        "participants.role.to": "收件",
        "participants.role.cc": "抄送",
        "participants.badge.vip": "VIP",
        "participants.badge.self": "我",
        "participants.badge.external": "外部",
        "participants.badge.msg_count": "%lld 封",
        "participants.action.copy_email": "复制邮箱地址",
        "participants.action.copied_email": "已复制",
        "participants.action.compose_to": "给 %@ 写信",
        "participants.action.filter_from": "筛选来自 %@ 的邮件",
        "participants.footer.external_hint": "已优先置顶外部域名参与者，避免误点全部回复造成信息外泄。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }

    public static func stripCountLabel(count: Int, localeCode: String) -> String {
        let key = count == 1
            ? "participants.strip.count_singular"
            : "participants.strip.count_plural"
        return format(key, localeCode: localeCode, Int64(count))
    }

    public static func externalBadgeLabel(count: Int, localeCode: String) -> String {
        format("participants.strip.external_badge", localeCode: localeCode, Int64(count))
    }

    public static func popoverSubtitle(for summary: ThreadParticipantsSummary, localeCode: String) -> String {
        let base = format("participants.popover.subtitle_count", localeCode: localeCode, Int64(summary.totalCount))
        guard summary.hasExternalParticipants else { return base }
        let ext = format("participants.popover.subtitle_external", localeCode: localeCode, Int64(summary.externalCount))
        return "\(base) · \(ext)"
    }

    public static func roleLabel(for role: ParticipantRole, localeCode: String) -> String {
        switch role {
        case .from: string("participants.role.from", localeCode: localeCode)
        case .to: string("participants.role.to", localeCode: localeCode)
        case .cc: string("participants.role.cc", localeCode: localeCode)
        }
    }
}
