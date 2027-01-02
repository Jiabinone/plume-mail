import Foundation
import PlumeModels

extension PlumeAPIClient {
    // MARK: - AI Summarization, Drafting, Polish & Translation

    public func aiSummarize(messageId: String, outputLanguage: String? = nil) async throws -> AiSummaryResult {
        struct P: Encodable, Sendable { let message_id: String; let output_language: String? }
        return try await call(method: "ai.summarize", params: P(message_id: messageId, output_language: outputLanguage))
    }

    public func aiSummarizeStream(
        messageId: String,
        outputLanguage: String? = nil,
        streamId: String? = nil
    ) async throws -> AiSummarizeStreamResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let output_language: String?
            let stream_id: String?
        }
        return try await call(
            method: "ai.summarize_stream",
            params: P(message_id: messageId, output_language: outputLanguage, stream_id: streamId)
        )
    }

    public func aiDraftReplyStream(
        messageId: String,
        instruction: String? = nil,
        outputLanguage: String? = nil,
        streamId: String? = nil
    ) async throws -> AiDraftReplyStreamResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let instruction: String?
            let output_language: String?
            let stream_id: String?
        }
        return try await call(
            method: "ai.draft_reply_stream",
            params: P(
                message_id: messageId,
                instruction: instruction,
                output_language: outputLanguage,
                stream_id: streamId
            )
        )
    }

    public func aiCancelStream(streamId: String) async throws -> AiCancelStreamResult {
        struct P: Encodable, Sendable { let stream_id: String }
        return try await call(method: "ai.cancel_stream", params: P(stream_id: streamId))
    }

    public func aiPolishTextStream(
        subject: String,
        body: String,
        style: ComposePolishStyle,
        includeSubject: Bool,
        streamId: String? = nil
    ) async throws -> AiPolishTextStreamResult {
        struct P: Encodable, Sendable {
            let subject: String
            let body: String
            let style: String
            let include_subject: Bool
            let stream_id: String?
        }
        return try await call(
            method: "ai.polish_text_stream",
            params: P(
                subject: subject,
                body: body,
                style: style.rawValue,
                include_subject: includeSubject,
                stream_id: streamId
            )
        )
    }

    public func aiTranslate(messageId: String, targetLanguage: String) async throws -> AiTranslateResult {
        struct P: Encodable, Sendable { let message_id: String; let target_language: String }
        return try await call(method: "ai.translate", params: P(message_id: messageId, target_language: targetLanguage))
    }

    public func aiTranslateText(
        subject: String,
        body: String,
        targetLanguage: String,
        tone: String? = nil,
        glossary: [TranslationGlossaryParam]? = nil
    ) async throws -> AiTranslateResult {
        let normalizedTone = tone?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTone = (normalizedTone?.isEmpty == false) ? normalizedTone : nil
        let effectiveGlossary: [TranslationGlossaryParam]? = if let glossary, !glossary.isEmpty {
            glossary
        } else {
            nil
        }
        struct P: Encodable, Sendable {
            let subject: String
            let body: String
            let target_language: String
            let tone: String?
            let glossary: [TranslationGlossaryParam]?
        }
        return try await call(
            method: "ai.translate_text",
            params: P(
                subject: subject,
                body: body,
                target_language: targetLanguage,
                tone: effectiveTone,
                glossary: effectiveGlossary
            )
        )
    }

    public func aiCompleteText(
        system: String? = nil,
        prompt: String,
        scenario: String? = "analysis",
        outputLanguage: String? = nil,
        responseFormat: String? = "json",
        glossary: [TranslationGlossaryParam]? = nil
    ) async throws -> AiCompleteTextResult {
        let effectiveSystem = system?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLang = outputLanguage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveFormat = responseFormat?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveGlossary: [TranslationGlossaryParam]? = if let glossary, !glossary.isEmpty {
            glossary
        } else {
            nil
        }
        struct P: Encodable, Sendable {
            let system: String?
            let prompt: String
            let scenario: String?
            let output_language: String?
            let response_format: String?
            let glossary: [TranslationGlossaryParam]?
        }
        return try await call(
            method: "ai.complete_text",
            params: P(
                system: (effectiveSystem?.isEmpty == false) ? effectiveSystem : nil,
                prompt: prompt,
                scenario: scenario,
                output_language: (effectiveLang?.isEmpty == false) ? effectiveLang : nil,
                response_format: (effectiveFormat?.isEmpty == false) ? effectiveFormat : nil,
                glossary: effectiveGlossary
            )
        )
    }

    public func getTranslationCache(key: String) async throws -> String? {
        struct P: Encodable, Sendable { let key: String }
        struct Res: Decodable, Sendable { let content_json: String? }
        let res: Res = try await call(method: "translation.cache_get", params: P(key: key))
        return res.content_json
    }

    public func setTranslationCache(key: String, contentJson: String) async throws {
        struct P: Encodable, Sendable { let key: String; let content_json: String }
        struct Res: Decodable, Sendable { let ok: Bool }
        let _: Res = try await call(method: "translation.cache_set", params: P(key: key, content_json: contentJson))
    }

    public func aiExtractTodos(messageId: String, outputLanguage: String? = nil) async throws -> [AiTodoItem] {
        struct P: Encodable, Sendable { let message_id: String; let output_language: String? }
        return try await call(method: "ai.extract_todos", params: P(message_id: messageId, output_language: outputLanguage))
    }

    public func aiDraftReply(
        messageId: String,
        instruction: String? = nil,
        outputLanguage: String? = nil
    ) async throws -> AiDraftReplyResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let instruction: String?
            let output_language: String?
        }
        return try await call(
            method: "ai.draft_reply",
            params: P(message_id: messageId, instruction: instruction, output_language: outputLanguage)
        )
    }

    public func aiClassifyMessage(
        messageId: String,
        outputLanguage: String? = nil
    ) async throws -> AiClassifyMessageResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let output_language: String?
        }
        return try await call(
            method: "ai.classify_message",
            params: P(message_id: messageId, output_language: outputLanguage)
        )
    }

    public func aiListModels(config: AiConfig, apiKeyPlaintext: String? = nil) async throws -> [AiModelInfo] {
        struct P: Encodable, Sendable { let config: AiConfig; let api_key_plaintext: String? }
        let res: AiListModelsResult = try await call(
            method: "ai.list_models",
            params: P(config: config, api_key_plaintext: apiKeyPlaintext)
        )
        return res.models
    }

    public func aiDetectClis() async throws -> [AiCliInfo] {
        try await callEmpty(method: "ai.detect_clis")
    }

    public func aiTest(config: AiConfig, apiKeyPlaintext: String? = nil) async throws -> AiTestResult {
        struct P: Encodable, Sendable { let config: AiConfig; let api_key_plaintext: String? }
        return try await call(
            method: "ai.test",
            params: P(config: config, api_key_plaintext: apiKeyPlaintext)
        )
    }

    public func aiDigestSubscriptions(outputLanguage: String? = nil) async throws -> AiDigestSubscriptionsResult {
        struct P: Encodable, Sendable { let output_language: String? }
        return try await call(
            method: "ai.digest_subscriptions",
            params: P(output_language: outputLanguage)
        )
    }

    public func aiParseMailRule(
        prompt: String,
        accountId: String? = nil,
        targetLanguage: String? = nil
    ) async throws -> AiParseRuleResult {
        struct P: Encodable, Sendable {
            let prompt: String
            let account_id: String?
            let target_language: String?
        }
        return try await call(
            method: "ai.parse_rule",
            params: P(prompt: prompt, account_id: accountId, target_language: targetLanguage)
        )
    }

    public func aiParseSearch(
        query: String,
        locale: String? = nil,
        todayDate: String? = nil
    ) async throws -> AiParseSearchResult {
        struct P: Encodable, Sendable {
            let query: String
            let locale: String?
            let today_date: String?
        }
        return try await call(
            method: "ai.parse_search",
            params: P(query: query, locale: locale, today_date: todayDate)
        )
    }

    // MARK: - Daily Briefing & Ask My Inbox

    public func aiDailyBriefing(
        locale: String? = nil,
        windowHours: Int? = nil,
        forceRefresh: Bool = false
    ) async throws -> AiDailyBriefingResult {
        struct P: Encodable, Sendable {
            let locale: String?
            let window_hours: Int?
            let force_refresh: Bool
        }
        return try await call(
            method: "ai.daily_briefing",
            params: P(locale: locale, window_hours: windowHours, force_refresh: forceRefresh)
        )
    }

    public func aiAskInbox(
        question: String,
        accountId: String? = nil,
        locale: String? = nil,
        windowHours: Int? = nil,
        sender: String? = nil,
        vipOnly: Bool? = nil,
        hasAttachment: Bool? = nil
    ) async throws -> AiAskInboxResult {
        struct P: Encodable, Sendable {
            let question: String
            let account_id: String?
            let locale: String?
            let window_hours: Int?
            let sender: String?
            let vip_only: Bool?
            let has_attachment: Bool?
        }
        let trimmedSender = sender?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSender = (trimmedSender?.isEmpty == false) ? trimmedSender : nil
        return try await call(
            method: "ai.ask_inbox",
            params: P(
                question: question,
                account_id: accountId,
                locale: locale,
                window_hours: windowHours,
                sender: normalizedSender,
                vip_only: vipOnly,
                has_attachment: hasAttachment
            )
        )
    }
}
