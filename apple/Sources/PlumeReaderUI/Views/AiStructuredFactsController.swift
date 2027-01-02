import Foundation
import Observation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit

@MainActor
@Observable
package final class AiStructuredFactsController {
    package static let shared = AiStructuredFactsController()

    package var reportsByMessageId: [String: AiStructuredFactsReport] = [:]
    package var loadingMessageIds: Set<String> = []
    package var errorsByMessageId: [String: String] = [:]
    package var collapsedMessageIds: Set<String> = []
    package var outputLanguageOverrideByMessageId: [String: String] = [:]
    package var liveStateByMessageId: [String: AiStructuredFactsLiveState] = [:]
    package var sheetDetail: MessageDetail? = nil
    package var preferredSheetCategory: AiFactCategory = .all

    @ObservationIgnored private var streamTasksByMessageId: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var activeRunTokenByMessageId: [String: UUID] = [:]
    @ObservationIgnored private var activeLiveStreamMessageId: String? = nil
    @ObservationIgnored private var activeLiveStreamId: String? = nil

    private init() {}

    package func report(for messageId: String) -> AiStructuredFactsReport? {
        reportsByMessageId[messageId]
    }

    package func isLoading(for messageId: String) -> Bool {
        loadingMessageIds.contains(messageId)
    }

    package func error(for messageId: String) -> String? {
        errorsByMessageId[messageId]
    }

    package func liveState(for messageId: String) -> AiStructuredFactsLiveState? {
        liveStateByMessageId[messageId]
    }

    package func isCollapsed(for messageId: String) -> Bool {
        collapsedMessageIds.contains(messageId)
    }

    package func toggleCollapsed(for messageId: String) {
        if collapsedMessageIds.contains(messageId) {
            collapsedMessageIds.remove(messageId)
        } else {
            collapsedMessageIds.insert(messageId)
        }
    }

    package func hasVisibleContent(for messageId: String) -> Bool {
        guard !messageId.isEmpty else { return false }
        return reportsByMessageId[messageId] != nil
            || loadingMessageIds.contains(messageId)
            || errorsByMessageId[messageId] != nil
            || (liveStateByMessageId[messageId]?.hasVisibleTraceOrTelemetry == true)
    }

    package func openStudio(for detail: MessageDetail, category: AiFactCategory = .all) {
        preferredSheetCategory = category
        sheetDetail = detail
    }

    package func closeStudio() {
        sheetDetail = nil
    }

    package func resolvedOutputLanguage(store: AppStore) -> String {
        AiStructuredFactsEngine.normalizedOutputLanguage(
            settingCode: store.settings.ai.outputLanguage,
            targetLanguage: store.settings.ai.targetLanguage,
            localeCode: store.effectiveLocaleCode
        )
    }

    package func effectiveOutputLanguage(for messageId: String, store: AppStore) -> String {
        if let override = outputLanguageOverrideByMessageId[messageId]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !override.isEmpty {
            return AiStructuredFactsEngine.normalizedOutputLanguage(
                settingCode: override,
                targetLanguage: store.settings.ai.targetLanguage,
                localeCode: store.effectiveLocaleCode
            )
        }
        return resolvedOutputLanguage(store: store)
    }

    package func cancelExtraction(for messageId: String, using client: PlumeAPIClient) {
        activeRunTokenByMessageId.removeValue(forKey: messageId)
        streamTasksByMessageId[messageId]?.cancel()
        streamTasksByMessageId.removeValue(forKey: messageId)
        loadingMessageIds.remove(messageId)

        var state = liveStateByMessageId[messageId] ?? AiStructuredFactsLiveState()
        state.isStreaming = false
        state.isReasoningActive = false
        state.wasCanceled = true
        if activeLiveStreamMessageId == messageId {
            let ownedStreamId = activeLiveStreamId
            activeLiveStreamMessageId = nil
            activeLiveStreamId = nil
            let hub = AiCompleteStreamHub.shared
            if let ownedStreamId, hub.activeStreamId == ownedStreamId {
                if !hub.reasoningText.isEmpty {
                    state.reasoningText = hub.reasoningText
                }
                if hub.ttftMs != nil || hub.elapsedMs > 0 || hub.glossaryInjectedCount > 0 {
                    state.telemetry = snapshotTelemetry(from: hub)
                }
                if hub.isStreaming {
                    Task { @MainActor in
                        if AiCompleteStreamHub.shared.activeStreamId == ownedStreamId {
                            await AiCompleteStreamHub.shared.cancel(using: client)
                        }
                    }
                }
            }
        }
        liveStateByMessageId[messageId] = state
    }

    package func loadCachedIfAvailable(for detail: MessageDetail, store: AppStore) async {
        let messageId = detail.summary.id
        let outLang = effectiveOutputLanguage(for: messageId, store: store)
        if let existing = reportsByMessageId[messageId], existing.outputLanguage == outLang {
            return
        }
        let key = AiStructuredFactsEngine.cacheKey(messageId: messageId, outputLanguage: outLang)
        guard let cachedJson = try? await store.client.getTranslationCache(key: key),
              let decoded = AiStructuredFactsEngine.decodeCache(cachedJson) else {
            return
        }
        let isDemoActive = isDemoModeActive(store: store)
        if decoded.isDemoFallback && store.settings.ai.enabled && !isDemoActive {
            return
        }
        reportsByMessageId[messageId] = decoded
    }

    package func extract(
        detail: MessageDetail,
        store: AppStore,
        outputLanguageOverride: String? = nil,
        forceRefresh: Bool = false
    ) async {
        let messageId = detail.summary.id
        if let outputLanguageOverride {
            let trimmed = outputLanguageOverride.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                outputLanguageOverrideByMessageId.removeValue(forKey: messageId)
            } else {
                outputLanguageOverrideByMessageId[messageId] = trimmed
            }
        }
        let outLang = effectiveOutputLanguage(for: messageId, store: store)
        let cacheKey = AiStructuredFactsEngine.cacheKey(messageId: messageId, outputLanguage: outLang)
        let isDemoActive = isDemoModeActive(store: store)

        collapsedMessageIds.remove(messageId)
        errorsByMessageId[messageId] = nil

        if !forceRefresh {
            if let existing = reportsByMessageId[messageId], existing.outputLanguage == outLang {
                if !(existing.isDemoFallback && store.settings.ai.enabled && !isDemoActive) {
                    return
                }
            }
            if let cachedJson = try? await store.client.getTranslationCache(key: keyOrFallback(cacheKey)),
               let decoded = AiStructuredFactsEngine.decodeCache(cachedJson) {
                if !(decoded.isDemoFallback && store.settings.ai.enabled && !isDemoActive) {
                    reportsByMessageId[messageId] = decoded
                    return
                }
            }
        }

        cancelExistingStreamIfNeeded(for: messageId, using: store.client)

        let shouldRunLocalDemo = isDemoActive && (!store.settings.ai.enabled || !store.isConnected)
        if shouldRunLocalDemo {
            let runToken = UUID()
            activeRunTokenByMessageId[messageId] = runToken
            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                await self.runDemoStreamingExtraction(
                    detail: detail,
                    store: store,
                    outLang: outLang,
                    cacheKey: cacheKey,
                    runToken: runToken
                )
            }
            streamTasksByMessageId[messageId] = task
            await task.value
        } else if store.settings.ai.enabled {
            let runToken = UUID()
            activeRunTokenByMessageId[messageId] = runToken
            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                await self.runLiveStreamingExtraction(
                    detail: detail,
                    store: store,
                    outLang: outLang,
                    cacheKey: cacheKey,
                    allowDemoFallback: isDemoActive,
                    runToken: runToken
                )
            }
            streamTasksByMessageId[messageId] = task
            await task.value
        } else {
            errorsByMessageId[messageId] = AiStructuredFactsL10n.string(
                "facts.error.ai_disabled",
                localeCode: store.effectiveLocaleCode
            )
        }
    }

    // MARK: - Live Responses API Streaming

    private func runLiveStreamingExtraction(
        detail: MessageDetail,
        store: AppStore,
        outLang: String,
        cacheKey: String,
        allowDemoFallback: Bool,
        runToken: UUID
    ) async {
        let messageId = detail.summary.id
        let hub = AiCompleteStreamHub.shared
        var ownedStreamId: String? = nil

        loadingMessageIds.insert(messageId)
        activeLiveStreamMessageId = messageId
        activeLiveStreamId = nil
        liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
            isStreaming: true,
            isReasoningActive: false
        )

        defer {
            if activeRunTokenByMessageId[messageId] == runToken {
                loadingMessageIds.remove(messageId)
                streamTasksByMessageId.removeValue(forKey: messageId)
                activeRunTokenByMessageId.removeValue(forKey: messageId)
                if activeLiveStreamMessageId == messageId {
                    activeLiveStreamMessageId = nil
                    activeLiveStreamId = nil
                }
            }
        }

        store.configureTranslationGlossaryForCurrentMode()
        let built = AiStructuredFactsStreamParser.buildStreamingExtractionPrompts(
            detail: detail,
            outputLanguage: outLang,
            localeCode: store.effectiveLocaleCode
        )

        let started = await hub.start(
            client: store.client,
            prompt: built.prompt,
            system: built.system,
            scenario: .analysis,
            outputLanguage: outLang,
            responseFormat: "json",
            glossary: nil,
            injectStoredGlossary: true
        )

        guard !Task.isCancelled, activeRunTokenByMessageId[messageId] == runToken else {
            if activeRunTokenByMessageId[messageId] == runToken {
                markCanceledState(for: messageId, from: hub, ownedStreamId: nil)
            }
            return
        }

        guard started else {
            if allowDemoFallback {
                if activeLiveStreamMessageId == messageId {
                    activeLiveStreamMessageId = nil
                    activeLiveStreamId = nil
                }
                await runDemoStreamingExtraction(
                    detail: detail,
                    store: store,
                    outLang: outLang,
                    cacheKey: cacheKey,
                    runToken: runToken
                )
                return
            }
            if hub.isStreaming {
                markCanceledState(for: messageId, from: hub, ownedStreamId: nil)
                return
            }
            let err = hub.errorMessage ?? "Failed to start streaming extraction"
            errorsByMessageId[messageId] = AiStructuredFactsL10n.formatted(
                "facts.error.generic",
                localeCode: store.effectiveLocaleCode,
                err
            )
            liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
                isStreaming: false,
                isReasoningActive: false,
                reasoningText: hub.reasoningText,
                progress: AiStructuredFactsStreamParser.inspectPartialJson(hub.streamedText),
                telemetry: snapshotTelemetry(from: hub),
                wasCanceled: hub.wasCanceled
            )
            return
        }

        ownedStreamId = hub.activeStreamId
        activeLiveStreamId = ownedStreamId

        while !Task.isCancelled
            && activeRunTokenByMessageId[messageId] == runToken
            && hub.isStreaming
            && hub.activeStreamId == ownedStreamId
        {
            liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
                isStreaming: true,
                isReasoningActive: hub.isReasoningActive,
                reasoningText: hub.reasoningText,
                progress: AiStructuredFactsStreamParser.inspectPartialJson(hub.streamedText),
                telemetry: snapshotTelemetry(from: hub),
                wasCanceled: false
            )
            try? await Task.sleep(for: .milliseconds(75))
        }

        guard activeRunTokenByMessageId[messageId] == runToken else { return }

        let preemptedByOtherStream = (hub.activeStreamId != nil && hub.activeStreamId != ownedStreamId)
            || (hub.isStreaming && hub.activeStreamId != ownedStreamId)
        if Task.isCancelled
            || preemptedByOtherStream
            || hub.wasCanceled
            || liveStateByMessageId[messageId]?.wasCanceled == true
        {
            markCanceledState(
                for: messageId,
                from: hub,
                ownedStreamId: preemptedByOtherStream ? nil : ownedStreamId
            )
            return
        }

        let rawResponse = hub.streamedText
        let finalProgress = AiStructuredFactsStreamParser.inspectPartialJson(rawResponse)
        let finalTelemetry = snapshotTelemetry(from: hub)
        let finalReasoning = hub.reasoningText

        if let err = hub.errorMessage,
           !err.isEmpty,
           rawResponse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if allowDemoFallback {
                if activeLiveStreamMessageId == messageId {
                    activeLiveStreamMessageId = nil
                    activeLiveStreamId = nil
                }
                await runDemoStreamingExtraction(
                    detail: detail,
                    store: store,
                    outLang: outLang,
                    cacheKey: cacheKey,
                    runToken: runToken
                )
                return
            }
            errorsByMessageId[messageId] = AiStructuredFactsL10n.formatted(
                "facts.error.generic",
                localeCode: store.effectiveLocaleCode,
                err
            )
            liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
                isStreaming: false,
                isReasoningActive: false,
                reasoningText: finalReasoning,
                progress: finalProgress,
                telemetry: finalTelemetry,
                wasCanceled: false
            )
            return
        }

        let parsed = AiStructuredFactsEngine.parseReport(
            rawResponse: rawResponse,
            messageId: messageId,
            outputLanguage: outLang
        )
        reportsByMessageId[messageId] = parsed
        if let encoded = AiStructuredFactsEngine.encodeCache(parsed) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
        guard activeRunTokenByMessageId[messageId] == runToken else { return }
        liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
            isStreaming: false,
            isReasoningActive: false,
            reasoningText: finalReasoning,
            progress: finalProgress,
            telemetry: finalTelemetry,
            wasCanceled: false
        )
    }

    // MARK: - Deterministic `--demo` Chunked Streaming

    private func runDemoStreamingExtraction(
        detail: MessageDetail,
        store: AppStore,
        outLang: String,
        cacheKey: String,
        runToken: UUID
    ) async {
        let messageId = detail.summary.id
        let locale = store.effectiveLocaleCode

        loadingMessageIds.insert(messageId)
        defer {
            if activeRunTokenByMessageId[messageId] == runToken {
                loadingMessageIds.remove(messageId)
                streamTasksByMessageId.removeValue(forKey: messageId)
                activeRunTokenByMessageId.removeValue(forKey: messageId)
            }
        }

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryCount = max(1, TranslationGlossaryStore.shared.enabledCount)
        let demoSeed = AiStructuredFactsEngine.demoReport(
            for: detail,
            outputLanguage: outLang,
            localeCode: locale
        )
        let plan = AiStructuredFactsStreamParser.buildDemoStreamPlan(
            detail: detail,
            report: demoSeed,
            outputLanguage: outLang,
            localeCode: locale
        )

        let startedAt = Date()
        let demoTtftMs = 92
        var reasoningBuffer = ""
        var jsonBuffer = ""

        liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
            isStreaming: true,
            isReasoningActive: true,
            reasoningText: "",
            progress: .empty,
            telemetry: AiStructuredFactsStreamTelemetry(
                ttftMs: demoTtftMs,
                elapsedMs: 0,
                charsPerSecond: 0,
                glossaryInjectedCount: glossaryCount,
                isDemo: true
            ),
            wasCanceled: false
        )

        for chunk in plan.reasoningChunks {
            guard !Task.isCancelled, activeRunTokenByMessageId[messageId] == runToken else {
                if activeRunTokenByMessageId[messageId] == runToken {
                    markDemoCanceled(for: messageId, reasoning: reasoningBuffer, json: jsonBuffer, startedAt: startedAt, ttftMs: demoTtftMs, glossaryCount: glossaryCount)
                }
                return
            }
            reasoningBuffer.append(chunk)
            let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
            let speed = Double(reasoningBuffer.count) / max(0.05, Double(elapsedMs) / 1000.0)
            liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
                isStreaming: true,
                isReasoningActive: true,
                reasoningText: reasoningBuffer,
                progress: .empty,
                telemetry: AiStructuredFactsStreamTelemetry(
                    ttftMs: demoTtftMs,
                    elapsedMs: elapsedMs,
                    charsPerSecond: speed,
                    glossaryInjectedCount: glossaryCount,
                    isDemo: true
                ),
                wasCanceled: false
            )
            try? await Task.sleep(for: .milliseconds(65))
        }

        for chunk in plan.jsonChunks {
            guard !Task.isCancelled, activeRunTokenByMessageId[messageId] == runToken else {
                if activeRunTokenByMessageId[messageId] == runToken {
                    markDemoCanceled(for: messageId, reasoning: reasoningBuffer, json: jsonBuffer, startedAt: startedAt, ttftMs: demoTtftMs, glossaryCount: glossaryCount)
                }
                return
            }
            jsonBuffer.append(chunk)
            let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
            let speed = Double(jsonBuffer.count) / max(0.05, Double(elapsedMs) / 1000.0)
            liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
                isStreaming: true,
                isReasoningActive: false,
                reasoningText: reasoningBuffer,
                progress: AiStructuredFactsStreamParser.inspectPartialJson(jsonBuffer),
                telemetry: AiStructuredFactsStreamTelemetry(
                    ttftMs: demoTtftMs,
                    elapsedMs: elapsedMs,
                    charsPerSecond: speed,
                    glossaryInjectedCount: glossaryCount,
                    isDemo: true
                ),
                wasCanceled: false
            )
            try? await Task.sleep(for: .milliseconds(26))
        }

        guard !Task.isCancelled, activeRunTokenByMessageId[messageId] == runToken else {
            if activeRunTokenByMessageId[messageId] == runToken {
                markDemoCanceled(for: messageId, reasoning: reasoningBuffer, json: jsonBuffer, startedAt: startedAt, ttftMs: demoTtftMs, glossaryCount: glossaryCount)
            }
            return
        }

        var parsed = AiStructuredFactsEngine.parseReport(
            rawResponse: jsonBuffer,
            messageId: messageId,
            outputLanguage: outLang,
            defaultSourceLanguage: demoSeed.sourceLanguage
        )
        parsed.isDemoFallback = true
        reportsByMessageId[messageId] = parsed
        if let encoded = AiStructuredFactsEngine.encodeCache(parsed) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
        guard activeRunTokenByMessageId[messageId] == runToken else { return }

        let totalElapsedMs = max(120, Int(Date().timeIntervalSince(startedAt) * 1000.0))
        let finalSpeed = Double(max(1, jsonBuffer.count)) / (Double(totalElapsedMs) / 1000.0)
        liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
            isStreaming: false,
            isReasoningActive: false,
            reasoningText: reasoningBuffer,
            progress: AiStructuredFactsStreamParser.inspectPartialJson(jsonBuffer),
            telemetry: AiStructuredFactsStreamTelemetry(
                ttftMs: demoTtftMs,
                elapsedMs: totalElapsedMs,
                charsPerSecond: finalSpeed,
                glossaryInjectedCount: glossaryCount,
                isDemo: true
            ),
            wasCanceled: false
        )
    }

    // MARK: - Helpers

    private func isDemoModeActive(store: AppStore) -> Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func keyOrFallback(_ key: String) -> String { key }

    private func cancelExistingStreamIfNeeded(for messageId: String, using client: PlumeAPIClient) {
        if let otherId = activeLiveStreamMessageId, otherId != messageId {
            cancelExtraction(for: otherId, using: client)
        }
        activeRunTokenByMessageId.removeValue(forKey: messageId)
        if let existingTask = streamTasksByMessageId[messageId] {
            existingTask.cancel()
            streamTasksByMessageId.removeValue(forKey: messageId)
        }
        if activeLiveStreamMessageId == messageId {
            let ownedStreamId = activeLiveStreamId
            activeLiveStreamMessageId = nil
            activeLiveStreamId = nil
            if let ownedStreamId, AiCompleteStreamHub.shared.activeStreamId == ownedStreamId {
                Task { @MainActor in
                    if AiCompleteStreamHub.shared.activeStreamId == ownedStreamId {
                        await AiCompleteStreamHub.shared.cancel(using: client)
                    }
                }
            }
        }
    }

    private func snapshotTelemetry(from hub: AiCompleteStreamHub) -> AiStructuredFactsStreamTelemetry {
        AiStructuredFactsStreamTelemetry(
            ttftMs: hub.ttftMs,
            elapsedMs: hub.elapsedMs,
            charsPerSecond: hub.charsPerSecond,
            glossaryInjectedCount: hub.glossaryInjectedCount,
            isDemo: hub.isDemoStream
        )
    }

    private func markCanceledState(
        for messageId: String,
        from hub: AiCompleteStreamHub,
        ownedStreamId: String?
    ) {
        var state = liveStateByMessageId[messageId] ?? AiStructuredFactsLiveState()
        state.isStreaming = false
        state.isReasoningActive = false
        state.wasCanceled = true
        let hubMatchesOwner = ownedStreamId != nil
            && (hub.activeStreamId == nil || hub.activeStreamId == ownedStreamId)
        if hubMatchesOwner {
            if !hub.reasoningText.isEmpty {
                state.reasoningText = hub.reasoningText
            }
            if !hub.streamedText.isEmpty {
                state.progress = AiStructuredFactsStreamParser.inspectPartialJson(hub.streamedText)
            }
            state.telemetry = snapshotTelemetry(from: hub)
        }
        liveStateByMessageId[messageId] = state
    }

    private func markDemoCanceled(
        for messageId: String,
        reasoning: String,
        json: String,
        startedAt: Date,
        ttftMs: Int,
        glossaryCount: Int
    ) {
        let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
        let speed = Double(max(reasoning.count, json.count)) / max(0.05, Double(elapsedMs) / 1000.0)
        liveStateByMessageId[messageId] = AiStructuredFactsLiveState(
            isStreaming: false,
            isReasoningActive: false,
            reasoningText: reasoning,
            progress: AiStructuredFactsStreamParser.inspectPartialJson(json),
            telemetry: AiStructuredFactsStreamTelemetry(
                ttftMs: ttftMs,
                elapsedMs: elapsedMs,
                charsPerSecond: speed,
                glossaryInjectedCount: glossaryCount,
                isDemo: true
            ),
            wasCanceled: true
        )
    }
}
