import Foundation
import PlumeModels

/// Main-actor event hub routing `ai.ask_inbox_stream` answer deltas, reasoning trace deltas,
/// completion payloads, and stream errors from `AppStore+Events` to the active
/// `AskInboxConversationController` without adding stored properties to `AppStore`.
@MainActor
package final class AskInboxStreamHub {
    package static let shared = AskInboxStreamHub()

    private struct Listener {
        let onAnswerDelta: @MainActor (String) -> Void
        let onReasoningDelta: @MainActor (String) -> Void
        let onCompleted: @MainActor (AiAskInboxResult?, [String], String?) -> Void
        let onError: @MainActor (String, Bool) -> Void
    }

    private var listeners: [String: Listener] = [:]

    private init() {}

    package func register(
        streamId: String,
        onAnswerDelta: @escaping @MainActor (String) -> Void,
        onReasoningDelta: @escaping @MainActor (String) -> Void,
        onCompleted: @escaping @MainActor (AiAskInboxResult?, [String], String?) -> Void,
        onError: @escaping @MainActor (String, Bool) -> Void
    ) {
        listeners[streamId] = Listener(
            onAnswerDelta: onAnswerDelta,
            onReasoningDelta: onReasoningDelta,
            onCompleted: onCompleted,
            onError: onError
        )
    }

    package func unregister(streamId: String) {
        listeners.removeValue(forKey: streamId)
    }

    @discardableResult
    package func handleAnswerDelta(streamId: String, delta: String) -> Bool {
        guard let listener = listeners[streamId] else {
            return false
        }
        listener.onAnswerDelta(delta)
        return true
    }

    @discardableResult
    package func handleReasoningDelta(streamId: String, delta: String) -> Bool {
        guard let listener = listeners[streamId] else {
            return false
        }
        listener.onReasoningDelta(delta)
        return true
    }

    @discardableResult
    package func handleCompleted(
        streamId: String,
        result: AiAskInboxResult?,
        suggestedFollowUps: [String],
        reasoningSummary: String?
    ) -> Bool {
        guard let listener = listeners.removeValue(forKey: streamId) else {
            return false
        }
        listener.onCompleted(result, suggestedFollowUps, reasoningSummary)
        return true
    }

    @discardableResult
    package func handleError(streamId: String, error: String, canceled: Bool) -> Bool {
        guard let listener = listeners.removeValue(forKey: streamId) else {
            return false
        }
        listener.onError(error, canceled)
        return true
    }
}
