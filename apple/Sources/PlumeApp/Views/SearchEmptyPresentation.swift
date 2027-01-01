import Foundation
import PlumeModels
import PlumeTriageKit

/// 只有实际没有搜索结果才引导切换范围。文件夹筛选隐藏了结果时，继续提供原筛选的重置入口。
enum SearchEmptyPresentation: Equatable {
    case browsing
    case loading
    case noMatches(remote: Bool)
    case results

    /// 结构化条件已列在搜索框下方，阅读区只显示关键词或筛选数量。
    static func title(query: String, localeCode: String) -> String {
        let filters = SearchQueryParser.extractChips(from: query)
        guard !filters.isEmpty else { return query }
        let terms = SearchQueryParser.parse(query).textTerms.joined(separator: " ")
        return terms.isEmpty ? SearchEmptyL10n.filters(filters.count, localeCode: localeCode) : terms
    }

    static func resolve(
        query: String, isLoading: Bool, messageCount: Int, remote: Bool
    ) -> Self {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .browsing }
        if messageCount > 0 { return .results }
        return isLoading ? .loading : .noMatches(remote: remote)
    }
}
