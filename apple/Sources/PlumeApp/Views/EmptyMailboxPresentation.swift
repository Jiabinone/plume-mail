enum EmptyMailboxPresentation: Equatable {
    case loadingMailbox
    case loadingSearch
    case noMatches(remote: Bool)
    case emptyMailbox
    case emptyFilteredList
    case selectMessage
    case emptyScheduled
    case selectScheduled

    static func resolve(
        query: String, isLoading: Bool, messageCount: Int,
        visibleMessageCount: Int, hasActiveFilter: Bool, remote: Bool
    ) -> Self {
        switch SearchEmptyPresentation.resolve(
            query: query, isLoading: isLoading, messageCount: messageCount, remote: remote
        ) {
        case .loading:
            return .loadingSearch
        case .noMatches(let remote):
            return .noMatches(remote: remote)
        case .results, .browsing:
            if visibleMessageCount > 0 { return .selectMessage }
            if isLoading && messageCount == 0 { return .loadingMailbox }
            return hasActiveFilter || messageCount > 0 ? .emptyFilteredList : .emptyMailbox
        }
    }

    static func scheduled(isLoading: Bool, itemCount: Int) -> Self {
        if itemCount > 0 { return .selectScheduled }
        return isLoading ? .loadingMailbox : .emptyScheduled
    }

    static func emptyTitle(mailboxName: String, localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "「\(mailboxName)」暂无邮件" : "No mail in \(mailboxName)"
    }

    static func filteredTitle(localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "筛选后暂无邮件" : "No mail with these filters"
    }

    static func loadingTitle(localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "正在加载邮件…" : "Loading mail…"
    }
}
