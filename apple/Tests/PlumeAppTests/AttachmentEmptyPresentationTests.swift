import PlumeAppCore
import PlumeModels
import Testing
@testable import PlumeApp

@Suite("附件中心空结果")
struct AttachmentEmptyPresentationTests {
    @Test func loadingTakesPriorityOverEmptyResults() {
        #expect(state(loading: true) == .loading)
        #expect(state(loading: true, filtered: true) == .loading)
    }

    @Test func emptyCatalogAndUnmatchedFiltersHaveDifferentStates() {
        #expect(state() == .emptyCatalog)
        #expect(state(filtered: true, selectedID: "stale-selection") == .noMatches)
    }

    @Test func existingResultsRequireAVisibleSelection() {
        let item = IndexedAttachmentItem(
            messageId: "message",
            accountId: "work",
            partId: "1",
            filename: "receipt.pdf",
            contentType: "application/pdf",
            sizeBytes: 512,
            category: .pdfInvoice,
            senderName: "Billing",
            senderAddr: "billing@example.com",
            subject: "Receipt",
            messageDateTs: 1_799_928_000
        )

        #expect(state(filtered: true, visible: [item]) == .chooseAttachment)
        #expect(state(filtered: true, visible: [item], selectedID: "stale-selection") == .chooseAttachment)
        #expect(state(filtered: true, visible: [item], selectedID: item.id) == .selected(item))
        #expect(state(loading: true, visible: [item], selectedID: item.id) == .loading)
    }

    @MainActor
    @Test(arguments: [false, true])
    func clearingFiltersKeepsContentSearchPreference(includeContent: Bool) {
        let store = AppStore()
        store.includeAttachmentContentSearch = includeContent
        store.attachmentSearchQuery = "  \n"
        #expect(!store.hasActiveAttachmentFilters)

        store.attachmentSearchQuery = "receipt"
        #expect(store.hasActiveAttachmentFilters)
        store.attachmentSearchQuery = ""
        store.attachmentAccountFilter = "work"
        #expect(store.hasActiveAttachmentFilters)
        store.attachmentAccountFilter = nil
        store.attachmentCategoryFilter = .images
        #expect(store.hasActiveAttachmentFilters)

        store.attachmentAccountFilter = "work"
        store.attachmentSearchQuery = "receipt"
        store.clearAttachmentFilters()

        #expect(store.attachmentSearchQuery.isEmpty)
        #expect(store.attachmentAccountFilter == nil)
        #expect(store.attachmentCategoryFilter == .all)
        #expect(!store.hasActiveAttachmentFilters)
        #expect(store.includeAttachmentContentSearch == includeContent)
    }

    private func state(
        loading: Bool = false,
        filtered: Bool = false,
        visible: [IndexedAttachmentItem] = [],
        selectedID: String? = nil
    ) -> AttachmentEmptyPresentation {
        .resolve(
            isLoading: loading,
            hasActiveFilters: filtered,
            visibleAttachments: visible,
            selectedID: selectedID
        )
    }
}
