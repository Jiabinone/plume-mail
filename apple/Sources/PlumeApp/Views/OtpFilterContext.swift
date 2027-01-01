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

    @MainActor
    static func reconcileVisibleSelection(in store: AppStore, visibleIds: Set<String>) {
        let hidesDetail = [store.selectedMessageId, store.selectedDetail?.summary.id]
            .compactMap { $0 }.contains { !visibleIds.contains($0) }
        guard hidesDetail || !store.selectedMessageIds.isSubset(of: visibleIds) else { return }
        // 与手动切换一致，不能把多选悄悄变成一封可操作、却没打开的邮件。
        store.retainVisibleMessageSelection(in: visibleIds)
    }
}
