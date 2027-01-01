import Foundation
import PlumeModels
import SwiftUI

package enum SubscriptionEmptyPresentation: Equatable {
    case loading
    case noSubscriptions
    case noSearchResults
    case noFilterResults
    case results

    package init(
        hasSubscriptions: Bool,
        hasVisibleSubscriptions: Bool,
        isLoading: Bool,
        query: String
    ) {
        if !hasSubscriptions {
            self = isLoading ? .loading : .noSubscriptions
        } else if hasVisibleSubscriptions {
            self = .results
        } else {
            self = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? .noFilterResults : .noSearchResults
        }
    }

    package var showsSelectionPrompt: Bool { self == .results }

    package enum Recovery {
        case clearSearch
        case showAll

        var titleKey: String {
            switch self {
            case .clearSearch: "subs_bulk.search.clear"
            case .showAll: "subs_bulk.filter.show_all"
            }
        }

        package func apply(query: Binding<String>, filter: Binding<SubscriptionFilter>) {
            switch self {
            case .clearSearch:
                query.wrappedValue = ""
            case .showAll:
                filter.wrappedValue = .all
            }
        }
    }

    package var recovery: Recovery? {
        switch self {
        case .noSearchResults: .clearSearch
        case .noFilterResults: .showAll
        case .loading, .noSubscriptions, .results: nil
        }
    }
}
