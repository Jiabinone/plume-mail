import Foundation
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Isolated session state for recent search history.
///
/// In `--demo` mode, entries stay strictly in memory (seeded with 3 bilingual
/// demo queries) so real `UserDefaults` are never read or mutated.
@Observable
@MainActor
package final class DemoSearchHistorySession {
    package static let shared = DemoSearchHistorySession()

    private struct Bucket {
        var entries: [RecentSearchEntry]
        var isDemo: Bool
        var hasMutated: Bool
        var seededLocale: String
    }

    private var buckets: [ObjectIdentifier: Bucket] = [:]

    private init() {}

    package func entries(
        for storeId: ObjectIdentifier,
        isDemoMode: Bool,
        localeCode: String
    ) -> [RecentSearchEntry] {
        if let bucket = buckets[storeId] {
            if bucket.isDemo == isDemoMode {
                if isDemoMode && !bucket.hasMutated && bucket.seededLocale != localeCode {
                    return RecentSearchHistoryStore.demoSeedEntries(localeCode: localeCode)
                }
                return bucket.entries
            }
            if isDemoMode && !bucket.hasMutated {
                return RecentSearchHistoryStore.demoSeedEntries(localeCode: localeCode)
            }
        }
        return isDemoMode
            ? RecentSearchHistoryStore.demoSeedEntries(localeCode: localeCode)
            : RecentSearchHistoryStore.loadPersisted()
    }

    package func record(
        _ query: String,
        for storeId: ObjectIdentifier,
        isDemoMode: Bool,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        let current = entries(for: storeId, isDemoMode: isDemoMode, localeCode: localeCode)
        let updated = RecentSearchHistoryStore.record(query, into: current, nowTs: nowTs)
        guard updated != current || buckets[storeId] == nil else { return }
        buckets[storeId] = Bucket(
            entries: updated,
            isDemo: isDemoMode,
            hasMutated: true,
            seededLocale: localeCode
        )
        if !isDemoMode {
            RecentSearchHistoryStore.savePersisted(updated)
        }
    }

    package func remove(
        id: String,
        for storeId: ObjectIdentifier,
        isDemoMode: Bool,
        localeCode: String
    ) {
        let current = entries(for: storeId, isDemoMode: isDemoMode, localeCode: localeCode)
        let updated = RecentSearchHistoryStore.remove(id: id, from: current)
        buckets[storeId] = Bucket(
            entries: updated,
            isDemo: isDemoMode,
            hasMutated: true,
            seededLocale: localeCode
        )
        if !isDemoMode {
            RecentSearchHistoryStore.savePersisted(updated)
        }
    }

    package func clear(
        for storeId: ObjectIdentifier,
        isDemoMode: Bool,
        localeCode: String
    ) {
        buckets[storeId] = Bucket(
            entries: [],
            isDemo: isDemoMode,
            hasMutated: true,
            seededLocale: localeCode
        )
        if !isDemoMode {
            RecentSearchHistoryStore.savePersisted([])
        }
    }

    package func reset(for storeId: ObjectIdentifier) {
        buckets.removeValue(forKey: storeId)
    }
}

package extension AppStore {
    private var searchHistoryIsDemoMode: Bool {
        isDemoMode || launchDemoMode
    }

    func recentSearchEntries() -> [RecentSearchEntry] {
        DemoSearchHistorySession.shared.entries(
            for: ObjectIdentifier(self),
            isDemoMode: searchHistoryIsDemoMode,
            localeCode: effectiveLocaleCode
        )
    }

    func recordCurrentSearchHistory(_ query: String) {
        let trimmed = RecentSearchHistoryStore.normalizedQuery(query)
        guard !trimmed.isEmpty else { return }
        DemoSearchHistorySession.shared.record(
            trimmed,
            for: ObjectIdentifier(self),
            isDemoMode: searchHistoryIsDemoMode,
            localeCode: effectiveLocaleCode
        )
    }

    func removeRecentSearchEntry(id: String) {
        DemoSearchHistorySession.shared.remove(
            id: id,
            for: ObjectIdentifier(self),
            isDemoMode: searchHistoryIsDemoMode,
            localeCode: effectiveLocaleCode
        )
    }

    func clearRecentSearchHistory() {
        DemoSearchHistorySession.shared.clear(
            for: ObjectIdentifier(self),
            isDemoMode: searchHistoryIsDemoMode,
            localeCode: effectiveLocaleCode
        )
    }

    func applyRecentSearchQuery(_ query: String) {
        let trimmed = RecentSearchHistoryStore.normalizedQuery(query)
        guard !trimmed.isEmpty else { return }
        activeSavedSearchId = nil
        invalidateAiSearchExplanation(bumpGeneration: true)
        searchText = trimmed
        recordCurrentSearchHistory(trimmed)
        Task { await loadMessages() }
    }

    func toggleQuickSearchOperator(_ preset: QuickSearchOperatorPreset) {
        activeSavedSearchId = nil
        invalidateAiSearchExplanation(bumpGeneration: true)
        searchText = preset.toggling(in: searchText)
        Task { await loadMessages() }
    }

    @discardableResult
    func updateSavedSearchView(_ saved: SavedSearch) async -> Bool {
        let draft = SavedViewFormDraft(from: saved)
        let existingPosition = savedSearches.first(where: { $0.id == saved.id })?.position ?? saved.position
        guard let sanitized = draft.sanitizedSavedSearch(
            position: existingPosition,
            createdAtTs: saved.createdAtTs,
            updatedAtTs: saved.updatedAtTs
        ) else {
            return false
        }

        do {
            let updated = try await client.upsertSavedSearch(sanitized)
            if let idx = savedSearches.firstIndex(where: { $0.id == updated.id }) {
                savedSearches[idx] = updated
            } else {
                savedSearches.append(updated)
            }
            if activeSavedSearchId == updated.id {
                let currentTrimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                let updatedTrimmed = updated.query.trimmingCharacters(in: .whitespacesAndNewlines)
                if currentTrimmed != updatedTrimmed {
                    invalidateAiSearchExplanation(bumpGeneration: true)
                    searchText = updated.query
                    await loadMessages()
                }
            }
            showActionToast(
                SearchHistoryL10n.format(
                    "saved_views.toast.updated",
                    localeCode: effectiveLocaleCode,
                    updated.name
                )
            )
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func duplicateSavedSearchView(_ saved: SavedSearch) async {
        let copyName = SearchHistoryL10n.format(
            "saved_views.copy_suffix",
            localeCode: effectiveLocaleCode,
            saved.name
        )
        let nextPosition = (savedSearches.map(\.position).max() ?? -1) + 1
        let draft = SavedSearch(
            id: "",
            name: copyName,
            query: saved.query,
            icon: saved.icon,
            color: saved.color,
            position: nextPosition
        )
        do {
            let created = try await client.upsertSavedSearch(draft)
            if !savedSearches.contains(where: { $0.id == created.id }) {
                savedSearches.append(created)
            }
            showActionToast(
                SearchHistoryL10n.format(
                    "saved_views.toast.duplicated",
                    localeCode: effectiveLocaleCode,
                    created.name
                )
            )
        } catch {
            showError(error.localizedDescription)
        }
    }
}
