import PlumeModels
import PlumeTriageKit

struct TempAliasVisibility {
    let hasAddresses: Bool
    let aliases: [TempAlias]
    let counts: TempAliasLifecycleCounts

    init(aliases: [TempAlias], query: String, filter: TempAliasFilter, nowTs: Int64) {
        hasAddresses = !aliases.isEmpty
        let searchMatches = TempMailHubOrganizer.filter(aliases, query: query, filter: .all, nowTs: nowTs)
        counts = TempMailHubOrganizer.counts(for: searchMatches, nowTs: nowTs)
        self.aliases = filter == .all
            ? searchMatches
            : TempMailHubOrganizer.filter(searchMatches, query: "", filter: filter, nowTs: nowTs)
    }

    func selectedAlias(id: String?) -> TempAlias? {
        guard let id else { return nil }
        return aliases.first { $0.id == id }
    }

    static func messages(_ messages: [TempMessage], for aliasId: String) -> [TempMessage] {
        messages.filter { $0.aliasId == aliasId }
    }
}
