import AppKit
import CoreSpotlight
import Foundation
import Observation
import PlumeModels
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

/// Abstraction over CoreSpotlight so `--demo` runs and isolated verification never touch
/// the user's real macOS Spotlight index.
package protocol SpotlightIndexBackend: Sendable {
    func index(records: [SpotlightSearchableRecord]) async throws
    func delete(identifiers: [String]) async throws
    func deleteAll() async throws
}

/// First-party `CoreSpotlight` backend backed by `CSSearchableIndex.default()`.
package final class CoreSpotlightIndexBackend: SpotlightIndexBackend, @unchecked Sendable {
    package func index(records: [SpotlightSearchableRecord]) async throws {
        guard !records.isEmpty, CSSearchableIndex.isIndexingAvailable() else { return }
        let items = records.map(Self.makeSearchableItem(from:))
        try await CSSearchableIndex.default().indexSearchableItems(items)
    }

    package func delete(identifiers: [String]) async throws {
        guard !identifiers.isEmpty, CSSearchableIndex.isIndexingAvailable() else { return }
        try await CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: identifiers)
    }

    package func deleteAll() async throws {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        try await CSSearchableIndex.default().deleteAllSearchableItems()
    }

    private static func makeSearchableItem(from record: SpotlightSearchableRecord) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: UTType.emailMessage)
        attributes.title = record.title
        attributes.displayName = record.title
        attributes.contentDescription = record.contentDescription
        attributes.keywords = record.keywords
        attributes.contentModificationDate = record.contentModificationDate

        let item = CSSearchableItem(
            uniqueIdentifier: record.uniqueIdentifier,
            domainIdentifier: record.domainIdentifier,
            attributeSet: attributes
        )
        item.expirationDate = Date.distantFuture
        return item
    }
}

/// Isolated in-memory backend used in `--demo` mode so real macOS Spotlight stays untouched.
package actor InMemorySpotlightIndexBackend: SpotlightIndexBackend {
    private var recordsById: [String: SpotlightSearchableRecord] = [:]

    package func index(records: [SpotlightSearchableRecord]) async throws {
        for record in records {
            recordsById[record.uniqueIdentifier] = record
        }
    }

    package func delete(identifiers: [String]) async throws {
        for id in identifiers {
            recordsById.removeValue(forKey: id)
        }
    }

    package func deleteAll() async throws {
        recordsById.removeAll()
    }

    package func currentCount() -> Int {
        recordsById.count
    }

    package func allRecords() -> [SpotlightSearchableRecord] {
        Array(recordsById.values)
    }
}

@MainActor
@Observable
package final class SpotlightIndexingService {
    package static let shared = SpotlightIndexingService()

    private let defaults: UserDefaults
    private var backend: any SpotlightIndexBackend
    private var lastIndexedRecordsById: [String: SpotlightSearchableRecord] = [:]
    private var debounceTask: Task<Void, Never>?
    private var operationGeneration: UInt64 = 0
    private var activeOperationTask: Task<Void, Never>?
    private var activeOperationCount: Int = 0

    package private(set) var isDemoMode: Bool
    package var preferences: SpotlightIndexingPreferences
    package private(set) var bilingualEnrichmentsById: [String: SpotlightBilingualEnrichmentEntry]
    package private(set) var bilingualLanguagePack: SpotlightBilingualLanguagePack
    package private(set) var indexedCount: Int = 0
    package private(set) var lastIndexedAt: Date? = nil
    package private(set) var isIndexing: Bool = false
    package private(set) var lastError: String? = nil

    package var enrichedRecordCount: Int {
        bilingualEnrichmentsById.count
    }

    package init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        backend: (any SpotlightIndexBackend)? = nil
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        if let backend {
            self.backend = backend
        } else {
            self.backend = isDemoMode ? InMemorySpotlightIndexBackend() : CoreSpotlightIndexBackend()
        }
        self.preferences = SpotlightIndexingPreferences.load(from: defaults, isDemoMode: isDemoMode)
        self.bilingualEnrichmentsById = SpotlightAiEnrichmentStore.load(from: defaults, isDemoMode: isDemoMode)
        self.bilingualLanguagePack = SpotlightAiEnrichmentStore.loadLanguagePack(
            from: defaults,
            isDemoMode: isDemoMode,
            localeCode: Locale.current.identifier
        )
    }

    package func configureForDemoIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            _ = beginNextGeneration(cancelDebounce: true)
            isDemoMode = true
            backend = InMemorySpotlightIndexBackend()
            preferences = SpotlightIndexingPreferences()
            bilingualEnrichmentsById = [:]
            bilingualLanguagePack = SpotlightBilingualLanguagePack.defaultPack(for: Locale.current.identifier)
            lastIndexedRecordsById = [:]
            indexedCount = 0
            lastIndexedAt = nil
            lastError = nil
        }
    }

    private func beginNextGeneration(cancelDebounce: Bool = true) -> UInt64 {
        if cancelDebounce {
            debounceTask?.cancel()
            debounceTask = nil
        }
        operationGeneration &+= 1
        return operationGeneration
    }

    private func enqueueSerializedOperation(
        generation: UInt64,
        operation: @escaping @MainActor () async -> Void
    ) async {
        let previous = activeOperationTask
        activeOperationCount += 1
        isIndexing = true

        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { return }
            defer {
                self.activeOperationCount = max(0, self.activeOperationCount - 1)
                self.isIndexing = self.activeOperationCount > 0
            }
            guard generation == self.operationGeneration else { return }
            await operation()
        }
        activeOperationTask = task
        await task.value
    }

    package func scheduleSync(
        messages: [MessageSummary],
        localeCode: String,
        delayNanoseconds: UInt64 = 350_000_000
    ) {
        debounceTask?.cancel()
        guard preferences.isEnabled else { return }
        debounceTask = Task { @MainActor [weak self] in
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard let self, !Task.isCancelled else { return }
            await self.syncMessages(messages, localeCode: localeCode, cancelDebounce: false)
        }
    }

    package func syncMessages(_ messages: [MessageSummary], localeCode: String) async {
        await syncMessages(messages, localeCode: localeCode, cancelDebounce: true)
    }

    private func syncMessages(
        _ messages: [MessageSummary],
        localeCode: String,
        cancelDebounce: Bool
    ) async {
        guard preferences.isEnabled, !Task.isCancelled else { return }
        let generation = beginNextGeneration(cancelDebounce: cancelDebounce)

        await enqueueSerializedOperation(generation: generation) { [weak self] in
            guard let self, generation == self.operationGeneration, self.preferences.isEnabled else {
                return
            }

            let rawRecords = SpotlightSearchableRecord.buildRecords(
                from: messages,
                preferences: self.preferences,
                localeCode: localeCode
            )
            let targetRecords = SpotlightAiBilingualEngine.applyEnrichments(
                to: rawRecords,
                enrichments: self.bilingualEnrichmentsById,
                preferences: self.preferences
            )
            if targetRecords.isEmpty && self.lastIndexedRecordsById.isEmpty {
                return
            }

            let targetMap = Dictionary(uniqueKeysWithValues: targetRecords.map { ($0.uniqueIdentifier, $0) })
            let changedRecords = targetRecords.filter { self.lastIndexedRecordsById[$0.uniqueIdentifier] != $0 }
            let removedIdentifiers = self.lastIndexedRecordsById.keys.filter { targetMap[$0] == nil }

            if changedRecords.isEmpty && removedIdentifiers.isEmpty {
                self.indexedCount = targetRecords.count
                if self.lastIndexedAt == nil && !targetRecords.isEmpty {
                    self.lastIndexedAt = Date()
                }
                return
            }

            let activeBackend = self.backend
            do {
                if !removedIdentifiers.isEmpty {
                    try await activeBackend.delete(identifiers: removedIdentifiers)
                    for id in removedIdentifiers {
                        self.lastIndexedRecordsById.removeValue(forKey: id)
                    }
                    guard generation == self.operationGeneration, self.preferences.isEnabled else {
                        return
                    }
                }
                if !changedRecords.isEmpty {
                    try await activeBackend.index(records: changedRecords)
                    guard generation == self.operationGeneration, self.preferences.isEnabled else {
                        return
                    }
                }
                self.lastIndexedRecordsById = targetMap
                self.indexedCount = targetRecords.count
                self.lastIndexedAt = Date()
                self.lastError = nil
            } catch {
                guard generation == self.operationGeneration else { return }
                self.lastError = SpotlightIndexingL10n.userFacingErrorMessage(for: error, localeCode: localeCode)
            }
        }
    }

    package func reindexNow(messages: [MessageSummary], localeCode: String) async {
        debounceTask?.cancel()
        debounceTask = nil
        guard preferences.isEnabled else { return }
        let generation = beginNextGeneration(cancelDebounce: true)

        await enqueueSerializedOperation(generation: generation) { [weak self] in
            guard let self, generation == self.operationGeneration, self.preferences.isEnabled else {
                return
            }

            let rawRecords = SpotlightSearchableRecord.buildRecords(
                from: messages,
                preferences: self.preferences,
                localeCode: localeCode
            )
            let targetRecords = SpotlightAiBilingualEngine.applyEnrichments(
                to: rawRecords,
                enrichments: self.bilingualEnrichmentsById,
                preferences: self.preferences
            )
            let activeBackend = self.backend

            do {
                try await activeBackend.deleteAll()
                self.lastIndexedRecordsById = [:]
                self.indexedCount = 0
                self.lastIndexedAt = nil
                guard generation == self.operationGeneration, self.preferences.isEnabled else {
                    return
                }
                if !targetRecords.isEmpty {
                    try await activeBackend.index(records: targetRecords)
                    guard generation == self.operationGeneration, self.preferences.isEnabled else {
                        return
                    }
                }
                self.lastIndexedRecordsById = Dictionary(uniqueKeysWithValues: targetRecords.map { ($0.uniqueIdentifier, $0) })
                self.indexedCount = targetRecords.count
                self.lastIndexedAt = Date()
                self.lastError = nil
            } catch {
                guard generation == self.operationGeneration else { return }
                self.lastError = SpotlightIndexingL10n.userFacingErrorMessage(for: error, localeCode: localeCode)
            }
        }
    }

    package func clearIndex(localeCode: String = "en") async {
        let generation = beginNextGeneration(cancelDebounce: true)

        await enqueueSerializedOperation(generation: generation) { [weak self] in
            guard let self, generation == self.operationGeneration else { return }
            let activeBackend = self.backend

            do {
                try await activeBackend.deleteAll()
                guard generation == self.operationGeneration else { return }
                self.lastIndexedRecordsById = [:]
                self.indexedCount = 0
                self.lastIndexedAt = nil
                self.lastError = nil
            } catch {
                guard generation == self.operationGeneration else { return }
                self.lastError = SpotlightIndexingL10n.userFacingErrorMessage(for: error, localeCode: localeCode)
            }
        }
    }

    package func setEnabled(_ enabled: Bool, messages: [MessageSummary], localeCode: String) async {
        preferences.isEnabled = enabled
        SpotlightIndexingPreferences.save(preferences, to: defaults, isDemoMode: isDemoMode)
        if enabled {
            await reindexNow(messages: messages, localeCode: localeCode)
        } else {
            await clearIndex(localeCode: localeCode)
        }
    }

    package func setPrivacySubjectAndSenderOnly(_ privacyOnly: Bool, messages: [MessageSummary], localeCode: String) async {
        preferences.privacySubjectAndSenderOnly = privacyOnly
        SpotlightIndexingPreferences.save(preferences, to: defaults, isDemoMode: isDemoMode)
        if preferences.isEnabled {
            await reindexNow(messages: messages, localeCode: localeCode)
        }
    }

    package func setBilingualLanguagePack(_ pack: SpotlightBilingualLanguagePack) {
        bilingualLanguagePack = pack
        SpotlightAiEnrichmentStore.saveLanguagePack(pack, to: defaults, isDemoMode: isDemoMode)
    }

    package func applyBilingualEnrichments(
        _ entries: [SpotlightBilingualEnrichmentEntry],
        messages: [MessageSummary],
        localeCode: String
    ) async {
        for entry in entries {
            bilingualEnrichmentsById[entry.messageId] = entry
        }
        SpotlightAiEnrichmentStore.save(bilingualEnrichmentsById, to: defaults, isDemoMode: isDemoMode)
        if preferences.isEnabled && !messages.isEmpty {
            await syncMessages(messages, localeCode: localeCode)
        }
    }

    package func clearBilingualEnrichments(messages: [MessageSummary], localeCode: String) async {
        bilingualEnrichmentsById.removeAll()
        SpotlightAiEnrichmentStore.clear(from: defaults, isDemoMode: isDemoMode)
        if preferences.isEnabled && !messages.isEmpty {
            await syncMessages(messages, localeCode: localeCode)
        }
    }
}

/// Observes `store.messages`, demo mode, and locale changes on the main window to keep
/// the Spotlight index synchronized without polluting user preferences in `--demo`.
package struct SpotlightIndexSyncModifier: ViewModifier {
    @Bindable package var store: AppStore
    @State private var spotlight = SpotlightIndexingService.shared


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package func body(content: Content) -> some View {
        content
            .task {
                spotlight.configureForDemoIfNeeded(isDemo: store.isDemoMode || store.launchDemoMode)
                if !store.messages.isEmpty {
                    await spotlight.syncMessages(store.messages, localeCode: store.effectiveLocaleCode)
                }
            }
            .onChange(of: store.isDemoMode) { _, isDemo in
                if isDemo {
                    spotlight.configureForDemoIfNeeded(isDemo: true)
                    if !store.messages.isEmpty {
                        spotlight.scheduleSync(messages: store.messages, localeCode: store.effectiveLocaleCode, delayNanoseconds: 0)
                    }
                }
            }
            .onChange(of: store.messages) { _, newMessages in
                spotlight.configureForDemoIfNeeded(isDemo: store.isDemoMode || store.launchDemoMode)
                spotlight.scheduleSync(messages: newMessages, localeCode: store.effectiveLocaleCode)
            }
            .onChange(of: store.effectiveLocaleCode) { _, newLocale in
                guard !store.messages.isEmpty else { return }
                spotlight.scheduleSync(messages: store.messages, localeCode: newLocale)
            }
    }
}
