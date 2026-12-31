import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Sender Dossier 2.0 (relationship cadence, organization colleagues, private notes, and Markdown brief).
public enum SenderRelationshipL10n: Sendable {
    public static let enTable: [String: String] = [
        "dossier.cadence.frequent": "Frequent",
        "dossier.cadence.active": "Active",
        "dossier.cadence.occasional": "Occasional",
        "dossier.cadence.first_contact": "First Contact",

        "dossier.intel.copy_brief": "Copy Brief",
        "dossier.intel.copied_brief": "Copied",
        "dossier.intel.copy_brief_help": "Copy sender relationship brief as Markdown",
        "dossier.intel.unread_rate": "%lld%% unread",
        "dossier.intel.attachment_rate": "%lld%% w/ files",
        "dossier.intel.last_seen": "Last %@",
        "dossier.intel.first_seen": "Since %@",

        "dossier.org.title": "Colleagues at @%@",
        "dossier.org.filter_domain": "Filter @%@",
        "dossier.org.filter_domain_help": "Filter all messages from @%@",
        "dossier.org.filter_colleague_help": "Filter messages from %@",
        "dossier.org.empty": "No other colleagues seen yet",

        "dossier.notes.title": "Private Note",
        "dossier.notes.local_only": "Local only",
        "dossier.notes.placeholder": "Add role, preferences, or context (never sent)...",
        "dossier.notes.save": "Save",
        "dossier.notes.clear": "Clear",
        "dossier.notes.saved": "Saved locally",
        "dossier.notes.cleared": "Cleared",

        "dossier.brief.heading": "Sender Brief",
        "dossier.brief.email": "Email",
        "dossier.brief.vip": "VIP",
        "dossier.brief.yes": "Yes",
        "dossier.brief.no": "No",
        "dossier.brief.cadence": "Cadence",
        "dossier.brief.messages": "Messages",
        "dossier.brief.unread_ratio": "Unread Ratio",
        "dossier.brief.attachment_ratio": "Attachment Ratio",
        "dossier.brief.organization": "Organization",
        "dossier.brief.colleagues": "Known Colleagues",
        "dossier.brief.private_note": "Private Note",
    ]

    public static let zhHansTable: [String: String] = [
        "dossier.cadence.frequent": "高频往来",
        "dossier.cadence.active": "活跃联系",
        "dossier.cadence.occasional": "偶尔联系",
        "dossier.cadence.first_contact": "首次往来",

        "dossier.intel.copy_brief": "复制速览",
        "dossier.intel.copied_brief": "已复制",
        "dossier.intel.copy_brief_help": "将发件人关系速览复制为 Markdown",
        "dossier.intel.unread_rate": "%lld%% 未读",
        "dossier.intel.attachment_rate": "%lld%% 含附件",
        "dossier.intel.last_seen": "最近 %@",
        "dossier.intel.first_seen": "始于 %@",

        "dossier.org.title": "同域联系人 @%@",
        "dossier.org.filter_domain": "筛选 @%@",
        "dossier.org.filter_domain_help": "筛选来自 @%@ 的全部邮件",
        "dossier.org.filter_colleague_help": "筛选来自 %@ 的邮件",
        "dossier.org.empty": "暂未发现同域其他联系人",

        "dossier.notes.title": "私密备注",
        "dossier.notes.local_only": "仅存本地",
        "dossier.notes.placeholder": "记录角色、偏好或往来背景（绝不随邮件发送）…",
        "dossier.notes.save": "保存",
        "dossier.notes.clear": "清空",
        "dossier.notes.saved": "已本地保存",
        "dossier.notes.cleared": "已清空",

        "dossier.brief.heading": "发件人速览",
        "dossier.brief.email": "邮箱",
        "dossier.brief.vip": "VIP",
        "dossier.brief.yes": "是",
        "dossier.brief.no": "否",
        "dossier.brief.cadence": "往来节奏",
        "dossier.brief.messages": "往来邮件",
        "dossier.brief.unread_ratio": "未读比例",
        "dossier.brief.attachment_ratio": "附件比例",
        "dossier.brief.organization": "所属组织",
        "dossier.brief.colleagues": "同域同事",
        "dossier.brief.private_note": "私密备注",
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
