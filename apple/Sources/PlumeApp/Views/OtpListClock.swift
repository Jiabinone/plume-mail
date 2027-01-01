import PlumeModels
import PlumeTriageKit
import SwiftUI

struct OtpListClock: Equatable {
    let now: Date

    func rows(in messages: [MessageSummary], filter: OtpVaultFilter, sort: OtpVaultSort) -> [MessageSummary] {
        OtpVaultEngine.filterAndSort(messages, filter: filter, sort: sort, now: now)
    }

    func counts(in messages: [MessageSummary]) -> OtpBucketCounts {
        OtpVaultEngine.counts(messages, now: now)
    }

    func hero(in messages: [MessageSummary], filter: OtpVaultFilter) -> OtpHeroItem? {
        OtpFilterContext.hero(in: messages, filter: filter, now: now)
    }

    func presentation(for message: MessageSummary, localeCode: String) -> OtpRowPresentation {
        OtpRowPresentation(dateTs: message.dateTs, isRead: message.isRead, now: now, localeCode: localeCode)
    }
}

extension EnvironmentValues {
    @Entry var otpListClock: OtpListClock? = nil
}

extension MessageListView {
    func refreshOtpListClock() async {
        while !Task.isCancelled, isOtpView {
            advanceOtpListClock(to: .now)
            try? await Task.sleep(for: .seconds(15))
        }
    }

    private func advanceOtpListClock(to now: Date) {
        let next = OtpListClock(now: now)
        if otpFilter != .all, !store.selectedMessageIds.isEmpty || store.selectedMessageId != nil {
            let nextIds = Set(next.rows(in: store.messages, filter: otpFilter, sort: otpSort).map(\.id))
            // 先清理隐藏选择，再让 List 更新行和键盘顺序。
            OtpFilterContext.reconcileVisibleSelection(in: store, visibleIds: nextIds)
        }
        otpClock = next
    }
}
