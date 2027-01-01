import Foundation
import PlumeModels

extension PlumeAPIClient {
    public func retryOutbox(outboxId: String) async throws -> OutboxItem {
        struct P: Encodable, Sendable { let outbox_id: String }
        return try await call(method: "outbox.retry", params: P(outbox_id: outboxId))
    }

    public func discardOutbox(outboxId: String) async throws -> OutboxItem {
        struct P: Encodable, Sendable { let outbox_id: String }
        return try await call(method: "outbox.discard", params: P(outbox_id: outboxId))
    }

    public func getOutboxRequest(outboxId: String) async throws -> OutboxRequestResponse {
        struct P: Encodable, Sendable { let outbox_id: String }
        return try await call(method: "outbox.get_request", params: P(outbox_id: outboxId))
    }
}
