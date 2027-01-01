import PlumeAppCore
import PlumeModels

struct MessageListFilterSelection: Equatable {
    let mailbox: SmartFolder
    let group: String

    func isChange(from previous: Self?) -> Bool {
        previous?.mailbox == mailbox && previous != self
    }

    @MainActor
    func reconcileChange(
        from previous: Self?,
        in store: AppStore,
        visibleIds: @autoclosure () -> Set<String>
    ) -> Bool {
        guard isChange(from: previous), store.selection == .smart(mailbox) else { return false }
        store.retainVisibleMessageSelection(in: visibleIds())
        return true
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
