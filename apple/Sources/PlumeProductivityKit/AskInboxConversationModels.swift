import Foundation
import PlumeModels

/// Cached bilingual translation payload for a single cited email card inside Ask My Inbox.
public struct AskInboxTranslatedCitation: Codable, Sendable, Equatable {
    public var targetLanguage: String
    public var translatedSubject: String
    public var translatedSnippet: String
    public var isOfflineDemo: Bool

    public init(
        targetLanguage: String,
        translatedSubject: String,
        translatedSnippet: String,
        isOfflineDemo: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.translatedSnippet = translatedSnippet
        self.isOfflineDemo = isOfflineDemo
    }
}

/// Per-citation translation lifecycle state indexed by `(turnId, messageId)`.
public enum AskInboxCitationTranslationState: Sendable, Equatable {
    case idle
    case loading
    case translated(AskInboxTranslatedCitation, showingTranslated: Bool)
    case failed(String)

    public var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    public var isShowingTranslated: Bool {
        if case .translated(_, let showing) = self { return showing }
        return false
    }

    public var translatedPayload: AskInboxTranslatedCitation? {
        if case .translated(let payload, _) = self { return payload }
        return nil
    }

    public var errorMessage: String? {
        if case .failed(let message) = self { return message }
        return nil
    }
}

/// Composite lookup key uniquely identifying a citation inside a specific conversation turn.
public struct AskInboxCitationKey: Hashable, Sendable {
    public var turnId: UUID
    public var messageId: String

    public init(turnId: UUID, messageId: String) {
        self.turnId = turnId
        self.messageId = messageId
    }
}

/// One complete (or in-flight) Q&A turn in the multi-turn Ask My Inbox conversation thread.
public struct AskInboxChatTurn: Identifiable, Sendable, Equatable {
    public var id: UUID
    public var question: String
    public var appliedScope: AskInboxScopeFilter
    public var answer: String
    public var citations: [InboxCitation]
    public var retrievedCount: Int
    public var suggestedFollowUps: [String]
    public var errorMessage: String?
    public var timestamp: Date
    public var isPending: Bool
    public var reasoningSummary: String
    public var isStreaming: Bool
    public var isThinking: Bool
    public var streamId: String?

    public init(
        id: UUID = UUID(),
        question: String,
        appliedScope: AskInboxScopeFilter = AskInboxScopeFilter(),
        answer: String = "",
        citations: [InboxCitation] = [],
        retrievedCount: Int = 0,
        suggestedFollowUps: [String] = [],
        errorMessage: String? = nil,
        timestamp: Date = Date(),
        isPending: Bool = false,
        reasoningSummary: String = "",
        isStreaming: Bool = false,
        isThinking: Bool = false,
        streamId: String? = nil
    ) {
        self.id = id
        self.question = question
        self.appliedScope = appliedScope
        self.answer = answer
        self.citations = citations
        self.retrievedCount = retrievedCount
        self.suggestedFollowUps = suggestedFollowUps
        self.errorMessage = errorMessage
        self.timestamp = timestamp
        self.isPending = isPending
        self.reasoningSummary = reasoningSummary
        self.isStreaming = isStreaming
        self.isThinking = isThinking
        self.streamId = streamId
    }

    public var hasCompletedAnswer: Bool {
        !isPending && !isStreaming && errorMessage == nil && !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Prefilled compose payload produced when converting an Ask Inbox answer turn into a follow-up draft.
public struct AskInboxFollowUpDraftPayload: Sendable, Equatable {
    public var suggestedRecipient: String
    public var subject: String
    public var body: String

    public init(suggestedRecipient: String, subject: String, body: String) {
        self.suggestedRecipient = suggestedRecipient
        self.subject = subject
        self.body = body
    }
}

/// Symmetric EN / ZH-Hans localization strings for live Ask My Inbox streaming and collapsible reasoning trace UI.
public enum AskInboxStreamingL10n: Sendable {
    public static let enTable: [String: String] = [
        "ask_stream.thinking.live": "Thinking…",
        "ask_stream.thinking.title": "Reasoning Trace",
        "ask_stream.thinking.chars": "%d chars",
        "ask_stream.thinking.expand": "Show",
        "ask_stream.thinking.collapse": "Hide",
        "ask_stream.thinking.copy": "Copy",
        "ask_stream.thinking.copied": "Copied",
        "ask_stream.thinking.copy_help": "Copy reasoning trace to clipboard",
        "ask_stream.thinking.waiting": "Analyzing retrieved emails…",
        "ask_stream.status.streaming": "Live",
        "ask_stream.action.stop": "Stop",
        "ask_stream.action.stop_help": "Stop generating the current answer",
        "ask_stream.status.stopped": "Generation stopped.",
    ]

    public static let zhHansTable: [String: String] = [
        "ask_stream.thinking.live": "正在思考…",
        "ask_stream.thinking.title": "思考过程",
        "ask_stream.thinking.chars": "%d 字",
        "ask_stream.thinking.expand": "展开",
        "ask_stream.thinking.collapse": "收起",
        "ask_stream.thinking.copy": "复制",
        "ask_stream.thinking.copied": "已复制",
        "ask_stream.thinking.copy_help": "复制思考过程到剪贴板",
        "ask_stream.thinking.waiting": "正在分析检索到的邮件…",
        "ask_stream.status.streaming": "生成中",
        "ask_stream.action.stop": "停止",
        "ask_stream.action.stop_help": "立即停止当前流式回答",
        "ask_stream.status.stopped": "已停止生成。",
    ]

    public static let allKeys: [String] = Array(enTable.keys).sorted()

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
