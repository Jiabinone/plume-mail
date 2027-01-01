import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct TempMailFilterScope: Equatable, Sendable {
    var query = ""
    var filter: TempAliasFilter = .all

    package init() {}

    init(query: String, filter: TempAliasFilter) {
        self.query = query
        self.filter = filter
    }

    func visibility(for aliases: [TempAlias], nowTs: Int64) -> TempAliasVisibility {
        TempAliasVisibility(aliases: aliases, query: query, filter: filter, nowTs: nowTs)
    }
}

extension EnvironmentValues {
    @Entry package var tempMailFilterScope: Binding<TempMailFilterScope> = .constant(TempMailFilterScope())
}

enum TempMailEmptyContext: Equatable {
    case noAliases
    case noMatches
    case unselected
    case noMessages(TempAlias)
    case messages(TempAlias, [TempMessage])

    init(
        visibility: TempAliasVisibility,
        selectedAliasId: String?,
        resolveMessages: (TempAlias) -> [TempMessage]
    ) {
        if !visibility.hasAddresses {
            self = .noAliases
        } else if visibility.aliases.isEmpty {
            self = .noMatches
        } else if let alias = visibility.selectedAlias(id: selectedAliasId) {
            let messages = resolveMessages(alias)
            self = messages.isEmpty ? .noMessages(alias) : .messages(alias, messages)
        } else {
            self = .unselected
        }
    }
}
