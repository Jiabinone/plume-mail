import Foundation
import PlumeModels

extension PlumeAPIClient {
    /// Starts a live streaming multi-select batch AI analysis (`ai.batch_analyze_stream`)
    /// over OpenAI Responses API (`/responses`), Chat Completions fallback, or `--demo` mode.
    ///
    /// Reasoning deltas arrive under `DaemonEvent.aiStreamDelta` with `kind == "batch_analyze_reasoning"`,
    /// executive prose deltas arrive under `kind == "batch_analyze"`, and completion settles under
    /// `DaemonEvent.aiStreamCompleted` / `DaemonEvent.aiStreamError`.
    public func aiBatchAnalyzeStream(
        streamId: String? = nil,
        messageIds: [String],
        mode: String = "executive_brief",
        outputLanguage: String? = nil,
        uiLocale: String? = nil,
        forceRefresh: Bool = false,
        injectStoredGlossary: Bool = true
    ) async throws -> AiBatchAnalyzeStreamStartResult {
        let trimmedStreamId = streamId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLang = outputLanguage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLocale = uiLocale?.trimmingCharacters(in: .whitespacesAndNewlines)

        let params = AiBatchAnalyzeStreamParams(
            streamId: (trimmedStreamId?.isEmpty == false) ? trimmedStreamId : nil,
            messageIds: Array(messageIds.prefix(20)),
            mode: mode,
            outputLanguage: (trimmedLang?.isEmpty == false) ? trimmedLang : nil,
            uiLocale: (trimmedLocale?.isEmpty == false) ? trimmedLocale : nil,
            forceRefresh: forceRefresh,
            injectStoredGlossary: injectStoredGlossary
        )
        return try await call(method: "ai.batch_analyze_stream", params: params)
    }
}
