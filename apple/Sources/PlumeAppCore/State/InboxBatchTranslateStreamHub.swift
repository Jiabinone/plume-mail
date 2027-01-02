import Foundation
import Observation
import PlumeModels

/// Bridges daemon streaming batch list translation events (`translate_batch_item`,
/// `translate_batch` completed/error) to registered UI controllers keyed by `streamId`.
@MainActor
@Observable
public final class InboxBatchTranslateStreamHub {
    public static let shared = InboxBatchTranslateStreamHub()

    private struct StreamHandler {
        let onItem: @MainActor (BatchTranslatedRowItem) -> Void
        let onCompleted: @MainActor () -> Void
        let onError: @MainActor (String, Bool) -> Void
    }

    public private(set) var activeStreamIds: Set<String> = []

    @ObservationIgnored private var handlers: [String: StreamHandler] = [:]

    private init() {}

    /// Registers callbacks for `streamId`. Register before dispatching `ai.translate_batch_stream`
    /// so early SSE item deltas arriving ahead of the RPC ack are never dropped.
    public func register(
        streamId: String,
        onItem: @escaping @MainActor (BatchTranslatedRowItem) -> Void,
        onCompleted: @escaping @MainActor () -> Void,
        onError: @escaping @MainActor (String, Bool) -> Void
    ) {
        handlers[streamId] = StreamHandler(
            onItem: onItem,
            onCompleted: onCompleted,
            onError: onError
        )
        activeStreamIds.insert(streamId)
    }

    /// Removes any registered callbacks for `streamId`.
    public func unregister(streamId: String) {
        handlers.removeValue(forKey: streamId)
        activeStreamIds.remove(streamId)
    }

    @discardableResult
    public func handleItemDelta(streamId: String, deltaJson: String) -> Bool {
        guard let handler = handlers[streamId] else { return false }
        guard let data = deltaJson.data(using: .utf8),
              let item = try? JSONDecoder().decode(BatchTranslatedRowItem.self, from: data) else {
            return true
        }
        handler.onItem(item)
        return true
    }

    @discardableResult
    public func handleCompleted(streamId: String) -> Bool {
        activeStreamIds.remove(streamId)
        guard let handler = handlers.removeValue(forKey: streamId) else { return false }
        handler.onCompleted()
        return true
    }

    @discardableResult
    public func handleError(streamId: String, error: String, canceled: Bool) -> Bool {
        activeStreamIds.remove(streamId)
        guard let handler = handlers.removeValue(forKey: streamId) else { return false }
        handler.onError(error, canceled)
        return true
    }
}
