import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("Saved Views Editor & Recent Search History")
struct SearchHistoryTests {
    @Test("MRU store trims whitespace, ignores blanks, deduplicates case-insensitively, and caps at 12")
    func mruRecordDeduplicatesAndCapsAtTwelve() {
        var entries: [RecentSearchEntry] = []
        entries = RecentSearchHistoryStore.record("   \n\t ", into: entries, nowTs: 100)
        #expect(entries.isEmpty)

        for i in 1...13 {
            entries = RecentSearchHistoryStore.record("query-\(i)", into: entries, nowTs: Int64(100 + i))
        }
        #expect(entries.count == 12)
        #expect(entries.first?.query == "query-13")
        #expect(entries.last?.query == "query-2")
        #expect(!entries.contains(where: { $0.query == "query-1" }))

        // Case-insensitive re-use promotes to top, increments useCount, and updates casing/timestamp
        entries = RecentSearchHistoryStore.record("  QUERY-5  ", into: entries, nowTs: 500)
        #expect(entries.count == 12)
        #expect(entries.first?.id == "query-5")
        #expect(entries.first?.query == "QUERY-5")
        #expect(entries.first?.useCount == 2)
        #expect(entries.first?.lastUsedAtTs == 500)
        #expect(entries.filter { $0.id == "query-5" }.count == 1)
    }

    @Test("MRU store removes entry by id and persists safely to isolated UserDefaults")
    func mruRemoveAndIsolatedPersistence() throws {
        let suiteName = "com.plumemail.tests.searchHistory.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var entries = RecentSearchHistoryStore.record("is:vip", into: [], nowTs: 10)
        entries = RecentSearchHistoryStore.record("has:attachment invoice", into: entries, nowTs: 20)
        RecentSearchHistoryStore.savePersisted(entries, userDefaults: defaults)

        let loaded = RecentSearchHistoryStore.loadPersisted(userDefaults: defaults)
        #expect(loaded == entries)

        let afterRemoval = RecentSearchHistoryStore.remove(id: "is:vip", from: loaded)
        #expect(afterRemoval.count == 1)
        #expect(afterRemoval.first?.id == "has:attachment invoice")
    }

    @Test("Demo seed entries return 3 localized queries for EN and ZH-Hans")
    func demoSeedEntriesHaveBilingualThreeItems() {
        let en = RecentSearchHistoryStore.demoSeedEntries(localeCode: "en", nowTs: 10_000)
        let zh = RecentSearchHistoryStore.demoSeedEntries(localeCode: "zh-Hans", nowTs: 10_000)
        #expect(en.count == 3)
        #expect(zh.count == 3)
        #expect(en.allSatisfy { !$0.query.isEmpty && $0.useCount >= 1 })
        #expect(zh.allSatisfy { !$0.query.isEmpty && $0.useCount >= 1 })
        #expect(en != zh)
    }

    @Test("QuickSearchOperatorPreset tokens and idempotent toggling handle case, whitespace, and quotes")
    func quickOperatorPresetIdempotentToggling() {
        let expectedTokens = [
            "is:unread",
            "is:vip",
            "has:attachment",
            "is:starred",
            "is:pinned",
            "is:muted",
            "after:7d",
        ]
        #expect(QuickSearchOperatorPreset.allCases.map(\.token) == expectedTokens)

        // Append to empty and non-empty queries
        #expect(QuickSearchOperatorPreset.togglingToken("is:vip", in: "   ") == "is:vip")
        #expect(QuickSearchOperatorPreset.togglingToken("is:vip", in: "invoice   overdue") == "invoice overdue is:vip")

        // Case-insensitive removal and whitespace normalization
        #expect(QuickSearchOperatorPreset.isTokenActive("is:vip", in: "invoice IS:VIP"))
        #expect(QuickSearchOperatorPreset.togglingToken("is:vip", in: "  invoice   IS:VIP   2026 ") == "invoice 2026")

        // Deduplicates accidental repeated tokens when toggling off
        #expect(QuickSearchOperatorPreset.togglingToken("is:vip", in: "is:vip invoice IS:VIP") == "invoice")

        // Does not match substring or quoted literal phrase
        #expect(!QuickSearchOperatorPreset.isTokenActive("is:vip", in: "\"is:vip\" invoice"))
        #expect(!QuickSearchOperatorPreset.isTokenActive("is:vip", in: "is:vip_list"))
        #expect(QuickSearchOperatorPreset.togglingToken("is:vip", in: "\"is:vip\" invoice") == "\"is:vip\" invoice is:vip")

        // Round-trip idempotency
        let added = QuickSearchOperatorPreset.togglingToken("has:attachment", in: "is:unread budget")
        #expect(added == "is:unread budget has:attachment")
        let removed = QuickSearchOperatorPreset.togglingToken("has:attachment", in: added)
        #expect(removed == "is:unread budget")
    }

    @Test("QuickSearchOperatorPreset last7Days resolves UTC date and recognizes both after:7d and concrete date")
    func quickOperatorLast7DaysResolution() {
        let fixedNow = Date(timeIntervalSince1970: 1_735_689_600) // 2025-01-01 00:00:00 UTC
        let expectedDateToken = "after:\(SearchQueryParser.utcDateString(daysAgo: 7, from: fixedNow))"
        #expect(QuickSearchOperatorPreset.last7Days.token == "after:7d")
        #expect(QuickSearchOperatorPreset.last7Days.resolvedToken(now: fixedNow) == expectedDateToken)

        let toggledOn = QuickSearchOperatorPreset.last7Days.toggling(in: "is:vip", now: fixedNow)
        #expect(toggledOn == "is:vip \(expectedDateToken)")
        #expect(QuickSearchOperatorPreset.last7Days.isActive(in: toggledOn, now: fixedNow))
        #expect(QuickSearchOperatorPreset.last7Days.isActive(in: "is:vip after:7d", now: fixedNow))

        let toggledOff = QuickSearchOperatorPreset.last7Days.toggling(in: toggledOn, now: fixedNow)
        #expect(toggledOff == "is:vip")
    }

    @Test("SavedViewFormDraft validates inputs, sanitizes icon/color fallbacks, and previews chips")
    func savedViewFormDraftValidationAndSanitization() {
        var invalid = SavedViewFormDraft(id: "v1", name: "   ", query: "is:vip", icon: "star.fill", color: "amber")
        #expect(!invalid.isValid)
        #expect(invalid.sanitizedSavedSearch() == nil)

        invalid = SavedViewFormDraft(id: "v1", name: "VIP", query: " \n ", icon: "star.fill", color: "amber")
        #expect(!invalid.isValid)
        #expect(invalid.sanitizedSavedSearch() == nil)

        let draftWithFallbacks = SavedViewFormDraft(
            id: "v2",
            name: "  VIP Invoices  ",
            query: "  is:vip has:attachment  ",
            icon: "nonexistent.icon",
            color: "neon-pink"
        )
        #expect(draftWithFallbacks.isValid)
        #expect(SavedViewFormDraft.iconOptions == SavedSearch.presetIcons)
        #expect(SavedViewFormDraft.colorOptions == SavedSearch.presetColors)
        #expect(draftWithFallbacks.parsedChips.map(\.kind) == [.hasAttachment, .vip])

        let sanitized = draftWithFallbacks.sanitizedSavedSearch(position: 3, createdAtTs: 100, updatedAtTs: 200)
        #expect(sanitized?.id == "v2")
        #expect(sanitized?.name == "VIP Invoices")
        #expect(sanitized?.query == "is:vip has:attachment")
        #expect(sanitized?.icon == "bookmark.fill")
        #expect(sanitized?.color == "indigo")
        #expect(sanitized?.position == 3)
    }

    @Test("SearchHistoryL10n has 100% EN and ZH-Hans key parity and non-empty values")
    func searchHistoryLocalizationParity() {
        let enKeys = Set(SearchHistoryL10n.enTable.keys)
        let zhKeys = Set(SearchHistoryL10n.zhHansTable.keys)
        let declaredKeys = Set(SearchHistoryL10n.allKeys)

        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)
        #expect(enKeys == declaredKeys)

        for key in declaredKeys {
            let enVal = SearchHistoryL10n.enTable[key] ?? ""
            let zhVal = SearchHistoryL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        #expect(SearchHistoryL10n.format("saved_views.copy_suffix", localeCode: "en", "VIP") == "VIP Copy")
        #expect(SearchHistoryL10n.format("saved_views.copy_suffix", localeCode: "zh-Hans", "VIP") == "VIP 副本")
    }
}
