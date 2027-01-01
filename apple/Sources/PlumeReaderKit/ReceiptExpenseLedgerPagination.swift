import Foundation
import PlumeModels

/// Paginated attachment loader for the Receipt Expense Ledger so accounts with
/// more than 500 indexed attachments load completely without silent truncation.
public enum ReceiptExpenseLedgerPagination: Sendable {
    public static let defaultPageSize = 200
    public static let defaultMaxItems = 5_000

    public static func loadAllPages(
        pageSize: Int = defaultPageSize,
        maxItems: Int = defaultMaxItems,
        fetchPage: @Sendable (_ limit: Int, _ offset: Int) async throws -> [IndexedAttachmentItem]
    ) async throws -> [IndexedAttachmentItem] {
        try Task.checkCancellation()
        guard maxItems > 0 else { return [] }

        let effectivePageSize = max(1, pageSize)
        var collected: [IndexedAttachmentItem] = []
        var seenIds = Set<String>()
        var offset = 0

        while collected.count < maxItems {
            try Task.checkCancellation()
            let requestedLimit = min(effectivePageSize, maxItems - collected.count)
            let page = try await fetchPage(requestedLimit, offset)
            if page.isEmpty {
                break
            }

            for item in page {
                if seenIds.insert(item.id).inserted {
                    collected.append(item)
                    if collected.count >= maxItems {
                        break
                    }
                }
            }

            if page.count < requestedLimit || collected.count >= maxItems {
                break
            }
            offset += page.count
        }

        return collected
    }
}
