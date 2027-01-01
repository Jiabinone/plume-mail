import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Contact Groups management and `@group` Compose expansion.
public enum ContactGroupsL10n: Sendable {
    public static let enTable: [String: String] = [
        "groups.banner.title": "Recipient Groups (@group)",
        "groups.banner.subtitle": "Create reusable lists and type @handle in Compose To, CC, or BCC to expand everyone at once.",
        "groups.search.placeholder": "Search group name, @handle, or member…",
        "groups.action.new": "New Group",
        "groups.action.edit": "Edit group",
        "groups.action.delete": "Delete group",
        "groups.action.copy": "Copy emails",
        "groups.action.compose": "Compose to group",

        "groups.role.to": "To",
        "groups.role.cc": "CC",
        "groups.role.bcc": "BCC",
        "groups.role.label": "Default field",
        "groups.role.bcc_privacy_hint": "Privacy safe: members stay hidden when routed to BCC.",

        "groups.member_count_one": "1 member",
        "groups.member_count_many": "%lld members",
        "groups.member_overflow": "+%lld more",
        "groups.no_members": "No members yet",

        "groups.editor.title_new": "Create Recipient Group",
        "groups.editor.title_edit": "Edit Recipient Group",
        "groups.editor.name_label": "Group name",
        "groups.editor.name_placeholder": "e.g. Product Launch",
        "groups.editor.handle_label": "@handle",
        "groups.editor.handle_placeholder": "product-launch",
        "groups.editor.color_label": "Tag color",
        "groups.editor.members_label": "Members",
        "groups.editor.member_input_placeholder": "Pick from contacts or type email (Enter to add)…",
        "groups.editor.add_member_button": "Add",
        "groups.editor.pick_from_contacts": "Saved Contacts",
        "groups.editor.save": "Save Group",
        "groups.editor.update": "Update Group",
        "groups.editor.cancel": "Cancel",

        "groups.error.empty_name": "Enter a group name.",
        "groups.error.invalid_handle": "Handle can only contain letters, numbers, hyphens, or underscores.",
        "groups.error.duplicate_handle": "A group with @%@ already exists.",
        "groups.error.invalid_member_email": "Enter a valid email address before adding.",
        "groups.error.duplicate_member_email": "%@ is already in this group.",

        "groups.feedback.saved": "Saved group @%@.",
        "groups.feedback.deleted": "Deleted group @%@.",
        "groups.feedback.copied": "Copied %1$lld recipients from @%2$@.",
        "groups.feedback.copy_empty": "Group @%@ has no members to copy.",

        "groups.empty.all.title": "No recipient groups yet",
        "groups.empty.all.subtitle": "Bundle frequent teammates or external lists once, then type @handle in Compose to expand them.",
        "groups.empty.filtered.title": "No matching groups",
        "groups.empty.filtered.subtitle": "Try clearing your search query or creating a new @group.",

        "groups.compose.popover.header": "Recipient Groups",
        "groups.compose.popover.count": "%lld groups",
        "groups.compose.popover.bcc_badge": "BCC",
        "groups.compose.popover.expand_bcc": "Expand into BCC",
        "groups.compose.popover.expand_bcc_help": "Expand members safely into BCC instead of exposing addresses here",
        "groups.compose.popover.hint.navigate": "Navigate",
        "groups.compose.popover.hint.expand": "Expand",
        "groups.compose.popover.hint.dismiss": "Dismiss",
    ]

    public static let zhHansTable: [String: String] = [
        "groups.banner.title": "快捷收件人群组（@group）",
        "groups.banner.subtitle": "一次维护常用群组，写信时在收件人 / 抄送 / 密送栏输入 @handle 即可一键展开。",
        "groups.search.placeholder": "搜索群组名称、@handle 或成员邮箱…",
        "groups.action.new": "新建群组",
        "groups.action.edit": "编辑群组",
        "groups.action.delete": "删除群组",
        "groups.action.copy": "复制全部邮箱",
        "groups.action.compose": "给群组写信",

        "groups.role.to": "收件人",
        "groups.role.cc": "抄送",
        "groups.role.bcc": "密送",
        "groups.role.label": "默认字段",
        "groups.role.bcc_privacy_hint": "隐私保护：展开至密送（BCC）可隐藏群组成员邮箱。",

        "groups.member_count_one": "1 位成员",
        "groups.member_count_many": "%lld 位成员",
        "groups.member_overflow": "另有 %lld 位",
        "groups.no_members": "暂无成员",

        "groups.editor.title_new": "新建收件人群组",
        "groups.editor.title_edit": "编辑收件人群组",
        "groups.editor.name_label": "群组名称",
        "groups.editor.name_placeholder": "例如：产品发布组",
        "groups.editor.handle_label": "@快捷代号",
        "groups.editor.handle_placeholder": "product-launch",
        "groups.editor.color_label": "标签色",
        "groups.editor.members_label": "群组成员",
        "groups.editor.member_input_placeholder": "从通讯录选择或输入邮箱（回车添加）…",
        "groups.editor.add_member_button": "添加",
        "groups.editor.pick_from_contacts": "通讯录候选",
        "groups.editor.save": "保存群组",
        "groups.editor.update": "更新群组",
        "groups.editor.cancel": "取消",

        "groups.error.empty_name": "请输入群组名称。",
        "groups.error.invalid_handle": "快捷代号仅支持字母、数字、连字符和下划线。",
        "groups.error.duplicate_handle": "已存在名为 @%@ 的群组。",
        "groups.error.invalid_member_email": "请输入有效的成员邮箱地址。",
        "groups.error.duplicate_member_email": "%@ 已在当前群组中。",

        "groups.feedback.saved": "已保存群组 @%@。",
        "groups.feedback.deleted": "已删除群组 @%@。",
        "groups.feedback.copied": "已复制 @%2$@ 的 %1$lld 位收件人。",
        "groups.feedback.copy_empty": "群组 @%@ 暂无成员可复制。",

        "groups.empty.all.title": "暂无收件人群组",
        "groups.empty.all.subtitle": "把高频协作团队或外部联系人存为群组，写信时输入 @代号 即可秒级展开。",
        "groups.empty.filtered.title": "未找到匹配的群组",
        "groups.empty.filtered.subtitle": "请尝试清空搜索词，或新建一个 @group 群组。",

        "groups.compose.popover.header": "收件人群组",
        "groups.compose.popover.count": "%lld 个群组",
        "groups.compose.popover.bcc_badge": "密送",
        "groups.compose.popover.expand_bcc": "展开至密送",
        "groups.compose.popover.expand_bcc_help": "将群组成员安全展开到密送（BCC）栏，避免暴露收件人列表",
        "groups.compose.popover.hint.navigate": "选择",
        "groups.compose.popover.hint.expand": "展开",
        "groups.compose.popover.hint.dismiss": "关闭",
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
