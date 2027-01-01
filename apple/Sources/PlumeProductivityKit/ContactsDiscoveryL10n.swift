import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Contacts 2.0 Frequent Senders Discovery & Domain VIP Groups.
public enum ContactsDiscoveryL10n: Sendable {
    public static let enTable: [String: String] = [
        "contacts.mode.directory": "Directory",
        "contacts.mode.discover": "Discover",
        "contacts.mode.domains": "Domains",
        "contacts.mode.groups": "Groups",

        "contacts.discover.header": "Frequent Unsaved Senders",
        "contacts.discover.subtitle": "Real human correspondents from your mailbox, filtering out automated & no-reply senders.",
        "contacts.discover.messages_one": "1 message",
        "contacts.discover.messages_many": "%lld messages",
        "contacts.discover.unread_badge": "%lld unread",
        "contacts.discover.action.save": "Save",
        "contacts.discover.action.save_vip": "Save & VIP",
        "contacts.discover.empty.title": "All frequent senders saved",
        "contacts.discover.empty.subtitle": "Every regular human correspondent from your loaded mail is already in your directory.",
        "contacts.discover.feedback.saved": "Saved %@ to contacts.",
        "contacts.discover.feedback.saved_vip": "Saved %@ and promoted to VIP.",

        "contacts.domains.header": "Organization & Personal Domains",
        "contacts.domains.subtitle": "Organization domains appear first so you can promote an entire team to VIP in one click.",
        "contacts.domains.personal_bucket": "Personal Email",
        "contacts.domains.member_count_one": "1 contact",
        "contacts.domains.member_count_many": "%lld contacts",
        "contacts.domains.vip_ratio": "%1$lld / %2$lld VIP",
        "contacts.domains.uses_one": "1 message",
        "contacts.domains.uses_many": "%lld messages",
        "contacts.domains.promote_all": "Promote All to VIP",
        "contacts.domains.all_vip": "All VIP",
        "contacts.domains.empty.title": "No domain groups yet",
        "contacts.domains.empty.subtitle": "Save or discover contacts to group teammates by organization domain and personal email.",
        "contacts.domains.feedback.promoted_all": "Promoted %1$lld contacts at @%2$@ to VIP.",
        "contacts.domains.feedback.promoted_personal": "Promoted %lld personal email contacts to VIP.",
    ]

    public static let zhHansTable: [String: String] = [
        "contacts.mode.directory": "通讯录",
        "contacts.mode.discover": "发现联系人",
        "contacts.mode.domains": "域名分组",
        "contacts.mode.groups": "快捷群组",

        "contacts.discover.header": "高频未收录发件人",
        "contacts.discover.subtitle": "自动从已加载邮件中发现高频真实往来发件人，已过滤通知与 noreply 地址。",
        "contacts.discover.messages_one": "1 封往来",
        "contacts.discover.messages_many": "%lld 封往来",
        "contacts.discover.unread_badge": "%lld 封未读",
        "contacts.discover.action.save": "收录",
        "contacts.discover.action.save_vip": "收录并设为 VIP",
        "contacts.discover.empty.title": "高频发件人均已收录",
        "contacts.discover.empty.subtitle": "当前已加载邮件中的高频真实发件人均已保存在通讯录中。",
        "contacts.discover.feedback.saved": "已将 %@ 收录到通讯录。",
        "contacts.discover.feedback.saved_vip": "已收录 %@ 并设为 VIP。",

        "contacts.domains.header": "组织域名与个人邮箱分组",
        "contacts.domains.subtitle": "优先展示组织域名，支持一键将同域团队成员批量提权为 VIP。",
        "contacts.domains.personal_bucket": "个人邮箱",
        "contacts.domains.member_count_one": "1 位联系人",
        "contacts.domains.member_count_many": "%lld 位联系人",
        "contacts.domains.vip_ratio": "%1$lld / %2$lld VIP",
        "contacts.domains.uses_one": "1 次往来",
        "contacts.domains.uses_many": "%lld 次往来",
        "contacts.domains.promote_all": "全部设为 VIP",
        "contacts.domains.all_vip": "已全员 VIP",
        "contacts.domains.empty.title": "暂无域名分组",
        "contacts.domains.empty.subtitle": "收录或发现联系人后，此处会按组织域名与个人邮箱自动分组。",
        "contacts.domains.feedback.promoted_all": "已将 @%2$@ 的 %1$lld 位联系人批量设为 VIP。",
        "contacts.domains.feedback.promoted_personal": "已将 %lld 位个人邮箱联系人批量设为 VIP。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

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
