import Foundation
import PlumeModels

private struct AiAutopilotRunNowParams: Encodable, Sendable {
    let max_items: UInt8?
}

extension PlumeAPIClient {
    /// Fetches current AI autopilot configuration, today's hard budget snapshot,
    /// pending candidate count, and recent background activity timeline.
    public func aiAutopilotStatus() async throws -> AiAutopilotStatusResult {
        try await callEmpty(method: "ai.autopilot_status")
    }

    /// Runs a zero-token dry-run preview over recent unread inbox candidates.
    public func aiAutopilotDryRun() async throws -> AiAutopilotDryRunResult {
        try await callEmpty(method: "ai.autopilot_dry_run")
    }

    /// Executes one autopilot pre-translation/triage batch honoring `maxPerTick` and daily caps.
    public func aiAutopilotRunNow(maxItems: UInt8? = nil) async throws -> AiAutopilotRunNowResult {
        try await call(
            method: "ai.autopilot_run_now",
            params: AiAutopilotRunNowParams(max_items: maxItems)
        )
    }

    /// Clears the daemon's in-memory autopilot activity timeline and returns the refreshed status.
    public func aiAutopilotResetLog() async throws -> AiAutopilotResetLogResult {
        try await callEmpty(method: "ai.autopilot_reset_log")
    }
}
