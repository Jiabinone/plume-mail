import Foundation
import PlumeModels

extension PlumeAPIClient {
    /// Starts a live streaming generic completion (`ai.complete_text_stream`) over Responses API
    /// (`/responses`), Chat Completions fallback, or local CLI fallback.
    ///
    /// Incremental text deltas arrive under `DaemonEvent.aiStreamDelta` with `kind == "complete_text"`,
    /// thinking/reasoning deltas arrive under `kind == "complete_text_reasoning"`, and completion
    /// settles under `DaemonEvent.aiStreamCompleted` / `DaemonEvent.aiStreamError`.
    public func aiCompleteTextStream(
        streamId: String? = nil,
        system: String? = nil,
        prompt: String,
        scenario: String? = "analysis",
        outputLanguage: String? = nil,
        responseFormat: String? = nil,
        glossary: [TranslationGlossaryParam]? = nil,
        injectStoredGlossary: Bool = true
    ) async throws -> AiCompleteTextStreamResult {
        let trimmedStreamId = streamId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSystem = system?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLang = outputLanguage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFormat = responseFormat?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveGlossary: [TranslationGlossaryParam]? = if let glossary, !glossary.isEmpty {
            glossary
        } else {
            nil
        }

        let params = AiCompleteTextStreamParams(
            streamId: (trimmedStreamId?.isEmpty == false) ? trimmedStreamId : nil,
            system: (trimmedSystem?.isEmpty == false) ? trimmedSystem : nil,
            prompt: prompt,
            scenario: scenario,
            outputLanguage: (trimmedLang?.isEmpty == false) ? trimmedLang : nil,
            responseFormat: (trimmedFormat?.isEmpty == false) ? trimmedFormat : nil,
            glossary: effectiveGlossary,
            injectStoredGlossary: injectStoredGlossary
        )

        return try await call(method: "ai.complete_text_stream", params: params)
    }
}
