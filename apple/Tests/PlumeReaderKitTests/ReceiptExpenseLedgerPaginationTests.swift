import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("Receipt Expense Ledger Pagination")
struct ReceiptExpenseLedgerPaginationTests {
    @Test("ReceiptExpenseLedgerPagination.loadAllPages fetches across >500 items and stops cleanly on partial or empty final page")
    func ledgerPaginationMultiPageAndBoundary() async throws {
        let totalItems = 550
        let allItems = (0..<totalItems).map { makeAttachment(index: $0) }
        let recordedCalls = CallRecorder()

        let loaded = try await ReceiptExpenseLedgerPagination.loadAllPages(
            pageSize: 200,
            maxItems: 5_000
        ) { limit, offset in
            await recordedCalls.record(limit: limit, offset: offset)
            guard offset < allItems.count else { return [] }
            let end = min(allItems.count, offset + limit)
            return Array(allItems[offset..<end])
        }

        let calls = await recordedCalls.snapshot()
        #expect(calls == [
            PageCall(limit: 200, offset: 0),
            PageCall(limit: 200, offset: 200),
            PageCall(limit: 200, offset: 400),
        ])
        #expect(loaded.count == 550)
        #expect(loaded.map(\.id) == allItems.map(\.id))

        // Exact boundary (400 items with pageSize 200 -> stops after empty page at offset 400)
        let exactItems = (0..<400).map { makeAttachment(index: $0) }
        let exactCalls = CallRecorder()
        let exactLoaded = try await ReceiptExpenseLedgerPagination.loadAllPages(
            pageSize: 200,
            maxItems: 5_000
        ) { limit, offset in
            await exactCalls.record(limit: limit, offset: offset)
            guard offset < exactItems.count else { return [] }
            let end = min(exactItems.count, offset + limit)
            return Array(exactItems[offset..<end])
        }
        #expect(await exactCalls.snapshot() == [
            PageCall(limit: 200, offset: 0),
            PageCall(limit: 200, offset: 200),
            PageCall(limit: 200, offset: 400),
        ])
        #expect(exactLoaded.count == 400)
    }

    @Test("ReceiptExpenseLedgerPagination.loadAllPages deduplicates overlapping pages and enforces maxItems cap")
    func ledgerPaginationDeduplicationAndMaxItems() async throws {
        // Overlapping pages: page 0 returns 0,1,2; page 1 returns 2,3,4; page 2 returns 4,5
        let pages: [Int: [IndexedAttachmentItem]] = [
            0: [makeAttachment(index: 0), makeAttachment(index: 1), makeAttachment(index: 2)],
            3: [makeAttachment(index: 2), makeAttachment(index: 3), makeAttachment(index: 4)],
            6: [makeAttachment(index: 4), makeAttachment(index: 5)],
        ]

        let deduped = try await ReceiptExpenseLedgerPagination.loadAllPages(
            pageSize: 3,
            maxItems: 5_000
        ) { _, offset in
            pages[offset] ?? []
        }
        #expect(deduped.map(\.messageId) == ["msg-0", "msg-1", "msg-2", "msg-3", "msg-4", "msg-5"])

        // Enforce maxItems = 350 with pageSize = 200 -> second request only asks for 150
        let universe = (0..<500).map { makeAttachment(index: $0) }
        let capCalls = CallRecorder()
        let capped = try await ReceiptExpenseLedgerPagination.loadAllPages(
            pageSize: 200,
            maxItems: 350
        ) { limit, offset in
            await capCalls.record(limit: limit, offset: offset)
            let end = min(universe.count, offset + limit)
            return Array(universe[offset..<end])
        }
        #expect(await capCalls.snapshot() == [
            PageCall(limit: 200, offset: 0),
            PageCall(limit: 150, offset: 200),
        ])
        #expect(capped.count == 350)
        #expect(capped.last?.messageId == "msg-349")
    }

    @Test("ReceiptExpenseLedgerPagination.loadAllPages respects Task cancellation")
    func ledgerPaginationCancellation() async {
        let task = Task {
            try await ReceiptExpenseLedgerPagination.loadAllPages(pageSize: 200, maxItems: 5_000) { _, _ in
                try await Task.sleep(for: .milliseconds(50))
                return [makeAttachment(index: 0)]
            }
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Expected CancellationError when task is cancelled")
        } catch is CancellationError {
            // Expected
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    // MARK: - Helpers

    private func makeAttachment(index: Int) -> IndexedAttachmentItem {
        IndexedAttachmentItem(
            messageId: "msg-\(index)",
            accountId: "acc-1",
            partId: "part-1",
            filename: "receipt-\(index).pdf",
            contentType: "application/pdf",
            sizeBytes: 1024,
            category: .documents,
            isInline: false,
            senderName: "Vendor \(index)",
            senderAddr: "billing\(index)@vendor.test",
            subject: "Invoice \(index)",
            messageDateTs: Int64(1_700_000_000 + index)
        )
    }
}

private struct PageCall: Equatable, Sendable {
    let limit: Int
    let offset: Int
}

private actor CallRecorder {
    private var calls: [PageCall] = []

    func record(limit: Int, offset: Int) {
        calls.append(PageCall(limit: limit, offset: offset))
    }

    func snapshot() -> [PageCall] {
        calls
    }
}
