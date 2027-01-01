import Foundation
import PlumeModels

public enum ComposeProductivityL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.contacts.header": "Frequent Contacts",
        "compose.contacts.count": "%lld matches",
        "compose.contacts.pinned_badge": "Pinned",
        "compose.contacts.sent_count": "%lld×",
        "compose.contacts.pin_help": "Pin favorite contact",
        "compose.contacts.unpin_help": "Unpin favorite contact",
        "compose.contacts.hint.navigate": "Navigate",
        "compose.contacts.hint.insert": "Insert",
        "compose.contacts.hint.dismiss": "Dismiss",

        "compose.recovery.title": "Recovered unsaved local draft",
        "compose.recovery.conflict_title": "Local draft differs from newer remote version",
        "compose.recovery.meta": "Saved %@ · %lld chars",
        "compose.recovery.conflict_detail": "Remote updated %@ · Local saved %@",
        "compose.recovery.preview_empty": "Recipient or subject draft ready to restore",
        "compose.recovery.restore": "Restore",
        "compose.recovery.restore_local": "Restore Local",
        "compose.recovery.discard": "Discard",
        "compose.recovery.restore_help": "Restore recovered local draft into editor",
        "compose.recovery.discard_help": "Discard local recovery snapshot",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.contacts.header": "常用联系人",
        "compose.contacts.count": "%lld 项匹配",
        "compose.contacts.pinned_badge": "已置顶",
        "compose.contacts.sent_count": "%lld次",
        "compose.contacts.pin_help": "置顶常用联系人",
        "compose.contacts.unpin_help": "取消置顶",
        "compose.contacts.hint.navigate": "选择",
        "compose.contacts.hint.insert": "填入",
        "compose.contacts.hint.dismiss": "关闭",

        "compose.recovery.title": "发现未发送的本地草稿",
        "compose.recovery.conflict_title": "本地草稿与更新的云端版本存在差异",
        "compose.recovery.meta": "保存于 %@ · %lld 字",
        "compose.recovery.conflict_detail": "云端更新于 %@ · 本地保存于 %@",
        "compose.recovery.preview_empty": "包含收件人或主题的草稿可恢复",
        "compose.recovery.restore": "恢复草稿",
        "compose.recovery.restore_local": "恢复本地版本",
        "compose.recovery.discard": "丢弃",
        "compose.recovery.restore_help": "将恢复的本地草稿填入编辑器",
        "compose.recovery.discard_help": "丢弃本地恢复快照",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
