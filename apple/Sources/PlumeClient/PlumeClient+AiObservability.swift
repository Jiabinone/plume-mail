import Foundation
import PlumeModels

private struct AiTelemetrySummaryParams: Encodable, Sendable {
    let limit: Int
}

extension PlumeAPIClient {
    /// Fetches real-time Responses API / Chat Completions / CLI telemetry and recent per-call traces.
    public func aiTelemetrySummary(limit: Int = 50) async throws -> AiTelemetrySummaryResult {
        try await call(
            method: "ai.telemetry_summary",
            params: AiTelemetrySummaryParams(limit: max(1, min(limit, 120)))
        )
    }

    /// Clears the in-memory AI observability ring buffer on the daemon.
    public func aiTelemetryClear() async throws -> AiTelemetryClearResult {
        try await callEmpty(method: "ai.telemetry_clear")
    }
}
