import Foundation
import Observation

/// Per-message live reasoning trace state for Reader AI Summarize (`summarize_reasoning`)
/// and AI Draft Reply (`draft_reply_reasoning`) streams.
package struct ReaderMessageReasoningState: Equatable, Sendable {
    package var summaryStreamId: String? = nil
    package var summaryReasoning: String = ""
    package var isSummaryReasoningActive: Bool = false
    package var summaryStartedAt: Date? = nil
    package var summaryElapsedMs: Int = 0

    package var draftStreamId: String? = nil
    package var draftReasoning: String = ""
    package var isDraftReasoningActive: Bool = false
    package var draftStartedAt: Date? = nil
    package var draftElapsedMs: Int = 0

    package init() {}

    package var hasSummaryTrace: Bool {
        isSummaryReasoningActive
            || !summaryReasoning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var hasDraftTrace: Bool {
        isDraftReasoningActive
            || !draftReasoning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var hasAnyTrace: Bool {
        hasSummaryTrace || hasDraftTrace
    }

    package func liveSummaryElapsedMs(now: Date = Date()) -> Int {
        guard isSummaryReasoningActive, let startedAt = summaryStartedAt else {
            return summaryElapsedMs
        }
        return max(summaryElapsedMs, Int(now.timeIntervalSince(startedAt) * 1000))
    }

    package func liveDraftElapsedMs(now: Date = Date()) -> Int {
        guard isDraftReasoningActive, let startedAt = draftStartedAt else {
            return draftElapsedMs
        }
        return max(draftElapsedMs, Int(now.timeIntervalSince(startedAt) * 1000))
    }
}

/// Main-actor observable hub tracking live Responses API reasoning traces for Reader
/// AI Summarize and AI Draft Reply without adding stored properties to `AppStore`.
@Observable
@MainActor
package final class ReaderAiStreamReasoningHub {
    package static let shared = ReaderAiStreamReasoningHub()

    package var statesByMessageId: [String: ReaderMessageReasoningState] = [:]

    @ObservationIgnored
    private var summaryMessageByStreamId: [String: String] = [:]
    @ObservationIgnored
    private var draftMessageByStreamId: [String: String] = [:]

    private init() {}

    package func state(for messageId: String) -> ReaderMessageReasoningState? {
        guard !messageId.isEmpty else { return nil }
        return statesByMessageId[messageId]
    }

    package func hasVisibleTrace(for messageId: String) -> Bool {
        state(for: messageId)?.hasAnyTrace == true
    }

    // MARK: - Summary Stream Lifecycle

    package func beginSummaryStream(streamId: String, messageId: String) {
        guard !streamId.isEmpty, !messageId.isEmpty else { return }
        var state = statesByMessageId[messageId] ?? ReaderMessageReasoningState()
        if let prevId = state.summaryStreamId, prevId != streamId {
            summaryMessageByStreamId.removeValue(forKey: prevId)
        }
        state.summaryStreamId = streamId
        state.summaryReasoning = ""
        state.isSummaryReasoningActive = false
        state.summaryStartedAt = nil
        state.summaryElapsedMs = 0
        statesByMessageId[messageId] = state
        summaryMessageByStreamId[streamId] = messageId
    }

    package func rebindSummaryStream(oldStreamId: String, newStreamId: String, messageId: String) {
        guard !newStreamId.isEmpty, !messageId.isEmpty else { return }
        summaryMessageByStreamId.removeValue(forKey: oldStreamId)
        summaryMessageByStreamId[newStreamId] = messageId
        var state = statesByMessageId[messageId] ?? ReaderMessageReasoningState()
        if state.summaryStreamId == oldStreamId || state.summaryStreamId == nil {
            state.summaryStreamId = newStreamId
            statesByMessageId[messageId] = state
        }
    }

    package func appendSummaryReasoning(streamId: String, messageId: String, delta: String) {
        guard !delta.isEmpty, !messageId.isEmpty else { return }
        var state = statesByMessageId[messageId] ?? ReaderMessageReasoningState()
        if let activeId = state.summaryStreamId, activeId != streamId {
            return
        }
        if state.summaryStreamId == nil {
            state.summaryStreamId = streamId
            summaryMessageByStreamId[streamId] = messageId
        }
        let now = Date()
        if state.summaryStartedAt == nil {
            state.summaryStartedAt = now
        }
        state.summaryReasoning.append(delta)
        state.isSummaryReasoningActive = true
        if let startedAt = state.summaryStartedAt {
            state.summaryElapsedMs = max(0, Int(now.timeIntervalSince(startedAt) * 1000))
        }
        statesByMessageId[messageId] = state
    }

    package func markSummaryReasoningPhaseEnded(streamId: String, messageId: String) {
        guard !messageId.isEmpty, var state = statesByMessageId[messageId] else { return }
        guard state.summaryStreamId == streamId, state.isSummaryReasoningActive else { return }
        if let startedAt = state.summaryStartedAt {
            state.summaryElapsedMs = max(state.summaryElapsedMs, Int(Date().timeIntervalSince(startedAt) * 1000))
        }
        state.isSummaryReasoningActive = false
        statesByMessageId[messageId] = state
    }

    package func finishSummaryStream(streamId: String, messageId: String) {
        summaryMessageByStreamId.removeValue(forKey: streamId)
        guard !messageId.isEmpty, var state = statesByMessageId[messageId] else { return }
        if let activeId = state.summaryStreamId, activeId != streamId {
            return
        }
        if state.isSummaryReasoningActive, let startedAt = state.summaryStartedAt {
            state.summaryElapsedMs = max(state.summaryElapsedMs, Int(Date().timeIntervalSince(startedAt) * 1000))
        }
        state.isSummaryReasoningActive = false
        if state.summaryStreamId == streamId {
            state.summaryStreamId = nil
        }
        statesByMessageId[messageId] = state
    }

    package func cancelSummaryStream(streamId: String) {
        guard let messageId = summaryMessageByStreamId.removeValue(forKey: streamId) else { return }
        finishSummaryStream(streamId: streamId, messageId: messageId)
    }

    // MARK: - Draft Reply Stream Lifecycle

    package func beginDraftStream(streamId: String, messageId: String) {
        guard !streamId.isEmpty, !messageId.isEmpty else { return }
        var state = statesByMessageId[messageId] ?? ReaderMessageReasoningState()
        if let prevId = state.draftStreamId, prevId != streamId {
            draftMessageByStreamId.removeValue(forKey: prevId)
        }
        state.draftStreamId = streamId
        state.draftReasoning = ""
        state.isDraftReasoningActive = false
        state.draftStartedAt = nil
        state.draftElapsedMs = 0
        statesByMessageId[messageId] = state
        draftMessageByStreamId[streamId] = messageId
    }

    package func rebindDraftStream(oldStreamId: String, newStreamId: String, messageId: String) {
        guard !newStreamId.isEmpty, !messageId.isEmpty else { return }
        draftMessageByStreamId.removeValue(forKey: oldStreamId)
        draftMessageByStreamId[newStreamId] = messageId
        var state = statesByMessageId[messageId] ?? ReaderMessageReasoningState()
        if state.draftStreamId == oldStreamId || state.draftStreamId == nil {
            state.draftStreamId = newStreamId
            statesByMessageId[messageId] = state
        }
    }

    package func appendDraftReasoning(streamId: String, messageId: String, delta: String) {
        guard !delta.isEmpty, !messageId.isEmpty else { return }
        var state = statesByMessageId[messageId] ?? ReaderMessageReasoningState()
        if let activeId = state.draftStreamId, activeId != streamId {
            return
        }
        if state.draftStreamId == nil {
            state.draftStreamId = streamId
            draftMessageByStreamId[streamId] = messageId
        }
        let now = Date()
        if state.draftStartedAt == nil {
            state.draftStartedAt = now
        }
        state.draftReasoning.append(delta)
        state.isDraftReasoningActive = true
        if let startedAt = state.draftStartedAt {
            state.draftElapsedMs = max(0, Int(now.timeIntervalSince(startedAt) * 1000))
        }
        statesByMessageId[messageId] = state
    }

    package func markDraftReasoningPhaseEnded(streamId: String, messageId: String) {
        guard !messageId.isEmpty, var state = statesByMessageId[messageId] else { return }
        guard state.draftStreamId == streamId, state.isDraftReasoningActive else { return }
        if let startedAt = state.draftStartedAt {
            state.draftElapsedMs = max(state.draftElapsedMs, Int(Date().timeIntervalSince(startedAt) * 1000))
        }
        state.isDraftReasoningActive = false
        statesByMessageId[messageId] = state
    }

    package func finishDraftStream(streamId: String, messageId: String) {
        draftMessageByStreamId.removeValue(forKey: streamId)
        guard !messageId.isEmpty, var state = statesByMessageId[messageId] else { return }
        if let activeId = state.draftStreamId, activeId != streamId {
            return
        }
        if state.isDraftReasoningActive, let startedAt = state.draftStartedAt {
            state.draftElapsedMs = max(state.draftElapsedMs, Int(Date().timeIntervalSince(startedAt) * 1000))
        }
        state.isDraftReasoningActive = false
        if state.draftStreamId == streamId {
            state.draftStreamId = nil
        }
        statesByMessageId[messageId] = state
    }

    package func cancelDraftStream(streamId: String) {
        guard let messageId = draftMessageByStreamId.removeValue(forKey: streamId) else { return }
        finishDraftStream(streamId: streamId, messageId: messageId)
    }

    package func clear(for messageId: String) {
        if let removed = statesByMessageId.removeValue(forKey: messageId) {
            if let sid = removed.summaryStreamId {
                summaryMessageByStreamId.removeValue(forKey: sid)
            }
            if let did = removed.draftStreamId {
                draftMessageByStreamId.removeValue(forKey: did)
            }
        }
    }
}
