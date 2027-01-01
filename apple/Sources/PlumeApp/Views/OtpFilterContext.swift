import Foundation
import PlumeAppCore
import PlumeModels
import PlumeTriageKit

enum OtpFilterContext {
    static func hero(in messages: [MessageSummary], filter: OtpVaultFilter, now: Date) -> OtpHeroItem? {
        guard filter != .expired else { return nil }
        return OtpVaultEngine.heroItem(in: messages, now: now)
    }

    @MainActor
    static func reconcileSelection(
        in store: AppStore,
        filter: OtpVaultFilter,
        sort: OtpVaultSort,
        now: Date = .now
    ) {
        let visible = OtpVaultEngine.filterAndSort(store.messages, filter: filter, sort: sort, now: now)
        store.retainVisibleMessageSelection(in: Set(visible.map(\.id)))
    }
}
