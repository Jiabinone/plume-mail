import Foundation
import Observation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit

/// `@MainActor @Observable` singleton controller managing inline live-streaming AI search
/// answers via `AiCompleteStreamHub.shared`, deterministic `--demo` streaming, in-memory
/// session caching, and instant `ai.cancel_stream` cancellation.
@MainActor
@Observable
package final class SearchAiAnswerController {
    package static let shared = SearchAiAnswerController()

    package private(set) var cache: [SearchAiAnswerCacheKey: SearchAiAnswerSynthesis] = [:]
    package private(set) var activeKey: SearchAiAnswerCacheKey? = nil

    package private(set) var isStartingLiveStream: Bool = false
    package private(set) var ownedLiveStreamId: String? = nil
    package private(set) var isDemoStreaming: Bool = false
    package private(set) var isReasoningActive: Bool = false

    package private(set) var liveRawText: String = ""
    package private(set) var liveReasoning: String = ""
    package private(set) var errorMessage: String? = nil
    package private(set) var needsAiSetup: Bool = false

    package private(set) var glossaryInjectedCount: Int = 0
    package private(set) var ttftMs: Int? = nil
    package private(set) var elapsedMs: Int = 0
    package private(set) var charsPerSecond: Double = 0
    package private(set) var isCurrentStreamDemo: Bool = false

    package var selectedOutputLanguage: SearchAiAnswerOutputLanguage = .auto
    package var isExpanded: Bool = true
    package var isReasoningExpanded: Bool = false
    package var userToggledReasoning: Bool = false

    @ObservationIgnored private var streamTask: Task<Void, Never>? = nil
    @ObservationIgnored private var generation: UInt64 = 0

    package init() {}

    package var isLiveStreamingActive: Bool {
        if isStartingLiveStream {
            return true
        }
        guard let ownedId = ownedLiveStreamId else { return false }
        let hub = AiCompleteStreamHub.shared
        return hub.isStreaming && hub.activeStreamId == ownedId
    }

    package var isAnyStreaming: Bool {
        isDemoStreaming || isLiveStreamingActive
    }

    package func synthesis(for key: SearchAiAnswerCacheKey) -> SearchAiAnswerSynthesis? {
        cache[key]
    }

    package func liveSnapshot(for key: SearchAiAnswerCacheKey) -> SearchAiAnswerStreamSnapshot? {
        guard activeKey == key, isAnyStreaming else { return nil }

        if isDemoStreaming {
            return SearchAiAnswerStreamSnapshot(
                query: key.normalizedQuery,
                isStreaming: true,
                isReasoningActive: isReasoningActive,
                displayText: SearchAiAnswerEngine.extractDisplayableStreamText(from: liveRawText),
                reasoningText: liveReasoning,
                ttftMs: ttftMs,
                elapsedMs: elapsedMs,
                charsPerSecond: charsPerSecond,
                glossaryInjectedCount: glossaryInjectedCount,
                isDemo: true
            )
        }

        let hub = AiCompleteStreamHub.shared
        let ownsHub = isStartingLiveStream || (ownedLiveStreamId != nil && hub.activeStreamId == ownedLiveStreamId)
        let rawText = ownsHub ? hub.streamedText : liveRawText
        let trace = ownsHub ? hub.reasoningText : liveReasoning
        let reasoningActive = ownsHub ? hub.isReasoningActive : isReasoningActive
        let ttft = ownsHub ? hub.ttftMs : ttftMs
        let elapsed = ownsHub ? hub.elapsedMs : elapsedMs
        let cps = ownsHub ? hub.charsPerSecond : charsPerSecond
        let glossary = ownsHub ? hub.glossaryInjectedCount : glossaryInjectedCount
        let demoFlag = ownsHub ? hub.isDemoStream : isCurrentStreamDemo

        return SearchAiAnswerStreamSnapshot(
            query: key.normalizedQuery,
            isStreaming: true,
            isReasoningActive: reasoningActive,
            displayText: SearchAiAnswerEngine.extractDisplayableStreamText(from: rawText),
            reasoningText: trace,
            ttftMs: ttft,
            elapsedMs: elapsed,
            charsPerSecond: cps,
            glossaryInjectedCount: glossary,
            isDemo: demoFlag
        )
    }

    // MARK: - Actions

    package func startSynthesis(
        query: String,
        messages: [MessageSummary],
        store: AppStore,
        forceRefresh: Bool = false
    ) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return }

        let sources = SearchAiAnswerEngine.topSourceMessages(from: messages)
        let localeCode = store.effectiveLocaleCode
        let langChoice = selectedOutputLanguage
        let key = SearchAiAnswerCacheKey(
            query: trimmedQuery,
            messages: sources,
            outputLanguage: langChoice,
            appLocaleCode: localeCode
        )

        if !forceRefresh, let cached = cache[key], !cached.wasCanceled {
            activeKey = key
            isExpanded = true
            errorMessage = nil
            needsAiSetup = false
            return
        }

        stopActiveStreamSilently(client: store.client)
        generation &+= 1
        let currentGen = generation

        activeKey = key
        isExpanded = true
        errorMessage = nil
        needsAiSetup = false
        liveRawText = ""
        liveReasoning = ""
        isReasoningActive = false
        ttftMs = nil
        elapsedMs = 0
        charsPerSecond = 0
        glossaryInjectedCount = 0
        userToggledReasoning = false
        isReasoningExpanded = true

        let aiEnabled = store.settings.ai.enabled
        let isDemo = store.isDemoMode || store.launchDemoMode

        if aiEnabled {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
            let prompts = SearchAiAnswerEngine.buildPrompts(
                query: trimmedQuery,
                messages: sources,
                outputLanguage: langChoice,
                localeCode: localeCode
            )
            let outputLangParam = langChoice.aiOutputLanguageParam
            isStartingLiveStream = true
            isCurrentStreamDemo = isDemo

            streamTask = Task { @MainActor [weak self] in
                let hub = AiCompleteStreamHub.shared
                let started = await hub.start(
                    client: store.client,
                    prompt: prompts.prompt,
                    system: prompts.system,
                    scenario: .analysis,
                    outputLanguage: outputLangParam,
                    responseFormat: nil,
                    glossary: nil,
                    injectStoredGlossary: true
                )

                guard let self, !Task.isCancelled, self.generation == currentGen else { return }
                self.isStartingLiveStream = false

                guard started else {
                    self.ownedLiveStreamId = nil
                    self.errorMessage = hub.errorMessage
                    return
                }

                if hub.isStreaming, let sid = hub.activeStreamId {
                    self.ownedLiveStreamId = sid
                    while !Task.isCancelled,
                          self.generation == currentGen,
                          hub.isStreaming,
                          hub.activeStreamId == sid {
                        self.syncMetrics(from: hub)
                        try? await Task.sleep(for: .milliseconds(50))
                    }
                }

                guard !Task.isCancelled, self.generation == currentGen else { return }
                self.syncMetrics(from: hub)
                self.ownedLiveStreamId = nil

                let trimmedRaw = hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let err = hub.errorMessage, !err.isEmpty, trimmedRaw.isEmpty {
                    self.errorMessage = err
                    return
                }

                if !trimmedRaw.isEmpty {
                    let synthesis = SearchAiAnswerEngine.parseCompletedResponse(
                        rawText: trimmedRaw,
                        reasoningTrace: hub.reasoningText,
                        query: trimmedQuery,
                        messages: sources,
                        outputLanguage: langChoice,
                        localeCode: localeCode,
                        glossaryInjectedCount: hub.glossaryInjectedCount,
                        ttftMs: hub.ttftMs,
                        elapsedMs: hub.elapsedMs,
                        charsPerSecond: hub.charsPerSecond,
                        isDemo: hub.isDemoStream,
                        wasCanceled: hub.wasCanceled
                    )
                    self.cache[key] = synthesis
                }

                if !self.userToggledReasoning {
                    self.isReasoningExpanded = false
                }
            }
            return
        }

        if isDemo {
            let plan = SearchAiAnswerEngine.buildDemoStreamPlan(
                query: trimmedQuery,
                messages: sources,
                outputLanguage: langChoice,
                localeCode: localeCode
            )
            isDemoStreaming = true
            isReasoningActive = true
            isCurrentStreamDemo = true
            glossaryInjectedCount = plan.glossaryInjectedCount
            ttftMs = 68

            streamTask = Task { @MainActor [weak self] in
                let startedAt = Date()
                for step in plan.reasoningSteps {
                    guard let self, !Task.isCancelled, self.generation == currentGen else { return }
                    self.liveReasoning.append(step)
                    self.updateDemoTiming(startedAt: startedAt)
                    try? await Task.sleep(for: .milliseconds(75))
                }

                guard let self, !Task.isCancelled, self.generation == currentGen else { return }
                self.isReasoningActive = false

                for chunk in plan.answerChunks {
                    guard !Task.isCancelled, self.generation == currentGen else { return }
                    self.liveRawText.append(chunk)
                    self.updateDemoTiming(startedAt: startedAt)
                    try? await Task.sleep(for: .milliseconds(20))
                }

                guard !Task.isCancelled, self.generation == currentGen else { return }
                self.updateDemoTiming(startedAt: startedAt)
                let synthesis = SearchAiAnswerEngine.parseCompletedResponse(
                    rawText: plan.finalRawText,
                    reasoningTrace: self.liveReasoning,
                    query: trimmedQuery,
                    messages: sources,
                    outputLanguage: langChoice,
                    localeCode: localeCode,
                    glossaryInjectedCount: plan.glossaryInjectedCount,
                    ttftMs: self.ttftMs,
                    elapsedMs: self.elapsedMs,
                    charsPerSecond: self.charsPerSecond,
                    isDemo: true,
                    wasCanceled: false
                )
                self.isDemoStreaming = false
                self.cache[key] = synthesis
                if !self.userToggledReasoning {
                    self.isReasoningExpanded = false
                }
            }
            return
        }

        needsAiSetup = true
    }

    package func stop(query: String, messages: [MessageSummary], store: AppStore) {
        let wasDemo = isDemoStreaming
        let wasLive = isLiveStreamingActive
        guard wasDemo || wasLive else { return }

        let hub = AiCompleteStreamHub.shared
        let rawSnapshot: String
        let traceSnapshot: String
        let ttftSnapshot: Int?
        let elapsedSnapshot: Int
        let cpsSnapshot: Double
        let glossarySnapshot: Int
        let demoFlagSnapshot: Bool

        if wasDemo {
            rawSnapshot = liveRawText
            traceSnapshot = liveReasoning
            ttftSnapshot = ttftMs
            elapsedSnapshot = elapsedMs
            cpsSnapshot = charsPerSecond
            glossarySnapshot = glossaryInjectedCount
            demoFlagSnapshot = true
        } else {
            rawSnapshot = hub.streamedText
            traceSnapshot = hub.reasoningText
            ttftSnapshot = hub.ttftMs
            elapsedSnapshot = hub.elapsedMs
            cpsSnapshot = hub.charsPerSecond
            glossarySnapshot = hub.glossaryInjectedCount
            demoFlagSnapshot = hub.isDemoStream
        }

        generation &+= 1
        streamTask?.cancel()
        streamTask = nil
        isDemoStreaming = false
        isStartingLiveStream = false
        isReasoningActive = false

        if wasLive {
            ownedLiveStreamId = nil
            let client = store.client
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: client)
            }
        }

        let sources = SearchAiAnswerEngine.topSourceMessages(from: messages)
        let localeCode = store.effectiveLocaleCode
        let langChoice = selectedOutputLanguage
        let key = SearchAiAnswerCacheKey(
            query: query,
            messages: sources,
            outputLanguage: langChoice,
            appLocaleCode: localeCode
        )
        let cleanedRaw = SearchAiAnswerEngine.extractDisplayableStreamText(from: rawSnapshot)
        if !cleanedRaw.isEmpty {
            cache[key] = SearchAiAnswerEngine.parseCompletedResponse(
                rawText: cleanedRaw,
                reasoningTrace: traceSnapshot,
                query: query,
                messages: sources,
                outputLanguage: langChoice,
                localeCode: localeCode,
                glossaryInjectedCount: glossarySnapshot,
                ttftMs: ttftSnapshot,
                elapsedMs: elapsedSnapshot,
                charsPerSecond: cpsSnapshot,
                isDemo: demoFlagSnapshot,
                wasCanceled: true
            )
        }

        if !userToggledReasoning {
            isReasoningExpanded = false
        }
    }

    package func handleQueryContextChanged(to normalizedQuery: String, client: PlumeAPIClient) {
        guard isAnyStreaming else { return }
        if activeKey?.normalizedQuery != normalizedQuery {
            stopActiveStreamSilently(client: client)
        }
    }

    // MARK: - Private Helpers

    private func stopActiveStreamSilently(client: PlumeAPIClient) {
        let wasLive = isLiveStreamingActive
        generation &+= 1
        streamTask?.cancel()
        streamTask = nil
        isDemoStreaming = false
        isStartingLiveStream = false
        isReasoningActive = false
        if wasLive {
            ownedLiveStreamId = nil
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: client)
            }
        }
    }

    private func syncMetrics(from hub: AiCompleteStreamHub) {
        liveRawText = hub.streamedText
        liveReasoning = hub.reasoningText
        isReasoningActive = hub.isReasoningActive
        ttftMs = hub.ttftMs
        elapsedMs = hub.elapsedMs
        charsPerSecond = hub.charsPerSecond
        glossaryInjectedCount = hub.glossaryInjectedCount
        isCurrentStreamDemo = hub.isDemoStream
    }

    private func updateDemoTiming(startedAt: Date) {
        let seconds = max(0.05, Date().timeIntervalSince(startedAt))
        elapsedMs = max(50, Int(seconds * 1000.0))
        let count = liveRawText.isEmpty ? liveReasoning.count : liveRawText.count
        charsPerSecond = Double(max(1, count)) / seconds
    }
}
