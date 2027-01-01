import PlumeAppCore
import PlumeModels
import Testing
@testable import PlumeApp

@MainActor
@Suite("附件无匹配时的筛选条件")
struct AttachmentFilterContextTests {
    @Test func showsFullQueryAndNamesForCombinedFilters() throws {
        let store = filteredStore()
        let query = String(repeating: "very-long-attachment-keyword-", count: 12)
        store.attachmentSearchQuery = "  \(query)\n"

        let context = try #require(AttachmentFilterContext(presentation: .noMatches, store: store))

        #expect(context.rows.map(\.kind) == [.query, .account, .category])
        #expect(context.rows[0].value == query)
        #expect(context.rows[1].value == "Work Mail")
        #expect(context.rows[2].value == AttachmentCategory.images.localizedTitle(localeCode: store.effectiveLocaleCode))
        #expect(context.allowsIndividualRemoval)
    }

    @Test func skipsWhitespaceAndUnknownAccountAndKeepsSingleFilterReadOnly() throws {
        let store = filteredStore()
        store.attachmentSearchQuery = " \t\n "
        store.attachmentAccountFilter = "removed-account-id"

        let context = try #require(AttachmentFilterContext(presentation: .noMatches, store: store))
        #expect(context.rows.map(\.kind) == [.category])
        #expect(!context.allowsIndividualRemoval)

        store.attachmentCategoryFilter = .all
        #expect(AttachmentFilterContext(presentation: .noMatches, store: store) == nil)
    }

    @Test(arguments: [AttachmentFilterContext.Kind.query, .account, .category])
    func removingOneFilterPreservesOtherConditionsAndContentSearch(kind: AttachmentFilterContext.Kind) {
        let store = filteredStore()
        store.includeAttachmentContentSearch = true

        store.removeAttachmentFilter(kind)

        #expect(store.attachmentSearchQuery == (kind == .query ? "" : "receipt"))
        #expect(store.attachmentAccountFilter == (kind == .account ? nil : "internal-work-id"))
        #expect(store.attachmentCategoryFilter == (kind == .category ? .all : .images))
        #expect(store.includeAttachmentContentSearch)
    }

    @Test func showsOnlyWhenFiltersHaveNoMatches() {
        let store = filteredStore()
        let attachment = IndexedAttachmentItem(
            messageId: "message", accountId: "internal-work-id", partId: "1",
            filename: "receipt.png", contentType: "image/png", sizeBytes: 512,
            category: .images, senderName: "", senderAddr: "", subject: "", messageDateTs: 0
        )
        for presentation: AttachmentEmptyPresentation in [.loading, .emptyCatalog, .chooseAttachment, .selected(attachment)] {
            #expect(AttachmentFilterContext(presentation: presentation, store: store) == nil)
        }
    }

    private func filteredStore() -> AppStore {
        let store = AppStore()
        store.accounts = [
            AccountInfo(
                id: "internal-work-id", displayName: "Work Mail", email: EmailAddress(address: "work@example.com"),
                color: .blue, protocolType: .imapSmtp, enabled: true, state: .idle, unreadCount: 0
            )
        ]
        store.attachmentAccountFilter = "internal-work-id"
        store.attachmentCategoryFilter = .images
        store.attachmentSearchQuery = "receipt"
        return store
    }
}
