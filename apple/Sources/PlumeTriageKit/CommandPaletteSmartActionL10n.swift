import Foundation
import PlumeModels

/// Self-contained EN / ZH-Hans localization table for `⌘K` Command Palette Smart Actions.
public enum CommandPaletteSmartActionL10n: Sendable {
    public static let enTable: [String: String] = [
        "palette.section.smart_actions": "Instant Actions",
        "smart_action.snooze.title": "Snooze until %@",
        "smart_action.snooze.subtitle": "Hide until %@ · \"%@\"",
        "smart_action.snooze.badge": "Snooze",
        "smart_action.followup.title": "Follow-up %@",
        "smart_action.followup.subtitle": "Remind if no reply · \"%@\"",
        "smart_action.followup.badge": "Follow-up",
        "smart_action.label.title": "Label \"%@\"",
        "smart_action.label.subtitle_single": "Toggle label on selected message",
        "smart_action.label.subtitle_batch": "Apply or toggle label on %lld messages",
        "smart_action.label.badge": "Label",
        "smart_action.move.title": "Move to %@",
        "smart_action.move.subtitle_single": "Folder · %@",
        "smart_action.move.subtitle_batch": "Move %lld messages to %@",
        "smart_action.move.badge": "Move",
        "smart_action.compose.title": "Compose to %@",
        "smart_action.compose.subtitle_direct": "New email to %@",
        "smart_action.compose.badge": "Compose",
    ]

    public static let zhHansTable: [String: String] = [
        "palette.section.smart_actions": "即时执行",
        "smart_action.snooze.title": "稍后提醒 · %@",
        "smart_action.snooze.subtitle": "暂存至 %@ · “%@”",
        "smart_action.snooze.badge": "稍后",
        "smart_action.followup.title": "跟进提醒 · %@",
        "smart_action.followup.subtitle": "未回复时提醒 · “%@”",
        "smart_action.followup.badge": "跟进",
        "smart_action.label.title": "标签「%@」",
        "smart_action.label.subtitle_single": "为当前邮件切换此标签",
        "smart_action.label.subtitle_batch": "为 %lld 封所选邮件应用或切换标签",
        "smart_action.label.badge": "标签",
        "smart_action.move.title": "移动到「%@」",
        "smart_action.move.subtitle_single": "文件夹 · %@",
        "smart_action.move.subtitle_batch": "将 %lld 封邮件移至 %@",
        "smart_action.move.badge": "移动",
        "smart_action.compose.title": "写信给 %@",
        "smart_action.compose.subtitle_direct": "新建邮件发送至 %@",
        "smart_action.compose.badge": "写信",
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

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en_US")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
