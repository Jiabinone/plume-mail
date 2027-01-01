import Foundation
import PlumeModels

private struct SyncActivityLogParams: Encodable, Sendable {
    let account_id: String?
    let level: SyncActivityLevel?
    let limit: Int?
}

private struct SyncClearActivityLogParams: Encodable, Sendable {
    let account_id: String?
}

extension PlumeAPIClient {
    /// Fetches chronological, secret-scrubbed multi-protocol sync lifecycle events.
    public func getSyncActivityLog(
        accountId: String? = nil,
        level: SyncActivityLevel? = nil,
        limit: Int? = 100
    ) async throws -> SyncActivityReport {
        try await call(
            method: "sync.activity_log",
            params: SyncActivityLogParams(
                account_id: accountId,
                level: level,
                limit: limit
            )
        )
    }

    /// Clears the in-memory sync activity ring buffer for one account or all accounts.
    public func clearSyncActivityLog(
        accountId: String? = nil
    ) async throws -> SyncClearActivityLogResult {
        try await call(
            method: "sync.clear_activity_log",
            params: SyncClearActivityLogParams(account_id: accountId)
        )
    }
}
