import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Ask My Inbox 2.0 scoped RAG filters, answer provenance badges, and recent question history.
public enum AskInboxScopeL10n: Sendable {
    public static let enTable: [String: String] = [
        "ask_scope.window.all": "All",
        "ask_scope.window.24h": "24h",
        "ask_scope.window.7d": "7d",
        "ask_scope.window.30d": "30d",
        "ask_scope.summary.window.24h": "Last 24h",
        "ask_scope.summary.window.7d": "Last 7d",
        "ask_scope.summary.window.30d": "Last 30d",
        "ask_scope.filter.vip": "VIP",
        "ask_scope.filter.attachments": "Attachments",
        "ask_scope.filter.sender": "From",
        "ask_scope.filter.sender_with_value": "From: %@",
        "ask_scope.filter.reset": "Reset",
        "ask_scope.sender.title": "Filter by Sender",
        "ask_scope.sender.placeholder": "Name or email address",
        "ask_scope.sender.apply": "Apply",
        "ask_scope.sender.clear": "Clear",
        "ask_scope.sender.help": "Restrict answers to emails from a specific sender",
        "ask_scope.sender.suggestions": "Suggested Contacts",
        "ask_scope.provenance.prefix": "Scope: %@",
        "ask_scope.chip.remove_and_rerun_help": "Remove this filter and re-run the question",
        "ask_scope.chip.clear_all": "Clear all",
        "ask_scope.history.title": "Recent Questions",
        "ask_scope.history.clear": "Clear",
        "ask_scope.history.clear_help": "Clear recent question history",
        "ask_scope.history.remove_help": "Remove question",
        "ask_scope.history.all_inbox": "All Mail",
        "ask_scope.a11y.bar": "Answer scope filters",
    ]

    public static let zhHansTable: [String: String] = [
        "ask_scope.window.all": "全部",
        "ask_scope.window.24h": "24 小时",
        "ask_scope.window.7d": "7 天",
        "ask_scope.window.30d": "30 天",
        "ask_scope.summary.window.24h": "近 24 小时",
        "ask_scope.summary.window.7d": "近 7 天",
        "ask_scope.summary.window.30d": "近 30 天",
        "ask_scope.filter.vip": "VIP",
        "ask_scope.filter.attachments": "有附件",
        "ask_scope.filter.sender": "发件人",
        "ask_scope.filter.sender_with_value": "发件人：%@",
        "ask_scope.filter.reset": "重置",
        "ask_scope.sender.title": "按发件人筛选",
        "ask_scope.sender.placeholder": "输入姓名或邮箱地址",
        "ask_scope.sender.apply": "应用",
        "ask_scope.sender.clear": "清除",
        "ask_scope.sender.help": "仅基于指定发件人的邮件作答",
        "ask_scope.sender.suggestions": "本地联系人建议",
        "ask_scope.provenance.prefix": "检索范围：%@",
        "ask_scope.chip.remove_and_rerun_help": "移除此筛选条件并重新提问",
        "ask_scope.chip.clear_all": "清除筛选",
        "ask_scope.history.title": "最近提问",
        "ask_scope.history.clear": "清空",
        "ask_scope.history.clear_help": "清空最近提问历史",
        "ask_scope.history.remove_help": "删除此条记录",
        "ask_scope.history.all_inbox": "全部邮件",
        "ask_scope.a11y.bar": "提问检索范围筛选",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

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
}
