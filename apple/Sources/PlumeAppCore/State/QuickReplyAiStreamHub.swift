import Foundation

/// Lightweight main-actor event hub routing `ai.draft_reply_stream` SSE callbacks
/// to the active `QuickReplyBarView` without adding stored state to `AppStore`.
@MainActor
package final class QuickReplyAiStreamHub {
    package static let shared = QuickReplyAiStreamHub()

    private struct Listener {
        let onDelta: @MainActor (String) -> Void
        let onCompleted: @MainActor (String?) -> Void
        let onError: @MainActor (String, Bool) -> Void
    }

    private var listeners: [String: Listener] = [:]

    private init() {}

    package func register(
        streamId: String,
        onDelta: @escaping @MainActor (String) -> Void,
        onCompleted: @escaping @MainActor (String?) -> Void,
        onError: @escaping @MainActor (String, Bool) -> Void
    ) {
        listeners[streamId] = Listener(
            onDelta: onDelta,
            onCompleted: onCompleted,
            onError: onError
        )
    }

    package func unregister(streamId: String) {
        listeners.removeValue(forKey: streamId)
    }

    @discardableResult
    package func handleDelta(streamId: String, delta: String) -> Bool {
        guard let listener = listeners[streamId] else {
            return false
        }
        listener.onDelta(delta)
        return true
    }

    @discardableResult
    package func handleCompleted(streamId: String, finalBody: String?) -> Bool {
        guard let listener = listeners.removeValue(forKey: streamId) else {
            return false
        }
        listener.onCompleted(finalBody)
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
