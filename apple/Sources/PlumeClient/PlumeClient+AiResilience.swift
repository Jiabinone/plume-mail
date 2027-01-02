import Foundation
import PlumeModels

private struct AiTestFallbackParams: Encodable, Sendable {
    let config: AiConfig
    let fallback_api_key_plaintext: String?
}

private struct AiResetCircuitResponse: Decodable, Sendable {
    let reset: Bool
    let status: AiResilienceStatus
}

private struct UpdateSettingsWithFallbackParams: Encodable, Sendable {
    let settings: AppSettings
    let ai_api_key_plaintext: String?
    let ai_fallback_api_key_plaintext: String?
}

extension PlumeAPIClient {
    /// Returns live primary circuit-breaker state, retry/failover counters, and recent resilience events.
    public func aiResilienceStatus() async throws -> AiResilienceStatus {
        try await callEmpty(method: "ai.resilience_status")
    }

    /// Runs a live connectivity probe against the draft or saved secondary fallback provider/CLI.
    public func aiTestFallback(
        config: AiConfig,
        fallbackApiKeyPlaintext: String? = nil
    ) async throws -> AiTestResult {
        try await call(
            method: "ai.test_fallback",
            params: AiTestFallbackParams(
                config: config,
                fallback_api_key_plaintext: fallbackApiKeyPlaintext
            )
        )
    }

    /// Manually resets the primary AI circuit breaker back to closed and returns the updated status.
    public func aiResetCircuit() async throws -> AiResilienceStatus {
        let resp: AiResetCircuitResponse = try await callEmpty(method: "ai.reset_circuit")
        return resp.status
    }

    /// Updates `AppSettings` and optionally stores both primary and fallback API keys in the daemon vault.
    public func updateSettings(
        _ settings: AppSettings,
        aiApiKey: String?,
        aiFallbackApiKey: String?
    ) async throws -> AppSettings {
        try await call(
            method: "update_settings",
            params: UpdateSettingsWithFallbackParams(
                settings: settings,
                ai_api_key_plaintext: aiApiKey,
                ai_fallback_api_key_plaintext: aiFallbackApiKey
            )
        )
    }

    /// Convenience alias for updating settings alongside a fallback API key.
    public func updateSettingsWithFallbackKey(
        _ settings: AppSettings,
        aiApiKey: String? = nil,
        aiFallbackApiKey: String? = nil
    ) async throws -> AppSettings {
        try await updateSettings(
            settings,
            aiApiKey: aiApiKey,
            aiFallbackApiKey: aiFallbackApiKey
        )
    }
}
