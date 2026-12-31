import Foundation
import PlumeModels

private struct StorageSpaceHogsParams: Encodable, Sendable {
    let account_id: String?
    let limit: Int
}

private struct StorageEvictCacheParams: Encodable, Sendable {
    let message_ids: [String]
}

extension PlumeAPIClient {
    /// Fetches the top locally cached messages and senders ranked by local byte footprint.
    public func storageSpaceHogs(
        accountId: String? = nil,
        limit: Int = 10
    ) async throws -> StorageSpaceHogsReport {
        try await call(
            method: "storage.space_hogs",
            params: StorageSpaceHogsParams(account_id: accountId, limit: limit)
        )
    }

    /// Evicts local cached bodies and attachment cache files for the given message IDs
    /// without deleting remote messages or local metadata rows.
    public func evictMessageCache(
        messageIds: [String]
    ) async throws -> EvictMessageCacheResult {
        try await call(
            method: "storage.evict_message_cache",
            params: StorageEvictCacheParams(message_ids: messageIds)
        )
    }
}
