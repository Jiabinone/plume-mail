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
protocol SpotlightIndexBackend: Sendable {
    func index(records: [SpotlightSearchableRecord]) async throws
    func delete(identifiers: [String]) async throws
    func deleteAll() async throws
}

/// First-party `CoreSpotlight` backend backed by `CSSearchableIndex.default()`.
final class CoreSpotlightIndexBackend: SpotlightIndexBackend, @unchecked Sendable {
    func index(records: [SpotlightSearchableRecord]) async throws {
        guard !records.isEmpty, CSSearchableIndex.isIndexingAvailable() else { return }
        let items = records.map(Self.makeSearchableItem(from:))
        try await CSSearchableIndex.default().indexSearchableItems(items)
    }

    func delete(identifiers: [String]) async throws {
        guard !identifiers.isEmpty, CSSearchableIndex.isIndexingAvailable() else { return }
        try await CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: identifiers)
    }

    func deleteAll() async throws {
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
actor InMemorySpotlightIndexBackend: SpotlightIndexBackend {
    private var recordsById: [String: SpotlightSearchableRecord] = [:]

    func index(records: [SpotlightSearchableRecord]) async throws {
        for record in records {
            recordsById[record.uniqueIdentifier] = record
        }
    }

    func delete(identifiers: [String]) async throws {
        for id in identifiers {
            recordsById.removeValue(forKey: id)
        }
    }

    func deleteAll() async throws {
        recordsById.removeAll()
    }

    func currentCount() -> Int {
        recordsById.count
    }

    func allRecords() -> [SpotlightSearchableRecord] {
        Array(recordsById.values)
    }
}

@MainActor
@Observable
final class SpotlightIndexingService {
    static let shared = SpotlightIndexingService()

    private let defaults: UserDefaults
    private var backend: any SpotlightIndexBackend
    private var lastIndexedRecordsById: [String: SpotlightSearchableRecord] = [:]
    private var debounceTask: Task<Void, Never>?
    private var operationGeneration: UInt64 = 0
    private var activeOperationTask: Task<Void, Never>?
    private var activeOperationCount: Int = 0

    private(set) var isDemoMode: Bool
    var preferences: SpotlightIndexingPreferences
    private(set) var indexedCount: Int = 0
    private(set) var lastIndexedAt: Date? = nil
    private(set) var isIndexing: Bool = false
    private(set) var lastError: String? = nil

    init(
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
    }

    func configureForDemoIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            _ = beginNextGeneration(cancelDebounce: true)
            isDemoMode = true
            backend = InMemorySpotlightIndexBackend()
            preferences = SpotlightIndexingPreferences()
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

    func scheduleSync(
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

    func syncMessages(_ messages: [MessageSummary], localeCode: String) async {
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

            let targetRecords = SpotlightSearchableRecord.buildRecords(
                from: messages,
                preferences: self.preferences,
                localeCode: localeCode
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
                self.lastError = error.localizedDescription
            }
        }
    }

    func reindexNow(messages: [MessageSummary], localeCode: String) async {
        debounceTask?.cancel()
        debounceTask = nil
        guard preferences.isEnabled else { return }
        let generation = beginNextGeneration(cancelDebounce: true)

        await enqueueSerializedOperation(generation: generation) { [weak self] in
            guard let self, generation == self.operationGeneration, self.preferences.isEnabled else {
                return
            }

            let targetRecords = SpotlightSearchableRecord.buildRecords(
                from: messages,
                preferences: self.preferences,
                localeCode: localeCode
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
                self.lastError = error.localizedDescription
            }
        }
    }

    func clearIndex() async {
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
                self.lastError = error.localizedDescription
            }
        }
    }

    func setEnabled(_ enabled: Bool, messages: [MessageSummary], localeCode: String) async {
        preferences.isEnabled = enabled
        SpotlightIndexingPreferences.save(preferences, to: defaults, isDemoMode: isDemoMode)
        if enabled {
            await reindexNow(messages: messages, localeCode: localeCode)
        } else {
            await clearIndex()
        }
    }

    func setPrivacySubjectAndSenderOnly(_ privacyOnly: Bool, messages: [MessageSummary], localeCode: String) async {
        preferences.privacySubjectAndSenderOnly = privacyOnly
        SpotlightIndexingPreferences.save(preferences, to: defaults, isDemoMode: isDemoMode)
        if preferences.isEnabled {
            await reindexNow(messages: messages, localeCode: localeCode)
        }
    }
}

/// Observes `store.messages`, demo mode, and locale changes on the main window to keep
/// the Spotlight index synchronized without polluting user preferences in `--demo`.
struct SpotlightIndexSyncModifier: ViewModifier {
    @Bindable var store: AppStore
    @State private var spotlight = SpotlightIndexingService.shared

    func body(content: Content) -> some View {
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
