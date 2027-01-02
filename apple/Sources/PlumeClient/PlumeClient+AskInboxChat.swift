import Foundation
import PlumeModels

/// Prior Q&A turn attached to `ai.ask_inbox` for multi-turn conversational context.
public struct AiAskHistoryTurnPayload: Codable, Sendable, Equatable {
    public var question: String
    public var answer: String
    public var citedMessageIds: [String]

    enum CodingKeys: String, CodingKey {
        case question
        case answer
        case citedMessageIds = "cited_message_ids"
    }

    public init(question: String, answer: String, citedMessageIds: [String] = []) {
        self.question = question
        self.answer = answer
        self.citedMessageIds = citedMessageIds
    }
}

/// Extended conversational response from `ai.ask_inbox`, backward-compatible with `AiAskInboxResult`.
public struct AiAskInboxConversationalResult: Codable, Sendable, Equatable {
    public var answer: String
    public var citations: [InboxCitation]
    public var retrievedCount: Int
    public var suggestedFollowUps: [String]

    enum CodingKeys: String, CodingKey {
        case answer
        case citations
        case retrievedCount = "retrieved_count"
        case suggestedFollowUps = "suggested_follow_ups"
    }

    public init(
        answer: String,
        citations: [InboxCitation],
        retrievedCount: Int,
        suggestedFollowUps: [String] = []
    ) {
        self.answer = answer
        self.citations = citations
        self.retrievedCount = retrievedCount
        self.suggestedFollowUps = suggestedFollowUps
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.answer = try container.decodeIfPresent(String.self, forKey: .answer) ?? ""
        self.citations = try container.decodeIfPresent([InboxCitation].self, forKey: .citations) ?? []
        self.retrievedCount = try container.decodeIfPresent(Int.self, forKey: .retrievedCount) ?? 0
        self.suggestedFollowUps = try container.decodeIfPresent([String].self, forKey: .suggestedFollowUps) ?? []
    }

    public var baseResult: AiAskInboxResult {
        AiAskInboxResult(
            answer: answer,
            citations: citations,
            retrievedCount: retrievedCount
        )
    }
}

extension PlumeAPIClient {
    /// Multi-turn conversational variant of `ai.ask_inbox` passing prior Q&A turns and decoding
    /// optional contextual `suggested_follow_ups`.
    public func aiAskInboxConversational(
        question: String,
        conversationHistory: [AiAskHistoryTurnPayload] = [],
        accountId: String? = nil,
        locale: String? = nil,
        windowHours: Int? = nil,
        sender: String? = nil,
        vipOnly: Bool? = nil,
        hasAttachment: Bool? = nil
    ) async throws -> AiAskInboxConversationalResult {
        struct P: Encodable, Sendable {
            let question: String
            let account_id: String?
            let locale: String?
            let window_hours: Int?
            let sender: String?
            let vip_only: Bool?
            let has_attachment: Bool?
            let conversation_history: [AiAskHistoryTurnPayload]
        }

        let trimmedSender = sender?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSender = (trimmedSender?.isEmpty == false) ? trimmedSender : nil
        let recentHistory = Array(conversationHistory.suffix(4))

        return try await call(
            method: "ai.ask_inbox",
            params: P(
                question: question,
                account_id: accountId,
                locale: locale,
                window_hours: windowHours,
                sender: normalizedSender,
                vip_only: vipOnly,
                has_attachment: hasAttachment,
                conversation_history: recentHistory
            )
        )
    }
}
