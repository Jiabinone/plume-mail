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

extension AppStore {
    /// 用于用户显式切换列表筛选。保留有效选择，不打开新的邮件。
    func retainVisibleMessageSelection(in visibleIds: Set<String>) {
        let visibleSelection = selectedMessageIds.intersection(visibleIds)

        if visibleSelection.count > 1 {
            guard visibleSelection != selectedMessageIds else { return }
            selectedMessageIds = visibleSelection
            syncSelectionFromMultiSelect(visibleSelection)
            return
        }

        if selectedMessageIds.count <= 1,
           let selectedMessageId,
           visibleIds.contains(selectedMessageId),
           selectedMessageIds.isEmpty || visibleSelection == [selectedMessageId] {
            if let selectedDetail, !visibleIds.contains(selectedDetail.summary.id) {
                self.selectedDetail = nil
                threadMessages = []
            }
            return
        }

        // 多选缩成一个 ID 会让 List 的 onChange 打开邮件。先清除单选也能解除会话详情的保留。
        suppressNextMultiSelectLoadForId = nil
        selectSingleMessage(nil)
        syncSelectionFromMultiSelect([])
    }
}
