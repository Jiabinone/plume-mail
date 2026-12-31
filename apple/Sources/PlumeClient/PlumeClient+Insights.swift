import Foundation
import PlumeModels

private struct InboxInsightsParams: Encodable, Sendable {
    let window_days: Int
    let account_id: String?
}

extension PlumeAPIClient {
    /// Fetches local SQLite inbox activity and triage insights for the given rolling window.
    public func getInboxInsights(
        windowDays: Int = 30,
        accountId: String? = nil
    ) async throws -> InboxInsightsReport {
        try await call(
            method: "inbox.insights",
            params: InboxInsightsParams(window_days: windowDays, account_id: accountId)
        )
    }
}
