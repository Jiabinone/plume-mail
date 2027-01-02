import Foundation
import PlumeModels

extension PlumeAPIClient {
    /// Starts a streaming AI translation job (`ai.translate_stream`), returning immediately
    /// with either a cached `AiTranslateResult` or an active `streamId` whose incremental
    /// deltas arrive on the daemon event stream (`kind == "translate"`).
    public func aiTranslateStream(
        messageId: String?,
        subject: String,
        body: String,
        targetLanguage: String,
        tone: TranslationTone,
        glossary: [TranslationGlossaryParam],
        streamId: String? = nil,
        forceRefresh: Bool = false
    ) async throws -> AiTranslateStreamResult {
        struct Params: Encodable, Sendable {
            let message_id: String?
            let subject: String
            let body: String
            let target_language: String
            let tone: String
            let glossary: [TranslationGlossaryParam]
            let stream_id: String?
            let force_refresh: Bool
        }
        return try await call(
            method: "ai.translate_stream",
            params: Params(
                message_id: messageId,
                subject: subject,
                body: body,
                target_language: targetLanguage,
                tone: tone.rawValue,
                glossary: glossary,
                stream_id: streamId,
                force_refresh: forceRefresh
            )
        )
    }
}
