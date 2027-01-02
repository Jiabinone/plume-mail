import Foundation
import PlumeModels

/// Immediate acknowledgment returned by `ai.ask_inbox_stream` before SSE deltas begin arriving.
public struct AiAskInboxStreamResult: Decodable, Sendable, Equatable {
    public let streamId: String
    public let retrievedCount: Int

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case retrievedCount = "retrieved_count"
    }

    public init(streamId: String, retrievedCount: Int) {
        self.streamId = streamId
        self.retrievedCount = retrievedCount
    }
}

extension PlumeAPIClient {
    /// Starts a live streaming multi-turn Ask My Inbox synthesis via `ai.ask_inbox_stream`.
    /// Reasoning and answer deltas arrive on the daemon event stream under `kind == "ask_inbox_reasoning"`
    /// and `kind == "ask_inbox"`, finalizing with `DaemonEvent.aiAskStreamCompleted`.
    public func aiAskInboxStream(
        question: String,
        conversationHistory: [AiAskHistoryTurnPayload] = [],
        accountId: String? = nil,
        locale: String? = nil,
        windowHours: Int? = nil,
        sender: String? = nil,
        vipOnly: Bool? = nil,
        hasAttachment: Bool? = nil,
        streamId: String? = nil
    ) async throws -> AiAskInboxStreamResult {
        struct P: Encodable, Sendable {
            let question: String
            let account_id: String?
            let locale: String?
            let window_hours: Int?
            let sender: String?
            let vip_only: Bool?
            let has_attachment: Bool?
            let conversation_history: [AiAskHistoryTurnPayload]
            let stream_id: String?
        }

        let trimmedSender = sender?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSender = (trimmedSender?.isEmpty == false) ? trimmedSender : nil
        let recentHistory = Array(conversationHistory.suffix(4))

        return try await call(
            method: "ai.ask_inbox_stream",
            params: P(
                question: question,
                account_id: accountId,
                locale: locale,
                window_hours: windowHours,
                sender: normalizedSender,
                vip_only: vipOnly,
                has_attachment: hasAttachment,
                conversation_history: recentHistory,
                stream_id: streamId
            )
        )
    }
}
