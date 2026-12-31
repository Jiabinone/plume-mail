import Foundation
import PlumeModels

private struct StorageScanDuplicatesParams: Encodable, Sendable {
    let account_id: String?
    let limit: Int
}

private struct StorageCleanupDuplicatesParams: Encodable, Sendable {
    let message_ids: [String]
}

extension PlumeAPIClient {
    /// Scans local SQLite messages for cross-folder duplicate copies.
    public func scanDuplicateMessages(
        accountId: String? = nil,
        limit: Int = 50
    ) async throws -> DuplicateScanReport {
        try await call(
            method: "storage.scan_duplicates",
            params: StorageScanDuplicatesParams(account_id: accountId, limit: limit)
        )
    }

    /// Safely deletes redundant duplicate message copies with last-copy protection.
    public func cleanupDuplicateMessages(
        messageIds: [String]
    ) async throws -> DuplicateCleanupResult {
        try await call(
            method: "storage.cleanup_duplicates",
            params: StorageCleanupDuplicatesParams(message_ids: messageIds)
        )
    }
}
