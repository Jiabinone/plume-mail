import Foundation
import Observation

/// Per-message live telemetry and Responses API reasoning trace state for streaming AI translation.
package struct TranslationMessageStreamTelemetry: Equatable, Sendable {
    package var streamId: String? = nil
    package var reasoningText: String = ""
    package var isReasoningActive: Bool = false
    package var isStreamingText: Bool = false
    package var startedAt: Date? = nil
    package var reasoningStartedAt: Date? = nil
    package var reasoningEndedAt: Date? = nil
    package var firstTextDeltaAt: Date? = nil
    package var completedAt: Date? = nil
    package var ttftMs: Int? = nil
    package var reasoningElapsedMs: Int = 0
    package var totalElapsedMs: Int = 0
    package var chunkCount: Int = 0

    package init() {}

    package var hasReasoning: Bool {
        isReasoningActive
            || !reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var hasTiming: Bool {
        ttftMs != nil || reasoningElapsedMs > 0 || totalElapsedMs > 0 || startedAt != nil
    }

    package func liveReasoningElapsedMs(now: Date = Date()) -> Int {
        guard isReasoningActive, let start = reasoningStartedAt ?? startedAt else {
            return reasoningElapsedMs
        }
        return max(reasoningElapsedMs, Int(now.timeIntervalSince(start) * 1000))
    }

    package func liveTotalElapsedMs(now: Date = Date()) -> Int {
        guard (isReasoningActive || isStreamingText), let startedAt else {
            return totalElapsedMs
        }
        return max(totalElapsedMs, Int(now.timeIntervalSince(startedAt) * 1000))
    }
}

/// Main-actor observable hub tracking live Responses API reasoning traces and timing telemetry
/// (`TTFT`, reasoning duration, total elapsed time) for streaming email translations without
/// adding stored properties to `AppStore`.
@Observable
@MainActor
package final class TranslationStreamReasoningHub {
    package static let shared = TranslationStreamReasoningHub()

    package var telemetryByMessageId: [String: TranslationMessageStreamTelemetry] = [:]

    @ObservationIgnored
    private var messageIdByStreamId: [String: String] = [:]

    private init() {}

    package func state(for messageId: String) -> TranslationMessageStreamTelemetry? {
        guard !messageId.isEmpty else { return nil }
        return telemetryByMessageId[messageId]
    }

    package func beginTranslation(messageId: String, chunkCount: Int) {
        guard !messageId.isEmpty else { return }
        if let prevStreamId = telemetryByMessageId[messageId]?.streamId {
            messageIdByStreamId.removeValue(forKey: prevStreamId)
        }
        var telemetry = TranslationMessageStreamTelemetry()
        telemetry.startedAt = Date()
        telemetry.chunkCount = max(1, chunkCount)
        telemetryByMessageId[messageId] = telemetry
    }

    package func bindStream(streamId: String, messageId: String) {
        guard !streamId.isEmpty, !messageId.isEmpty else { return }
        var telemetry = telemetryByMessageId[messageId] ?? TranslationMessageStreamTelemetry()
        if let prevStreamId = telemetry.streamId, prevStreamId != streamId {
            messageIdByStreamId.removeValue(forKey: prevStreamId)
        }
        if telemetry.startedAt == nil {
            telemetry.startedAt = Date()
        }
        telemetry.streamId = streamId
        telemetryByMessageId[messageId] = telemetry
        messageIdByStreamId[streamId] = messageId
    }

    package func appendReasoning(streamId: String, messageId: String, delta: String) {
        guard !delta.isEmpty, !messageId.isEmpty else { return }
        var telemetry = telemetryByMessageId[messageId] ?? TranslationMessageStreamTelemetry()
        if let activeId = telemetry.streamId, activeId != streamId {
            return
        }
        let now = Date()
        if telemetry.streamId == nil {
            telemetry.streamId = streamId
            messageIdByStreamId[streamId] = messageId
        }
        if telemetry.startedAt == nil {
            telemetry.startedAt = now
        }
        if !telemetry.isReasoningActive {
            if !telemetry.reasoningText.isEmpty && !telemetry.reasoningText.hasSuffix("\n") {
                telemetry.reasoningText.append("\n")
            }
            if telemetry.reasoningStartedAt == nil {
                telemetry.reasoningStartedAt = telemetry.startedAt ?? now
            }
        }
        telemetry.reasoningText.append(delta)
        telemetry.isReasoningActive = true
        if let start = telemetry.reasoningStartedAt ?? telemetry.startedAt {
            telemetry.reasoningElapsedMs = max(
                telemetry.reasoningElapsedMs,
                Int(now.timeIntervalSince(start) * 1000)
            )
        }
        telemetryByMessageId[messageId] = telemetry
    }

    package func markTextDelta(streamId: String, messageId: String) {
        guard !messageId.isEmpty else { return }
        var telemetry = telemetryByMessageId[messageId] ?? TranslationMessageStreamTelemetry()
        if let activeId = telemetry.streamId, activeId != streamId {
            return
        }
        let now = Date()
        if telemetry.streamId == nil {
            telemetry.streamId = streamId
            messageIdByStreamId[streamId] = messageId
        }
        if telemetry.firstTextDeltaAt == nil {
            telemetry.firstTextDeltaAt = now
            if let startedAt = telemetry.startedAt {
                telemetry.ttftMs = max(1, Int(now.timeIntervalSince(startedAt) * 1000))
            }
        }
        if telemetry.isReasoningActive {
            if let start = telemetry.reasoningStartedAt ?? telemetry.startedAt {
                telemetry.reasoningElapsedMs = max(
                    telemetry.reasoningElapsedMs,
                    Int(now.timeIntervalSince(start) * 1000)
                )
            }
            telemetry.reasoningEndedAt = now
            telemetry.isReasoningActive = false
        }
        telemetry.isStreamingText = true
        telemetryByMessageId[messageId] = telemetry
    }

    package func finishTranslation(messageId: String) {
        guard !messageId.isEmpty, var telemetry = telemetryByMessageId[messageId] else { return }
        let now = Date()
        if telemetry.isReasoningActive {
            if let start = telemetry.reasoningStartedAt ?? telemetry.startedAt {
                telemetry.reasoningElapsedMs = max(
                    telemetry.reasoningElapsedMs,
                    Int(now.timeIntervalSince(start) * 1000)
                )
            }
            telemetry.reasoningEndedAt = now
            telemetry.isReasoningActive = false
        }
        telemetry.isStreamingText = false
        telemetry.completedAt = now
        if let startedAt = telemetry.startedAt {
            telemetry.totalElapsedMs = max(
                telemetry.totalElapsedMs,
                Int(now.timeIntervalSince(startedAt) * 1000)
            )
        }
        if let sid = telemetry.streamId {
            messageIdByStreamId.removeValue(forKey: sid)
            telemetry.streamId = nil
        }
        telemetryByMessageId[messageId] = telemetry
    }

    package func cancelTranslation(messageId: String) {
        guard !messageId.isEmpty, var telemetry = telemetryByMessageId[messageId] else { return }
        let now = Date()
        if telemetry.isReasoningActive {
            if let start = telemetry.reasoningStartedAt ?? telemetry.startedAt {
                telemetry.reasoningElapsedMs = max(
                    telemetry.reasoningElapsedMs,
                    Int(now.timeIntervalSince(start) * 1000)
                )
            }
            telemetry.reasoningEndedAt = now
            telemetry.isReasoningActive = false
        }
        telemetry.isStreamingText = false
        if let startedAt = telemetry.startedAt {
            telemetry.totalElapsedMs = max(
                telemetry.totalElapsedMs,
                Int(now.timeIntervalSince(startedAt) * 1000)
            )
        }
        if let sid = telemetry.streamId {
            messageIdByStreamId.removeValue(forKey: sid)
            telemetry.streamId = nil
        }
        telemetryByMessageId[messageId] = telemetry
    }

    package func clear(for messageId: String) {
        if let removed = telemetryByMessageId.removeValue(forKey: messageId),
           let sid = removed.streamId {
            messageIdByStreamId.removeValue(forKey: sid)
        }
    }
}
