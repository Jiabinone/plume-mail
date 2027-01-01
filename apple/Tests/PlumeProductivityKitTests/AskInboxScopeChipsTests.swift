import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Suite("Ask Inbox Scope Chips & Sender Autocomplete")
struct AskInboxScopeChipsTests {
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
}
