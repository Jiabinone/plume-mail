package enum SearchEmptyL10n {
    package static func filters(_ count: Int, localeCode: String) -> String {
        if localeCode.hasPrefix("zh") { return "已应用 \(count) 个筛选条件" }
        return count == 1 ? "1 filter applied" : "\(count) filters applied"
    }

    package static func searching(localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "正在搜索…" : "Searching…"
    }

    package static func action(remote: Bool, localeCode: String) -> String {
        if localeCode.hasPrefix("zh") { return remote ? "搜本地" : "搜云端" }
        return remote ? "Search Locally" : "Search Server"
    }

    package static func hint(remote: Bool, localeCode: String) -> String {
        if localeCode.hasPrefix("zh") { return remote ? "试试搜索本机已同步的邮件" : "可在邮件服务器中继续查找" }
        return remote ? "Try the mail synced to this Mac." : "Continue this search on your mail server."
    }
}
