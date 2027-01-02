import Foundation
import PlumeModels

extension PlumeAPIClient {
    /// Runs cross-language AI synthesis, structured comparison extraction, and P0/P1/P2
    /// smart priority triage across up to 20 selected messages.
    public func aiBatchAnalyze(
        messageIds: [String],
        mode: String = "executive_brief",
        outputLanguage: String? = nil,
        uiLocale: String? = nil,
        forceRefresh: Bool = false
    ) async throws -> AiBatchAnalyzeResult {
        struct Params: Encodable, Sendable {
            let message_ids: [String]
            let mode: String
            let output_language: String?
            let ui_locale: String?
            let force_refresh: Bool
        }
        let normalizedLang = outputLanguage?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedLang = (normalizedLang?.isEmpty == false) ? normalizedLang : nil
        let normalizedLocale = uiLocale?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedLocale = (normalizedLocale?.isEmpty == false) ? normalizedLocale : nil
        return try await call(
            method: "ai.batch_analyze",
            params: Params(
                message_ids: Array(messageIds.prefix(20)),
                mode: mode,
                output_language: resolvedLang,
                ui_locale: resolvedLocale,
                force_refresh: forceRefresh
            )
        )
    }
}
