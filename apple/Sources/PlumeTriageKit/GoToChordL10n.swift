import Foundation
import PlumeModels

public enum GoToChordL10n: Sendable {
    public static let enTable: [String: String] = [
        "goto.hud.title": "Go to…",
        "goto.hud.cancel": "Cancel",
        "goto.hud.accessibility_label": "Go-to keyboard chord bar",
        "goto.target.inbox": "Inbox",
        "goto.target.needs_reply": "Needs Reply",
        "goto.target.follow_up": "Follow Up",
        "goto.target.snoozed": "Snoozed",
        "goto.target.otp": "OTP Codes",
        "goto.target.starred": "Starred",
        "goto.target.scheduled": "Scheduled",
        "goto.target.drafts": "Drafts",
        "goto.target.sent": "Sent",
        "goto.target.attachments": "Attachments",
        "goto.target.subscriptions": "Subscriptions",
        "goto.target.temp_mail": "Temp Mail",
        "goto.target.settings": "Settings",
        "shortcuts.item.goto_chords": "Go-To Shortcuts",
        "shortcuts.goto.back": "Back",
        "shortcuts.goto.all_keys": "All Keys",
        "shortcuts.goto.instructions": "Close the guide, then press G followed by the destination key.",
        "shortcuts.goto.blocked_short": "G is assigned",
        "shortcuts.goto.blocked": "Go-to shortcuts are unavailable. G is assigned to %@.",
        "shortcuts.goto.duplicate": "Go-to shortcuts are unavailable. G has conflicting assignments for %@.",
        "shortcuts.goto.sequence": "%1$@, then %2$@",
        "shortcuts.goto.comma": "Comma",
    ]

    public static let zhHansTable: [String: String] = [
        "goto.hud.title": "跳转到…",
        "goto.hud.cancel": "取消",
        "goto.hud.accessibility_label": "键盘快速跳转提示栏",
        "goto.target.inbox": "收件箱",
        "goto.target.needs_reply": "待回复",
        "goto.target.follow_up": "跟进提醒",
        "goto.target.snoozed": "稍后提醒",
        "goto.target.otp": "验证码",
        "goto.target.starred": "已星标",
        "goto.target.scheduled": "定时发件",
        "goto.target.drafts": "草稿箱",
        "goto.target.sent": "已发送",
        "goto.target.attachments": "附件中心",
        "goto.target.subscriptions": "订阅管理",
        "goto.target.temp_mail": "临时邮箱",
        "goto.target.settings": "设置",
        "shortcuts.item.goto_chords": "双键跳转",
        "shortcuts.goto.back": "返回",
        "shortcuts.goto.all_keys": "全部按键",
        "shortcuts.goto.instructions": "关闭速查表后，先按 G，再按目标键。",
        "shortcuts.goto.blocked_short": "G 键已占用",
        "shortcuts.goto.blocked": "双键跳转不可用。G 键已分配给%@。",
        "shortcuts.goto.duplicate": "双键跳转不可用。G 键的分配有冲突：%@。",
        "shortcuts.goto.sequence": "先按 %1$@，再按 %2$@",
        "shortcuts.goto.comma": "逗号",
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
}
