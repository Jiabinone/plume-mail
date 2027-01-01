import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("Saved View Visual Query Builder")
struct SavedViewQueryBuilderTests {
    private static let fixedNow = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 00:00:00 UTC

    private func makeMessage(
        id: String,
        accountId: String = "acc-work",
        subject: String,
        snippet: String = "",
        fromName: String? = "Alice",
        fromAddr: String = "alice@acme.com",
        to: [EmailAddress] = [EmailAddress(name: "Me", address: "me@acme.com")],
        dateTs: Int64 = 1_767_225_600,
        isRead: Bool = false,
        isStarred: Bool = false,
        hasAttachments: Bool = false,
        isVip: Bool = false,
        isPinned: Bool = false,
        isMuted: Bool = false,
        category: MailCategory = .primary,
        labels: [MailLabel] = []
    ) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: accountId,
            folderPath: "INBOX",
            uid: 1,
            threadId: "t-\(id)",
            subject: subject,
            from: EmailAddress(name: fromName, address: fromAddr),
            to: to,
            dateTs: dateTs,
            snippet: snippet,
            isRead: isRead,
            isStarred: isStarred,
            isDraft: false,
            hasAttachments: hasAttachments,
            needsReply: false,
            category: category,
            isVip: isVip,
            isPinned: isPinned,
            isMuted: isMuted,
            labels: labels
        )
    }

    @Test("Starter presets define 6 curated templates with deterministic UTC query generation")
    func starterPresetsCatalogAndQueryGeneration() {
        #expect(SavedViewStarterPreset.allCases.count == 6)
        #expect(SavedViewStarterPreset.unreadVips.query(referenceDate: Self.fixedNow) == "is:unread is:vip")
        #expect(SavedViewStarterPreset.unreadVips.icon == "crown.fill")
        #expect(SavedViewStarterPreset.unreadVips.color == "amber")

        #expect(SavedViewStarterPreset.filesAndAttachments.query(referenceDate: Self.fixedNow) == "has:attachment")
        #expect(SavedViewStarterPreset.filesAndAttachments.icon == "paperclip")
        #expect(SavedViewStarterPreset.filesAndAttachments.color == "blue")

        #expect(SavedViewStarterPreset.starredActionItems.query(referenceDate: Self.fixedNow) == "is:starred")
        #expect(SavedViewStarterPreset.updatesAndReceipts.query(referenceDate: Self.fixedNow) == "category:updates")

        // 2026-01-01 minus 7 days = 2025-12-25 UTC
        #expect(
            SavedViewStarterPreset.recentUnread7d.query(referenceDate: Self.fixedNow)
                == "is:unread after:2025-12-25"
        )
        #expect(SavedViewStarterPreset.recentUnread7d.icon == "clock.badge.exclamationmark")
        #expect(SavedViewStarterPreset.recentUnread7d.color == "indigo")

        #expect(SavedViewStarterPreset.pinnedFocus.query(referenceDate: Self.fixedNow) == "is:pinned")
        #expect(SavedViewStarterPreset.pinnedFocus.icon == "pin.fill")
        #expect(SavedViewStarterPreset.pinnedFocus.color == "purple")

        for preset in SavedViewStarterPreset.allCases {
            #expect(!preset.localizedTitle(localeCode: "en").isEmpty)
            #expect(!preset.localizedTitle(localeCode: "zh-Hans").isEmpty)
            #expect(SavedViewQueryBuilderEngine.editorIconOptions.contains(preset.icon))
        }
    }

    @Test("Applying preset populates blank or preset-matched names while preserving custom names and icons on save")
    func applyingPresetDraftRulesAndSanitization() {
        let blankDraft = SavedViewFormDraft()
        let appliedBlank = SavedViewQueryBuilderEngine.applyPreset(
            .recentUnread7d,
            to: blankDraft,
            localeCode: "en",
            referenceDate: Self.fixedNow
        )
        #expect(appliedBlank.name == "Recent Unread (7d)")
        #expect(appliedBlank.icon == "clock.badge.exclamationmark")
        #expect(appliedBlank.color == "indigo")
        #expect(appliedBlank.query == "is:unread after:2025-12-25")

        // Saving sanitized form preserves preset extra icon (`clock.badge.exclamationmark` / `pin.fill`)
        let sanitized = appliedBlank.sanitizedSavedSearch()
        #expect(sanitized?.icon == "clock.badge.exclamationmark")

        // Switching from one preset to another updates the auto-filled preset name
        let switchedPreset = SavedViewQueryBuilderEngine.applyPreset(
            .pinnedFocus,
            to: appliedBlank,
            localeCode: "zh-Hans",
            referenceDate: Self.fixedNow
        )
        #expect(switchedPreset.name == "置顶聚焦")
        #expect(switchedPreset.icon == "pin.fill")
        #expect(switchedPreset.sanitizedSavedSearch()?.icon == "pin.fill")

        // Custom user name is preserved when applying a preset
        let customDraft = SavedViewFormDraft(name: "Executive Radar", query: "")
        let appliedCustom = SavedViewQueryBuilderEngine.applyPreset(
            .unreadVips,
            to: customDraft,
            localeCode: "en",
            referenceDate: Self.fixedNow
        )
        #expect(appliedCustom.name == "Executive Radar")
        #expect(appliedCustom.query == "is:unread is:vip")
    }

    @Test("Boolean filter toggles add and remove operators cleanly without clobbering existing terms")
    func booleanFilterTogglesPreserveOtherTokens() {
        let initial = "from:\"Alice Smith\" \"Q4 budget\""
        let withUnread = SavedViewQueryBuilderEngine.toggleBooleanFilter(.unread, in: initial)
        #expect(withUnread == "from:\"Alice Smith\" is:unread \"Q4 budget\"")

        let withVip = SavedViewQueryBuilderEngine.toggleBooleanFilter(.vip, in: withUnread)
        #expect(withVip == "from:\"Alice Smith\" is:unread is:vip \"Q4 budget\"")

        let withoutUnread = SavedViewQueryBuilderEngine.toggleBooleanFilter(.unread, in: withVip)
        #expect(withoutUnread == "from:\"Alice Smith\" is:vip \"Q4 budget\"")

        // Toggling unread on when query had `is:read` flips cleanly to `is:unread`
        let flippedRead = SavedViewQueryBuilderEngine.toggleBooleanFilter(.unread, in: "is:read invoice")
        #expect(flippedRead == "is:unread invoice")

        // Toggle remaining supported flags
        var q = ""
        for toggle in SavedViewToggleFilter.allCases {
            q = SavedViewQueryBuilderEngine.toggleBooleanFilter(toggle, in: q)
            #expect(toggle.isActive(in: q))
        }
        for toggle in SavedViewToggleFilter.allCases {
            q = SavedViewQueryBuilderEngine.toggleBooleanFilter(toggle, in: q)
            #expect(!toggle.isActive(in: q))
        }
        #expect(q.isEmpty)
    }

    @Test("Recency window switches cleanly between any, 7d, and 30d with bidirectional detection")
    func recencyWindowRoundTrip() {
        let base = "is:unread invoice"
        #expect(SavedViewQueryBuilderEngine.detectRecencyWindow(in: base, referenceDate: Self.fixedNow) == .any)

        let sevenDays = SavedViewQueryBuilderEngine.applyRecencyWindow(.last7Days, in: base, referenceDate: Self.fixedNow)
        #expect(sevenDays == "is:unread after:2025-12-25 invoice")
        #expect(SavedViewQueryBuilderEngine.detectRecencyWindow(in: sevenDays, referenceDate: Self.fixedNow) == .last7Days)

        let thirtyDays = SavedViewQueryBuilderEngine.applyRecencyWindow(.last30Days, in: sevenDays, referenceDate: Self.fixedNow)
        #expect(thirtyDays == "is:unread after:2025-12-02 invoice")
        #expect(SavedViewQueryBuilderEngine.detectRecencyWindow(in: thirtyDays, referenceDate: Self.fixedNow) == .last30Days)

        let cleared = SavedViewQueryBuilderEngine.applyRecencyWindow(.any, in: thirtyDays, referenceDate: Self.fixedNow)
        #expect(cleared == "is:unread invoice")
        #expect(SavedViewQueryBuilderEngine.detectRecencyWindow(in: cleared, referenceDate: Self.fixedNow) == .any)
    }

    @Test("Scoped filter append quotes whitespace and deduplicates case-insensitively")
    func scopedFilterAppendQuotingAndDeduplication() {
        let blankIgnored = SavedViewQueryBuilderEngine.appendScopedFilter(prefix: "from", value: "   ", to: "is:vip")
        #expect(blankIgnored == "is:vip")

        let withSender = SavedViewQueryBuilderEngine.appendScopedFilter(
            prefix: "from",
            value: "Alice Smith",
            to: "is:unread"
        )
        #expect(withSender == "from:\"Alice Smith\" is:unread")

        let dedupSender = SavedViewQueryBuilderEngine.appendScopedFilter(
            prefix: "from",
            value: "alice smith",
            to: withSender
        )
        #expect(dedupSender == withSender)

        let withLabel = SavedViewQueryBuilderEngine.appendScopedFilter(
            prefix: "label",
            value: "Q1 Finance",
            to: dedupSender
        )
        #expect(withLabel == "from:\"Alice Smith\" is:unread label:\"Q1 Finance\"")

        let dedupLabel = SavedViewQueryBuilderEngine.appendScopedFilter(
            prefix: "label",
            value: "q1 finance",
            to: withLabel
        )
        #expect(dedupLabel == withLabel)
    }

    @Test("Removing individual SearchFilterChip items leaves unrelated filters and text terms intact")
    func removeIndividualChips() {
        let raw = "from:\"Alice Smith\" is:unread is:vip label:Finance budget"
        let chips = SearchQueryParser.extractChips(from: raw)
        #expect(chips.count == 4)

        guard let vipChip = chips.first(where: { $0.kind == .vip }) else {
            Issue.record("Expected vip chip")
            return
        }
        let afterVip = SavedViewQueryBuilderEngine.removeChip(vipChip, from: raw)
        #expect(afterVip == "from:\"Alice Smith\" is:unread label:Finance budget")

        guard let fromChip = SearchQueryParser.extractChips(from: afterVip).first(where: { $0.kind == .from }) else {
            Issue.record("Expected from chip")
            return
        }
        let afterFrom = SavedViewQueryBuilderEngine.removeChip(fromChip, from: afterVip)
        #expect(afterFrom == "is:unread label:Finance budget")
    }

    @Test("Local match evaluator matches unread, VIP, starred, attachment, sender, label, date, and text terms")
    func evaluateLocalMatchesAccuracy() {
        let financeLabel = MailLabel(id: "lbl-fin", name: "Finance", color: "green")
        let messages = [
            makeMessage(
                id: "m1",
                subject: "Q4 Invoice Approval",
                snippet: "Please review attached PDF",
                fromName: "Alice",
                fromAddr: "alice@vip.co",
                dateTs: 1_767_200_000, // 2025-12-31
                isRead: false,
                isStarred: true,
                hasAttachments: true,
                isVip: true,
                isPinned: true,
                category: .primary,
                labels: [financeLabel]
            ),
            makeMessage(
                id: "m2",
                subject: "Order #991 Shipped",
                snippet: "Receipt enclosed",
                fromName: "StoreBot",
                fromAddr: "orders@shop.io",
                dateTs: 1_766_800_000, // 2025-12-27
                isRead: false,
                isStarred: false,
                hasAttachments: false,
                isVip: false,
                category: .updates
            ),
            makeMessage(
                id: "m3",
                subject: "Old Archived Note",
                snippet: "From November",
                fromName: "Bob",
                fromAddr: "bob@old.org",
                dateTs: 1_763_000_000, // 2025-11-13
                isRead: true,
                isStarred: true,
                hasAttachments: true,
                isVip: true,
                category: .primary
            ),
        ]

        // Empty query -> isQueryEmpty = true, 0 count
        let emptyPreview = SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: SearchQueryParser.parse("   "),
            messages: messages
        )
        #expect(emptyPreview.isQueryEmpty)
        #expect(emptyPreview.totalCount == 0)

        // Unread VIP -> m1 only
        let vipUnread = SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: SearchQueryParser.parse("is:unread is:vip"),
            messages: messages
        )
        #expect(!vipUnread.isQueryEmpty)
        #expect(vipUnread.totalCount == 1)
        #expect(vipUnread.sampleSubjects == ["Q4 Invoice Approval"])

        // Starred + attachment -> m1 and m3 (sampleLimit = 1 caps samples)
        let starredAtt = SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: SearchQueryParser.parse("is:starred has:attachment"),
            messages: messages,
            sampleLimit: 1
        )
        #expect(starredAtt.totalCount == 2)
        #expect(starredAtt.sampleSubjects == ["Q4 Invoice Approval"])

        // Date bound after:2025-12-25 -> m1 and m2
        let recent = SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: SearchQueryParser.parse("after:2025-12-25"),
            messages: messages
        )
        #expect(recent.totalCount == 2)
        #expect(recent.sampleSubjects == ["Q4 Invoice Approval", "Order #991 Shipped"])

        // Combined sender + label + keyword
        let combined = SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: SearchQueryParser.parse("from:alice label:finance pdf"),
            messages: messages
        )
        #expect(combined.totalCount == 1)
        #expect(combined.sampleSubjects == ["Q4 Invoice Approval"])

        // Zero match
        let none = SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: SearchQueryParser.parse("is:muted nonexistent_keyword"),
            messages: messages
        )
        #expect(!none.isQueryEmpty)
        #expect(none.totalCount == 0)
        #expect(none.sampleSubjects.isEmpty)
    }

    @Test("SavedViewQueryBuilderL10n has 100% EN and ZH-Hans key and format-specifier parity")
    func localizationParity() {
        let enKeys = Set(SavedViewQueryBuilderL10n.enTable.keys)
        let zhKeys = Set(SavedViewQueryBuilderL10n.zhHansTable.keys)
        let declaredKeys = Set(SavedViewQueryBuilderL10n.allKeys)

        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)
        #expect(enKeys == declaredKeys)

        for key in declaredKeys {
            let enVal = SavedViewQueryBuilderL10n.enTable[key] ?? ""
            let zhVal = SavedViewQueryBuilderL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(enVal.contains("%lld") == zhVal.contains("%lld"))
            #expect(enVal.contains("%@") == zhVal.contains("%@"))
        }

        #expect(SavedViewQueryBuilderL10n.matchCountLabel(count: 0, localeCode: "en") == "Matches 0 loaded messages")
        #expect(SavedViewQueryBuilderL10n.matchCountLabel(count: 1, localeCode: "en") == "Matches 1 loaded message")
        #expect(SavedViewQueryBuilderL10n.matchCountLabel(count: 4, localeCode: "en") == "Matches 4 loaded messages")
        #expect(SavedViewQueryBuilderL10n.matchCountLabel(count: 4, localeCode: "zh-Hans") == "当前已加载邮件中匹配 4 封")
    }
}
