import Foundation

enum UnreadEmptyPresentation {
    static func shouldShow(
        query: String,
        unreadOnly: Bool,
        isLoading: Bool,
        messageCount: Int,
        hasLocalGroup: Bool
    ) -> Bool {
        // 分组可能隐藏已有结果，搜索语法也可能包含独立的未读条件。
        unreadOnly && !isLoading && messageCount == 0 && !hasLocalGroup
            && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func title(localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "没有未读邮件" : "No Unread Mail"
    }

    static func showAll(localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "查看全部" : "Show All Mail"
    }

    static func filterHelp(isActive: Bool, localeCode: String) -> String {
        if localeCode.hasPrefix("zh") {
            return isActive ? "关闭未读筛选" : "仅显示未读邮件"
        }
        return isActive ? "Turn Off Unread Filter" : "Show Unread Mail Only"
    }
}
