import Foundation
import PlumeModels

private struct ScreenerListParams: Encodable, Sendable {
    let limit: Int
}

private struct ScreenerDecideParams: Encodable, Sendable {
    let sender_address: String
    let display_name: String
    let decision: ScreenerDecision
}

private struct ScreenerResetParams: Encodable, Sendable {
    let sender_address: String
}

extension PlumeAPIClient {
    public func listScreenerPending(limit: Int = 50) async throws -> ScreenerListPendingResult {
        try await call(
            method: "screener.list_pending",
            params: ScreenerListParams(limit: limit)
        )
    }

    public func listScreenerDecisions(limit: Int = 100) async throws -> ScreenerListDecisionsResult {
        try await call(
            method: "screener.list_decisions",
            params: ScreenerListParams(limit: limit)
        )
    }

    public func decideScreener(
        senderAddress: String,
        displayName: String,
        decision: ScreenerDecision
    ) async throws -> ScreenerDecideResult {
        try await call(
            method: "screener.decide",
            params: ScreenerDecideParams(
                sender_address: senderAddress,
                display_name: displayName,
                decision: decision
            )
        )
    }

    public func resetScreenerDecision(senderAddress: String) async throws -> ScreenerResetResult {
        try await call(
            method: "screener.reset",
            params: ScreenerResetParams(sender_address: senderAddress)
        )
    }
}
