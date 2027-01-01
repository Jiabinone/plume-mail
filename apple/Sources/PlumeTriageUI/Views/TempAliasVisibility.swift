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

    func mailSummary(localeCode: String) -> String {
        // 只统计左栏当前可见且确有来信的地址，不把已隐藏的地址算进来。
        let count = aliases.count { $0.messageCount > 0 }
        switch count {
        case 0: return TempMailHubL10n.string("tempmail.hub.detail.with_mail.none", localeCode: localeCode)
        case 1: return TempMailHubL10n.string("tempmail.hub.detail.with_mail.one", localeCode: localeCode)
        default: return TempMailHubL10n.format("tempmail.hub.detail.with_mail.other", localeCode: localeCode, Int64(count))
        }
    }

    static func messages(_ messages: [TempMessage], for aliasId: String) -> [TempMessage] {
        messages.filter { $0.aliasId == aliasId }
    }
}
