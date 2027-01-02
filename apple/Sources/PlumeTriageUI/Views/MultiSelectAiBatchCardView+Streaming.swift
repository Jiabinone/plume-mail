import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension MultiSelectAiBatchCardView {
    var streamHub: BatchAnalyzeStreamHub { BatchAnalyzeStreamHub.shared }

    var isStreamForCurrentSelection: Bool {
        !selectionFingerprint.isEmpty && streamHub.selectionFingerprint == selectionFingerprint
    }

    var isLiveStreamingForSelection: Bool {
        isStreamForCurrentSelection && streamHub.isStreaming
    }

    var activeStreamLens: MultiSelectAiLens {
        isStreamForCurrentSelection ? MultiSelectAiLens(rawMode: streamHub.activeLensMode) : selectedLens
    }

    var shouldShowStreamBanner: Bool {
        guard isStreamForCurrentSelection else { return false }
        let hasReasoning = streamHub.isReasoningActive
            || !streamHub.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasPartialProse = !streamHub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return streamHub.isStreaming || hasReasoning || (streamHub.wasCanceled && hasPartialProse)
    }

    /// Triggers live streaming batch analysis via `ai.batch_analyze_stream`, falling back
    /// automatically to legacy `ai.batch_analyze` if connected to an older daemon.
    func triggerStreamingAnalysis(forceRefresh: Bool) {
        let ids = MultiSelectAiBatchEngine.cappedMessageIds(for: targets)
        guard !ids.isEmpty else { return }

        let fingerprint = selectionFingerprint
        let lens = selectedLens
        let explicitLang = outputLanguageOption.rpcValue
        let requestUiLocale = localeCode
        let client = store.client

        analyzeTask?.cancel()
        errorMessage = nil
        isAnalyzing = true

        analyzeTask = Task { @MainActor in
            do {
                let ack = try await streamHub.start(
                    client: client,
                    selectionFingerprint: fingerprint,
                    messageIds: ids,
                    mode: lens.rawValue,
                    outputLanguage: explicitLang,
                    uiLocale: requestUiLocale,
                    forceRefresh: forceRefresh,
                    injectStoredGlossary: true
                )
                guard !Task.isCancelled, self.selectionFingerprint == fingerprint else { return }

                if ack.cached, let cachedResult = ack.result {
                    let mapped = mapBatchResult(cachedResult, fingerprint: fingerprint)
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        self.report = mapped
                        self.isAnalyzing = false
                    }
                }
            } catch {
                guard !Task.isCancelled, self.selectionFingerprint == fingerprint else { return }

                if Self.isMethodNotFoundError(error) {
                    await runLegacyBatchAnalysisFallback(
                        client: client,
                        ids: ids,
                        fingerprint: fingerprint,
                        lens: lens,
                        explicitLang: explicitLang,
                        requestUiLocale: requestUiLocale,
                        forceRefresh: forceRefresh
                    )
                    return
                }

                let friendly = friendlyBatchError(error.localizedDescription)
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    self.errorMessage = friendly
                    self.isAnalyzing = false
                }
            }
        }
    }

    func stopStreamingAnalysis() {
        analyzeTask?.cancel()
        analyzeTask = nil
        let client = store.client
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isAnalyzing = false
        }
        Task { @MainActor in
            await streamHub.cancel(client: client)
            store.showActionToast(
                MultiSelectBatchStreamL10n.string("batch.stream.toast.stopped", localeCode: localeCode)
            )
        }
    }

    func handleStreamCompletionChange(_ result: AiBatchAnalyzeResult?) {
        guard isStreamForCurrentSelection, let result else { return }
        let mapped = mapBatchResult(result, fingerprint: selectionFingerprint)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            self.report = mapped
            self.errorMessage = nil
            self.isAnalyzing = false
        }
    }

    func handleStreamErrorChange(_ err: String?) {
        guard isStreamForCurrentSelection,
              let err,
              !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        let friendly = friendlyBatchError(err)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            self.errorMessage = friendly
            self.isAnalyzing = false
        }
    }

    func handleStreamActiveChange(_ streaming: Bool) {
        guard isStreamForCurrentSelection else { return }
        if !streaming && isAnalyzing {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                self.isAnalyzing = false
            }
        }
    }

    func resetStreamOnSelectionChange() {
        analyzeTask?.cancel()
        analyzeTask = nil
        let previousStreamId = streamHub.activeStreamId
        let client = store.client
        streamHub.reset()
        if let previousStreamId {
            Task {
                _ = try? await client.aiCancelStream(streamId: previousStreamId)
            }
        }
    }

    func cancelStreamOnDisappear() {
        analyzeTask?.cancel()
        analyzeTask = nil
        guard isLiveStreamingForSelection else { return }
        let client = store.client
        Task { @MainActor in
            await streamHub.cancel(client: client)
        }
    }

    func mapBatchResult(
        _ raw: AiBatchAnalyzeResult,
        fingerprint: String
    ) -> MultiSelectAiBatchReport {
        MultiSelectAiBatchReport(
            selectionFingerprint: fingerprint,
            lens: MultiSelectAiLens(rawMode: raw.mode),
            outputLanguage: raw.outputLanguage,
            headline: raw.headline,
            keyFindings: raw.keyFindings,
            comparisonRows: raw.comparisonRows.map {
                MultiSelectAiFactRow(
                    messageId: $0.messageId,
                    sender: $0.sender,
                    topic: $0.topic,
                    keyValue: $0.keyValue,
                    detectedLanguage: $0.detectedLanguage,
                    translatedSummary: $0.translatedSummary
                )
            },
            triageItems: raw.triageItems.map {
                MultiSelectAiTriageItem(
                    messageId: $0.messageId,
                    priority: MultiSelectAiPriority(rawPriority: $0.priority),
                    recommendedAction: MultiSelectAiRecommendedAction(rawAction: $0.recommendedAction),
                    reason: $0.reason
                )
            },
            analyzedCount: raw.analyzedCount,
            languagesDetected: raw.languagesDetected,
            cached: raw.cached
        )
    }

    // MARK: - Legacy Non-Streaming Fallback

    private func runLegacyBatchAnalysisFallback(
        client: PlumeAPIClient,
        ids: [String],
        fingerprint: String,
        lens: MultiSelectAiLens,
        explicitLang: String?,
        requestUiLocale: String,
        forceRefresh: Bool
    ) async {
        do {
            let raw = try await client.aiBatchAnalyze(
                messageIds: ids,
                mode: lens.rawValue,
                outputLanguage: explicitLang,
                uiLocale: requestUiLocale,
                forceRefresh: forceRefresh
            )
            guard !Task.isCancelled, self.selectionFingerprint == fingerprint else { return }
            let mapped = mapBatchResult(raw, fingerprint: fingerprint)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                self.report = mapped
                self.isAnalyzing = false
            }
        } catch {
            guard !Task.isCancelled, self.selectionFingerprint == fingerprint else { return }
            let friendly = friendlyBatchError(error.localizedDescription)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                self.errorMessage = friendly
                self.isAnalyzing = false
            }
        }
    }

    private func friendlyBatchError(_ rawMessage: String) -> String {
        rawMessage.contains("AI_NOT_CONFIGURED")
            ? l("batch.ai.error.not_configured")
            : lformat("batch.ai.error.generic", rawMessage)
    }

    private static func isMethodNotFoundError(_ error: Error) -> Bool {
        if let rpcErr = error as? RpcError, rpcErr.code == -32601 {
            return true
        }
        let lower = error.localizedDescription.lowercased()
        return lower.contains("unknown method") || lower.contains("method not found")
    }
}
