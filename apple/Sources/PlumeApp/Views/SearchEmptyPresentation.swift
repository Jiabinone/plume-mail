import Foundation

/// 只有实际没有搜索结果才引导切换范围。文件夹筛选隐藏了结果时，继续提供原筛选的重置入口。
enum SearchEmptyPresentation: Equatable {
    case browsing
    case loading
    case noMatches(remote: Bool)
    case results

    static func resolve(
        query: String, isLoading: Bool, messageCount: Int, remote: Bool
    ) -> Self {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .browsing }
        if messageCount > 0 { return .results }
        return isLoading ? .loading : .noMatches(remote: remote)
    }
}
