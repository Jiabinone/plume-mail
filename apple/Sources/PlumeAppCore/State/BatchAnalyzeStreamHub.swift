import Foundation
import Observation
import PlumeClient
import PlumeModels

/// `@MainActor @Observable` singleton hub coordinating live `ai.batch_analyze_stream` sessions:
/// Responses API reasoning deltas, bilingual executive synthesis text deltas, TTFT/elapsed telemetry,
/// SQLite glossary injection counts, mid-flight cancellation, and structured result hydration.
@MainActor
@Observable
public final class BatchAnalyzeStreamHub {
    public static let shared = BatchAnalyzeStreamHub()

    public private(set) var activeStreamId: String? = nil
    public private(set) var selectionFingerprint: String = ""
    public private(set) var activeLensMode: String = "executive_brief"
    public private(set) var isStreaming: Bool = false
    public private(set) var isReasoningActive: Bool = false
    public private(set) var streamedText: String = ""
    public private(set) var reasoningText: String = ""
    public private(set) var ttftMs: Int? = nil
    public private(set) var elapsedMs: Int = 0
    public private(set) var glossaryInjectedCount: Int = 0
    public private(set) var analyzedCount: Int = 0
    public private(set) var completedResult: AiBatchAnalyzeResult? = nil
    public private(set) var errorMessage: String? = nil
    public private(set) var wasCanceled: Bool = false

    @ObservationIgnored private var pendingPayloadResult: AiBatchAnalyzeResult? = nil
    @ObservationIgnored private var startedAt: Date? = nil
    @ObservationIgnored private var elapsedTickerTask: Task<Void, Never>? = nil

    private init() {}

    /// Starts a new live batch analysis stream, canceling any previously active stream first.
    @discardableResult
    public func start(
        client: PlumeAPIClient,
        selectionFingerprint: String,
        messageIds: [String],
        mode: String = "executive_brief",
        outputLanguage: String? = nil,
        uiLocale: String? = nil,
        forceRefresh: Bool = false,
        injectStoredGlossary: Bool = true
    ) async throws -> AiBatchAnalyzeStreamStartResult {
        if let previousId = activeStreamId {
            stopElapsedTicker()
            activeStreamId = nil
            Task {
                _ = try? await client.aiCancelStream(streamId: previousId)
            }
        }

        let streamId = UUID().uuidString
        let now = Date()

        self.activeStreamId = streamId
        self.selectionFingerprint = selectionFingerprint
        self.activeLensMode = mode
        self.isStreaming = true
        self.isReasoningActive = false
        self.streamedText = ""
        self.reasoningText = ""
        self.ttftMs = nil
        self.elapsedMs = 0
        self.glossaryInjectedCount = 0
        self.analyzedCount = min(messageIds.count, 20)
        self.completedResult = nil
        self.pendingPayloadResult = nil
        self.errorMessage = nil
        self.wasCanceled = false
        self.startedAt = now

        startElapsedTicker(for: streamId)

        do {
            let ack = try await client.aiBatchAnalyzeStream(
                streamId: streamId,
                messageIds: messageIds,
                mode: mode,
                outputLanguage: outputLanguage,
                uiLocale: uiLocale,
                forceRefresh: forceRefresh,
                injectStoredGlossary: injectStoredGlossary
            )
            guard activeStreamId == streamId else { return ack }

            glossaryInjectedCount = ack.glossaryInjectedCount
            analyzedCount = ack.analyzedCount

            if ack.cached, let cachedResult = ack.result {
                stopElapsedTicker()
                refreshTimingMetrics()
                isStreaming = false
                isReasoningActive = false
                activeStreamId = nil
                completedResult = cachedResult
            }
            return ack
        } catch {
            if activeStreamId == streamId {
                stopElapsedTicker()
                refreshTimingMetrics()
                isStreaming = false
                isReasoningActive = false
                activeStreamId = nil
                pendingPayloadResult = nil
            }
            throw error
        }
    }

    /// Cancels the currently active batch analysis stream via `ai.cancel_stream`.
    public func cancel(client: PlumeAPIClient) async {
        guard let sid = activeStreamId else { return }
        stopElapsedTicker()
        refreshTimingMetrics()
        activeStreamId = nil
        isStreaming = false
        isReasoningActive = false
        pendingPayloadResult = nil
        wasCanceled = true
        _ = try? await client.aiCancelStream(streamId: sid)
    }

    /// Clears all live stream state, reasoning trace, errors, and telemetry counters.
    public func reset() {
        stopElapsedTicker()
        activeStreamId = nil
        selectionFingerprint = ""
        isStreaming = false
        isReasoningActive = false
        streamedText = ""
        reasoningText = ""
        ttftMs = nil
        elapsedMs = 0
        glossaryInjectedCount = 0
        analyzedCount = 0
        completedResult = nil
        pendingPayloadResult = nil
        errorMessage = nil
        wasCanceled = false
        startedAt = nil
    }

    // MARK: - Daemon Event Routing

    @discardableResult
    public func handleDelta(streamId: String, kind: String, delta: String) -> Bool {
        guard activeStreamId == streamId else { return false }
        guard !delta.isEmpty else { return true }

        switch kind {
        case "batch_analyze_reasoning":
            recordFirstTokenIfNeeded()
            if streamedText.isEmpty {
                isReasoningActive = true
            }
            reasoningText.append(delta)
            refreshTimingMetrics()
            return true

        case "batch_analyze":
            recordFirstTokenIfNeeded()
            isReasoningActive = false
            streamedText.append(delta)
            refreshTimingMetrics()
            return true

        case "batch_analyze_payload":
            if let data = delta.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(AiBatchAnalyzeResult.self, from: data) {
                pendingPayloadResult = decoded
            }
            return true

        default:
            return false
        }
    }

    @discardableResult
    public func handleCompleted(streamId: String, result: AiBatchAnalyzeResult?) -> Bool {
        guard activeStreamId == streamId else { return false }
        stopElapsedTicker()
        refreshTimingMetrics()
        let finalResult = result ?? pendingPayloadResult
        pendingPayloadResult = nil
        isStreaming = false
        isReasoningActive = false
        activeStreamId = nil
        if let finalResult {
            completedResult = finalResult
        }
        return true
    }

    @discardableResult
    public func handleError(streamId: String, error: String, canceled: Bool) -> Bool {
        guard activeStreamId == streamId else { return false }
        stopElapsedTicker()
        refreshTimingMetrics()
        pendingPayloadResult = nil
        isStreaming = false
        isReasoningActive = false
        activeStreamId = nil
        wasCanceled = canceled
        if !canceled {
            errorMessage = error
        }
        return true
    }

    // MARK: - Telemetry Helpers

    private func recordFirstTokenIfNeeded() {
        guard ttftMs == nil, let startedAt else { return }
        ttftMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
    }

    private func refreshTimingMetrics() {
        guard let startedAt else { return }
        let seconds = max(0.001, Date().timeIntervalSince(startedAt))
        elapsedMs = max(1, Int(seconds * 1000.0))
    }

    private func startElapsedTicker(for streamId: String) {
        stopElapsedTicker()
        elapsedTickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled, let self else { break }
                guard self.activeStreamId == streamId, self.isStreaming else { break }
                self.refreshTimingMetrics()
            }
        }
    }

    private func stopElapsedTicker() {
        elapsedTickerTask?.cancel()
        elapsedTickerTask = nil
    }
}
