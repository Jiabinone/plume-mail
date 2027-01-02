import Foundation
import PlumeModels

extension PlumeAPIClient {
    /// Starts a streaming batch inbox list translation (`ai.translate_batch_stream`).
    ///
    /// Resolves cached rows synchronously in `AiTranslateBatchStreamResult.cachedItems`, then
    /// streams remaining rows one-by-one via `DaemonEvent.aiStreamDelta`
    /// (`kind == "translate_batch_item"`) and settles with `aiStreamCompleted` / `aiStreamError`
    /// (`kind == "translate_batch"`).
    public func aiTranslateBatchStream(
        items: [BatchTranslateRowInput],
        targetLanguage: String,
        tone: String? = nil,
        forceRefresh: Bool = false,
        streamId: String? = nil,
        glossary: [TranslationGlossaryParam] = []
    ) async throws -> AiTranslateBatchStreamResult {
        let trimmedStreamId = streamId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTone = tone?.trimmingCharacters(in: .whitespacesAndNewlines)
        let params = AiTranslateBatchStreamParams(
            streamId: (trimmedStreamId?.isEmpty == false) ? trimmedStreamId : nil,
            targetLanguage: targetLanguage,
            tone: (trimmedTone?.isEmpty == false) ? trimmedTone : nil,
            forceRefresh: forceRefresh,
            items: items,
            glossary: glossary
        )
        return try await call(method: "ai.translate_batch_stream", params: params)
    }
}
