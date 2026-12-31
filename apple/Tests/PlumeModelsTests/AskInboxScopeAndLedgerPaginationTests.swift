import Foundation
import Testing
@testable import PlumeModels

@Suite("Ask Inbox Scope Chips, Sender Autocomplete & Ledger Pagination")
struct AskInboxScopeAndLedgerPaginationTests {
    @Test("AskInboxScopeFilter.activeFacetChips and removing(_:) handle all four facets bilingually")
    func activeFacetChipsAndRemoving() {
        let empty = AskInboxScopeFilter()
        #expect(empty.activeFacetChips(localeCode: "en").isEmpty)
        #expect(empty.activeFacetChips(localeCode: "zh-Hans").isEmpty)

        let full = AskInboxScopeFilter(
            timeWindow: .last7d,
            vipOnly: true,
            hasAttachment: true,
            sender: "  alice@example.com  "
        )

        let enChips = full.activeFacetChips(localeCode: "en")
        #expect(enChips.map(\.facet) == [.timeWindow, .vipOnly, .hasAttachment, .sender])
        #expect(enChips.map(\.label) == ["Last 7d", "VIP", "Attachments", "From: alice@example.com"])
        #expect(enChips.allSatisfy { !$0.systemImage.isEmpty })

        let zhChips = full.activeFacetChips(localeCode: "zh-Hans")
        #expect(zhChips.map(\.facet) == [.timeWindow, .vipOnly, .hasAttachment, .sender])
        #expect(zhChips.map(\.label) == ["近 7 天", "VIP", "有附件", "发件人：alice@example.com"])

        let withoutWindow = full.removing(.timeWindow)
        #expect(withoutWindow.timeWindow == .all)
        #expect(withoutWindow.vipOnly == true)
        #expect(withoutWindow.hasAttachment == true)
        #expect(withoutWindow.sender == "alice@example.com")
        #expect(withoutWindow.activeFacetChips(localeCode: "en").map(\.facet) == [.vipOnly, .hasAttachment, .sender])

        let withoutVip = full.removing(.vipOnly)
        #expect(withoutVip.timeWindow == .last7d)
        #expect(withoutVip.vipOnly == false)
        #expect(withoutVip.hasAttachment == true)
        #expect(withoutVip.sender == "alice@example.com")

        let withoutAttachment = full.removing(.hasAttachment)
        #expect(withoutAttachment.timeWindow == .last7d)
        #expect(withoutAttachment.vipOnly == true)
        #expect(withoutAttachment.hasAttachment == false)
        #expect(withoutAttachment.sender == "alice@example.com")

        let withoutSender = full.removing(.sender)
        #expect(withoutSender.timeWindow == .last7d)
        #expect(withoutSender.vipOnly == true)
        #expect(withoutSender.hasAttachment == true)
        #expect(withoutSender.normalizedSender == nil)
        #expect(withoutSender.sender == "")
    }

    @Test("AskInboxScopeL10n includes EN/ZH parity for sender suggestions and interactive chips")
    func localizationIncludesNewChipAndSuggestionKeys() {
        let requiredKeys = [
            "ask_scope.sender.suggestions",
            "ask_scope.chip.remove_and_rerun_help",
            "ask_scope.chip.clear_all",
        ]
        for key in requiredKeys {
            let en = AskInboxScopeL10n.enTable[key]
            let zh = AskInboxScopeL10n.zhHansTable[key]
            #expect(en != nil)
            #expect(zh != nil)
            #expect(!(en ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!(zh ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(AskInboxScopeL10n.string(key, localeCode: "en") == en)
            #expect(AskInboxScopeL10n.string(key, localeCode: "zh-Hans") == zh)
        }
        #expect(Set(AskInboxScopeL10n.enTable.keys) == Set(AskInboxScopeL10n.zhHansTable.keys))
    }

    @Test("AskInboxSenderSuggester merges contacts and messages, filters case-insensitively, and caps at 5")
    func senderSuggesterMergesFiltersAndCaps() {
        let contacts = [
            ContactSuggestion(
                email: "alice@acme.com",
                displayName: "Alice Chen",
                interactionCount: 4,
                lastUsedTs: 1_000,
                isPinned: true,
                source: .pinned
            ),
            ContactSuggestion(
                email: "bob@acme.com",
                displayName: "Bob Lin",
                interactionCount: 2,
                lastUsedTs: 800,
                isPinned: false,
                source: .mailbox
            ),
        ]

        let messages: [MessageSummary] = [
            makeSummary(id: "m1", name: "Alice Chen", email: "ALICE@acme.com", dateTs: 1_500),
            makeSummary(id: "m2", name: "林知遥", email: "zhiyao@studio.cn", dateTs: 2_000),
            makeSummary(id: "m3", name: "Carol Wu", email: "carol@partner.io", dateTs: 1_900),
            makeSummary(id: "m4", name: "David Park", email: "david@vendor.com", dateTs: 1_800),
            makeSummary(id: "m5", name: "Eva Ross", email: "eva@billing.com", dateTs: 1_700),
            makeSummary(id: "m6", name: "Frank Li", email: "frank@ops.org", dateTs: 1_600),
        ]

        // Empty query returns top 5 sorted with pinned first, then most recent, deduplicated on email
        let topEmpty = AskInboxSenderSuggester.suggest(
            query: "   ",
            contacts: contacts,
            messages: messages,
            limit: 5
        )
        #expect(topEmpty.count == 5)
        #expect(topEmpty.first?.email == "alice@acme.com")
        #expect(topEmpty.filter { $0.email == "alice@acme.com" }.count == 1)
        #expect(topEmpty[1].email == "zhiyao@studio.cn")

        // Case-insensitive match on name or email
        let zhMatch = AskInboxSenderSuggester.suggest(
            query: "林知",
            contacts: contacts,
            messages: messages,
            limit: 5
        )
        #expect(zhMatch.count == 1)
        #expect(zhMatch.first?.email == "zhiyao@studio.cn")
        #expect(zhMatch.first?.filterValue == "zhiyao@studio.cn")

        let domainMatch = AskInboxSenderSuggester.suggest(
            query: "ACME.COM",
            contacts: contacts,
            messages: messages,
            limit: 5
        )
        #expect(domainMatch.map(\.email) == ["alice@acme.com", "bob@acme.com"])

        // Name-only fallback when email is empty
        let nameOnly = AskInboxSenderSuggestion(displayName: "Stripe Billing", email: "")
        #expect(nameOnly.filterValue == "Stripe Billing")
    }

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

    private func makeSummary(
        id: String,
        name: String,
        email: String,
        dateTs: Int64,
        isVip: Bool = false
    ) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "acc-1",
            folderPath: "INBOX",
            uid: 1,
            messageIdHeader: nil,
            threadId: "t-\(id)",
            subject: "Subject \(id)",
            from: EmailAddress(name: name, address: email),
            to: [],
            dateTs: dateTs,
            snippet: "",
            isRead: true,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false,
            isVip: isVip
        )
    }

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
