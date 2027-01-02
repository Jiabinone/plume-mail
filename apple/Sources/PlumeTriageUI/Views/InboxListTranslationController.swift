import Foundation
import Observation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit

@Observable
@MainActor
package final class InboxListTranslationController {
    package static let shared = InboxListTranslationController()

    private let defaults: UserDefaults
    package private(set) var isDemoMode: Bool
    package private(set) var appLocaleCode: String

    package var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            persistPreferences()
            if !isEnabled {
                cancelActiveStreamFireAndForget()
                isTranslating = false
                lastError = nil
                needsAiConfig = false
            }
        }
    }

    package var displayMode: ListTranslationDisplayMode {
        didSet {
            guard displayMode != oldValue else { return }
            persistPreferences()
        }
    }

    package var followsAppLanguage: Bool {
        didSet {
            guard followsAppLanguage != oldValue else { return }
            persistPreferences()
        }
    }

    package var explicitTargetLanguage: TranslationTargetLanguage {
        didSet {
            guard explicitTargetLanguage != oldValue else { return }
            persistPreferences()
        }
    }

    package var targetLanguage: TranslationTargetLanguage {
        followsAppLanguage
            ? TranslationTargetLanguage.from(code: appLocaleCode)
            : explicitTargetLanguage
    }

    package private(set) var translationsByKey: [String: ListRowTranslation] = [:]
    package private(set) var isTranslating: Bool = false
    package private(set) var translatedCount: Int = 0
    package private(set) var pendingCount: Int = 0
    package private(set) var lastError: String? = nil
    package private(set) var needsAiConfig: Bool = false
    package private(set) var activeStreamId: String? = nil

    private var syncGeneration: UInt64 = 0
    @ObservationIgnored private var activeCancelClient: PlumeAPIClient? = nil
    @ObservationIgnored private var streamWaitContinuation: CheckedContinuation<Void, Never>? = nil

    package init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        self.appLocaleCode = localeCode
        let prefs = ListTranslationPreferences.load(
            from: defaults,
            isDemoMode: isDemoMode,
            appLocaleCode: localeCode
        )
        self.isEnabled = prefs.isEnabled
        self.displayMode = prefs.displayMode
        self.followsAppLanguage = prefs.followsAppLanguage
        self.explicitTargetLanguage = prefs.explicitTargetLanguage
    }

    package func configureAppContext(isDemo: Bool, localeCode: String) {
        if isDemo && !isDemoMode {
            isDemoMode = true
        }
        if appLocaleCode != localeCode {
            appLocaleCode = localeCode
        }
    }

    package func toggleEnabled() {
        isEnabled.toggle()
    }

    package func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    package func setDisplayMode(_ mode: ListTranslationDisplayMode) {
        displayMode = mode
    }

    package func setFollowAppLanguage() {
        followsAppLanguage = true
    }

    package func setTargetLanguage(_ language: TranslationTargetLanguage) {
        followsAppLanguage = false
        explicitTargetLanguage = language
    }

    package func clearSessionTranslations() {
        cancelActiveStreamFireAndForget()
        translationsByKey.removeAll()
        isTranslating = false
        translatedCount = 0
        pendingCount = 0
        lastError = nil
        needsAiConfig = false
    }

    /// Cancels any active streaming batch translation cleanly via `ai.cancel_stream`.
    package func cancelActiveBatchTranslation(store: AppStore) async {
        syncGeneration &+= 1
        let streamToCancel = activeStreamId
        activeStreamId = nil
        activeCancelClient = nil
        isTranslating = false
        if let streamToCancel {
            InboxBatchTranslateStreamHub.shared.unregister(streamId: streamToCancel)
        }
        resumeStreamWaitIfNeeded()
        if let streamToCancel {
            _ = try? await store.client.aiCancelStream(streamId: streamToCancel)
        }
    }

    /// Returns the cached translation for `message` if list translation is currently enabled.
    package func displayTranslation(for message: MessageSummary) -> ListRowTranslation? {
        guard isEnabled else { return nil }
        let key = ListRowTranslation.cacheKey(messageId: message.id, target: targetLanguage)
        return translationsByKey[key]
    }

    /// Synchronizes translations for visible list messages in a single `ai.translate_batch_stream`
    /// round-trip:
    /// 1) Selects up to 24 foreign messages and skips already-hydrated in-memory hits;
    /// 2) Calls `ai.translate_batch_stream` to resolve all SQLite cached rows synchronously and
    ///    stream remaining rows incrementally via `InboxBatchTranslateStreamHub`;
    /// 3) Falls back to local `--demo` fixtures only if the daemon is unreachable in demo previews.
    package func syncVisibleMessages(
        _ messages: [MessageSummary],
        store: AppStore,
        forceRefresh: Bool = false
    ) async {
        syncGeneration &+= 1
        let generation = syncGeneration
        cancelActiveStreamFireAndForget()

        let demoActive = store.isDemoMode || store.launchDemoMode
        configureAppContext(isDemo: demoActive, localeCode: store.effectiveLocaleCode)

        guard isEnabled else {
            isTranslating = false
            translatedCount = 0
            pendingCount = 0
            lastError = nil
            needsAiConfig = false
            return
        }

        let target = targetLanguage
        let candidates = ListTranslationEngine.selectPendingMessages(
            messages,
            target: target,
            limit: ListTranslationEngine.maxVisibleMessagesPerSync
        )

        guard !candidates.isEmpty else {
            isTranslating = false
            translatedCount = 0
            pendingCount = 0
            lastError = nil
            needsAiConfig = false
            return
        }

        if forceRefresh {
            for msg in candidates {
                translationsByKey.removeValue(
                    forKey: ListRowTranslation.cacheKey(messageId: msg.id, target: target)
                )
            }
        }

        let memoryMisses: [MessageSummary] = candidates.filter { msg in
            if forceRefresh { return true }
            let key = ListRowTranslation.cacheKey(messageId: msg.id, target: target)
            return translationsByKey[key] == nil
        }

        let totalCount = candidates.count
        pendingCount = totalCount
        translatedCount = totalCount - memoryMisses.count

        guard !memoryMisses.isEmpty else {
            isTranslating = false
            lastError = nil
            needsAiConfig = false
            return
        }

        let inputs = memoryMisses.map { msg in
            BatchTranslateRowInput(
                messageId: msg.id,
                subject: msg.subject,
                snippet: msg.snippet,
                sourceLanguageCode: ListTranslationEngine.detectedSourceLanguage(for: msg)
            )
        }
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let streamId = UUID().uuidString

        activeStreamId = streamId
        activeCancelClient = store.client
        isTranslating = true
        lastError = nil
        needsAiConfig = false

        InboxBatchTranslateStreamHub.shared.register(
            streamId: streamId,
            onItem: { [weak self] item in
                guard let self,
                      self.syncGeneration == generation,
                      self.isEnabled else { return }
                self.applyBatchItem(item, target: target, candidates: candidates)
            },
            onCompleted: { [weak self] in
                guard let self, self.syncGeneration == generation else { return }
                if self.activeStreamId == streamId {
                    self.activeStreamId = nil
                    self.activeCancelClient = nil
                }
                self.isTranslating = false
                self.refreshTranslatedCount(for: candidates, target: target)
                self.resumeStreamWaitIfNeeded()
            },
            onError: { [weak self] errorMessage, canceled in
                guard let self, self.syncGeneration == generation else { return }
                if self.activeStreamId == streamId {
                    self.activeStreamId = nil
                    self.activeCancelClient = nil
                }
                self.isTranslating = false
                if !canceled {
                    if AiBriefingHelper.isNotConfiguredError(errorMessage) {
                        self.needsAiConfig = true
                        self.lastError = nil
                    } else {
                        self.lastError = errorMessage
                    }
                }
                self.resumeStreamWaitIfNeeded()
            }
        )

        do {
            let ack = try await store.client.aiTranslateBatchStream(
                items: inputs,
                targetLanguage: target.rawValue,
                tone: nil,
                forceRefresh: forceRefresh,
                streamId: streamId,
                glossary: glossaryParams
            )

            guard !Task.isCancelled, generation == syncGeneration, isEnabled else {
                cancelStreamLocallyIfMatching(streamId)
                return
            }

            for cached in ack.cachedItems {
                applyBatchItem(cached, target: target, candidates: candidates)
            }
            refreshTranslatedCount(for: candidates, target: target)

            if ack.pendingCount <= 0 {
                InboxBatchTranslateStreamHub.shared.unregister(streamId: streamId)
                if activeStreamId == streamId {
                    activeStreamId = nil
                    activeCancelClient = nil
                }
                isTranslating = false
                lastError = nil
                needsAiConfig = false
                return
            }

            await waitForStreamSettlement(streamId: streamId, generation: generation)
        } catch {
            InboxBatchTranslateStreamHub.shared.unregister(streamId: streamId)
            if activeStreamId == streamId {
                activeStreamId = nil
                activeCancelClient = nil
            }
            resumeStreamWaitIfNeeded()

            guard !Task.isCancelled, generation == syncGeneration, isEnabled else { return }

            if demoActive && !store.settings.ai.enabled {
                let demoRows = ListTranslationEngine.demoTranslations(for: memoryMisses, target: target)
                for row in demoRows {
                    let key = ListRowTranslation.cacheKey(messageId: row.messageId, target: target)
                    translationsByKey[key] = row
                }
                refreshTranslatedCount(for: candidates, target: target)
                isTranslating = false
                lastError = nil
                needsAiConfig = false
                return
            }

            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                needsAiConfig = true
                lastError = nil
            } else {
                lastError = message
            }
            isTranslating = false
        }
    }

    private func waitForStreamSettlement(streamId: String, generation: UInt64) async {
        guard activeStreamId == streamId,
              syncGeneration == generation,
              isEnabled,
              !Task.isCancelled else {
            return
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                guard self.activeStreamId == streamId,
                      self.syncGeneration == generation,
                      self.isEnabled,
                      !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                self.streamWaitContinuation = continuation
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelStreamLocallyIfMatching(streamId)
            }
        }
    }

    private func applyBatchItem(
        _ item: BatchTranslatedRowItem,
        target: TranslationTargetLanguage,
        candidates: [MessageSummary]
    ) {
        let row = ListRowTranslation(
            messageId: item.messageId,
            targetLanguage: target,
            sourceLanguageCode: item.sourceLanguageCode,
            translatedSubject: item.translatedSubject,
            translatedSnippet: item.translatedSnippet
        )
        let key = ListRowTranslation.cacheKey(messageId: row.messageId, target: target)
        translationsByKey[key] = row
        refreshTranslatedCount(for: candidates, target: target)
    }

    private func refreshTranslatedCount(
        for candidates: [MessageSummary],
        target: TranslationTargetLanguage
    ) {
        translatedCount = candidates.filter {
            translationsByKey[ListRowTranslation.cacheKey(messageId: $0.id, target: target)] != nil
        }.count
    }

    private func cancelActiveStreamFireAndForget() {
        guard let oldStreamId = activeStreamId else {
            resumeStreamWaitIfNeeded()
            return
        }
        let client = activeCancelClient
        activeStreamId = nil
        activeCancelClient = nil
        InboxBatchTranslateStreamHub.shared.unregister(streamId: oldStreamId)
        resumeStreamWaitIfNeeded()
        if let client {
            Task {
                _ = try? await client.aiCancelStream(streamId: oldStreamId)
            }
        }
    }

    private func cancelStreamLocallyIfMatching(_ streamId: String) {
        guard activeStreamId == streamId else {
            InboxBatchTranslateStreamHub.shared.unregister(streamId: streamId)
            return
        }
        cancelActiveStreamFireAndForget()
        isTranslating = false
    }

    private func resumeStreamWaitIfNeeded() {
        if let continuation = streamWaitContinuation {
            streamWaitContinuation = nil
            continuation.resume()
        }
    }

    private func persistPreferences() {
        let prefs = ListTranslationPreferences(
            isEnabled: isEnabled,
            displayMode: displayMode,
            followsAppLanguage: followsAppLanguage,
            explicitTargetLanguage: explicitTargetLanguage
        )
        prefs.save(to: defaults, isDemoMode: isDemoMode)
    }
}
