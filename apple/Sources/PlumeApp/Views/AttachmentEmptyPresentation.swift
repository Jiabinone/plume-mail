import Foundation
import PlumeAppCore
import PlumeModels

enum AttachmentEmptyPresentation: Equatable {
    case loading
    case emptyCatalog
    case noMatches
    case chooseAttachment
    case selected(IndexedAttachmentItem)

    static func resolve(
        isLoading: Bool,
        hasActiveFilters: Bool,
        visibleAttachments: [IndexedAttachmentItem],
        selectedID: String?
    ) -> Self {
        if isLoading { return .loading }
        if visibleAttachments.isEmpty { return hasActiveFilters ? .noMatches : .emptyCatalog }
        if let selectedID, let item = visibleAttachments.first(where: { $0.id == selectedID }) {
            return .selected(item)
        }
        return .chooseAttachment
    }

    static func clearFiltersTitle(localeCode: String) -> String {
        localeCode.hasPrefix("zh") ? "清除筛选" : "Clear Filters"
    }
}

extension AppStore {
    var hasActiveAttachmentFilters: Bool {
        attachmentCategoryFilter != .all
            || attachmentAccountFilter != nil
            || !attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func attachmentEmptyPresentation(visibleAttachments: [IndexedAttachmentItem]) -> AttachmentEmptyPresentation {
        .resolve(
            isLoading: isLoadingAttachments,
            hasActiveFilters: hasActiveAttachmentFilters,
            visibleAttachments: visibleAttachments,
            selectedID: selectedAttachmentId
        )
    }

    func clearAttachmentFilters() {
        // 刷新由筛选任务统一触发，保留全文搜索偏好。
        attachmentSearchQuery = ""
        attachmentAccountFilter = nil
        attachmentCategoryFilter = .all
    }
}
