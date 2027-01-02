import Foundation
import Observation
import PlumeClient
import PlumeModels

/// Reusable `@MainActor @Observable` singleton hub managing live `ai.complete_text_stream`
/// text deltas, Responses API reasoning/thinking deltas, TTFT/throughput telemetry,
/// SQLite glossary injection counts, and instant `ai.cancel_stream` cancellation.
@MainActor
@Observable
public final class AiCompleteStreamHub {
    public static let shared = AiCompleteStreamHub()

    public private(set) var activeStreamId: String? = nil
    public private(set) var isStreaming: Bool = false
    public private(set) var isReasoningActive: Bool = false
    public private(set) var isDemoStream: Bool = false
    public private(set) var streamedText: String = ""
    public private(set) var reasoningText: String = ""
    public private(set) var errorMessage: String? = nil
    public private(set) var glossaryInjectedCount: Int = 0
    public private(set) var ttftMs: Int? = nil
    public private(set) var elapsedMs: Int = 0
    public private(set) var charsPerSecond: Double = 0
    public private(set) var activeScenario: String = AiStreamingScenarioOption.analysis.rawValue
    public private(set) var activeResponseFormat: String? = nil
    public private(set) var wasCanceled: Bool = false

    @ObservationIgnored private var startedAt: Date? = nil
    @ObservationIgnored private var elapsedTickerTask: Task<Void, Never>? = nil

    private init() {}

    /// Starts a new streaming completion session. Cancels any previously active stream first.
    @discardableResult
    public func start(
        client: PlumeAPIClient,
        prompt: String,
        system: String? = nil,
        scenario: AiStreamingScenarioOption = .analysis,
        outputLanguage: String? = nil,
        responseFormat: String? = nil,
        glossary: [TranslationGlossaryParam]? = nil,
        injectStoredGlossary: Bool = true
    ) async -> Bool {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return false }

        if let previousId = activeStreamId {
            stopElapsedTicker()
            activeStreamId = nil
            Task {
                _ = try? await client.aiCancelStream(streamId: previousId)
            }
        }

        let streamId = UUID().uuidString
        let now = Date()

        activeStreamId = streamId
        isStreaming = true
        isReasoningActive = false
        isDemoStream = false
        streamedText = ""
        reasoningText = ""
        errorMessage = nil
        glossaryInjectedCount = 0
        ttftMs = nil
        elapsedMs = 0
        charsPerSecond = 0
        activeScenario = scenario.rawValue
        activeResponseFormat = responseFormat
        wasCanceled = false
        startedAt = now

        startElapsedTicker(for: streamId)

        do {
            let ack = try await client.aiCompleteTextStream(
                streamId: streamId,
                system: system,
                prompt: prompt,
                scenario: scenario.rawValue,
                outputLanguage: outputLanguage,
                responseFormat: responseFormat,
                glossary: glossary,
                injectStoredGlossary: injectStoredGlossary
            )
            guard activeStreamId == streamId else { return false }
            glossaryInjectedCount = ack.glossaryInjectedCount
            isDemoStream = ack.isDemo
            activeScenario = ack.scenario
            return true
        } catch {
            guard activeStreamId == streamId else { return false }
            stopElapsedTicker()
            refreshTimingMetrics()
            isStreaming = false
            isReasoningActive = false
            activeStreamId = nil
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Cancels the currently active streaming completion via `ai.cancel_stream`.
    public func cancel(using client: PlumeAPIClient) async {
        guard let sid = activeStreamId else { return }
        stopElapsedTicker()
        refreshTimingMetrics()
        activeStreamId = nil
        isStreaming = false
        isReasoningActive = false
        wasCanceled = true
        _ = try? await client.aiCancelStream(streamId: sid)
    }

    /// Resets accumulated text, reasoning trace, errors, and telemetry counters.
    public func reset() {
        stopElapsedTicker()
        activeStreamId = nil
        isStreaming = false
        isReasoningActive = false
        isDemoStream = false
        streamedText = ""
        reasoningText = ""
        errorMessage = nil
        glossaryInjectedCount = 0
        ttftMs = nil
        elapsedMs = 0
        charsPerSecond = 0
        activeResponseFormat = nil
        wasCanceled = false
        startedAt = nil
    }

    // MARK: - Daemon Event Routing

    @discardableResult
    public func handleTextDelta(streamId: String, delta: String) -> Bool {
        guard activeStreamId == streamId else { return false }
        guard !delta.isEmpty else { return true }
        recordFirstTokenIfNeeded()
        isReasoningActive = false
        streamedText.append(delta)
        refreshTimingMetrics()
        return true
    }

    @discardableResult
    public func handleReasoningDelta(streamId: String, delta: String) -> Bool {
        guard activeStreamId == streamId else { return false }
        guard !delta.isEmpty else { return true }
        recordFirstTokenIfNeeded()
        if streamedText.isEmpty {
            isReasoningActive = true
        }
        reasoningText.append(delta)
        refreshTimingMetrics()
        return true
    }

    @discardableResult
    public func handleCompleted(streamId: String, finalText: String?) -> Bool {
        guard activeStreamId == streamId else { return false }
        stopElapsedTicker()
        if let finalText,
           !finalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            streamedText = finalText
        } else if activeResponseFormat?.lowercased() == "json" {
            streamedText = Self.stripCodeFences(streamedText)
        }
        refreshTimingMetrics()
        isStreaming = false
        isReasoningActive = false
        activeStreamId = nil
        return true
    }

    @discardableResult
    public func handleError(streamId: String, error: String, canceled: Bool) -> Bool {
        guard activeStreamId == streamId else { return false }
        stopElapsedTicker()
        refreshTimingMetrics()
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
        let measuredChars = streamedText.isEmpty ? reasoningText.count : streamedText.count
        if measuredChars > 0 {
            charsPerSecond = Double(measuredChars) / seconds
        } else {
            charsPerSecond = 0
        }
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

    private static func stripCodeFences(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: nl)...])
            }
            if trimmed.hasSuffix("```") {
                trimmed = String(trimmed.dropLast(3))
            }
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }
}
