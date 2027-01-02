import Foundation
import PlumeModels

/// Chronological message node indexed `[#1]..[#N]` for multi-turn Thread Copilot context and citation lookup.
public struct ThreadCopilotMessageNode: Codable, Sendable, Equatable, Identifiable {
    public let index: Int
    public let messageId: String
    public let senderName: String
    public let senderAddr: String
    public let dateTs: Int64
    public let subject: String
    public let excerpt: String
    public let isVip: Bool

    public var id: String { messageId }
    public var shortTag: String { "[#\(index)]" }

    public var compactSenderLabel: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let parts = trimmed.split(separator: " ")
            if parts.count > 1, let first = parts.first, first.count >= 2 {
                return String(first)
            }
            return trimmed.count > 16 ? String(trimmed.prefix(15)) + "…" : trimmed
        }
        let localPart = senderAddr.split(separator: "@").first.map(String.init) ?? senderAddr
        return localPart.count > 16 ? String(localPart.prefix(15)) + "…" : localPart
    }

    public init(
        index: Int,
        messageId: String,
        senderName: String,
        senderAddr: String,
        dateTs: Int64,
        subject: String,
        excerpt: String,
        isVip: Bool
    ) {
        self.index = index
        self.messageId = messageId
        self.senderName = senderName
        self.senderAddr = senderAddr
        self.dateTs = dateTs
        self.subject = subject
        self.excerpt = excerpt
        self.isVip = isVip
    }
}

/// Five high-leverage one-click prompts for analyzing or closing long email threads.
public enum ThreadCopilotQuickAction: String, Codable, Sendable, CaseIterable, Identifiable {
    case consensusAndGaps = "consensus_and_gaps"
    case commitmentsByOwner = "commitments_by_owner"
    case risksAndBlockers = "risks_and_blockers"
    case bilingualExecSummary = "bilingual_exec_summary"
    case draftClosingReply = "draft_closing_reply"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .consensusAndGaps: "checkmark.seal"
        case .commitmentsByOwner: "checklist"
        case .risksAndBlockers: "exclamationmark.triangle"
        case .bilingualExecSummary: "globe"
        case .draftClosingReply: "arrowshape.turn.up.left"
        }
    }

    public var isReplyDraftAction: Bool {
        self == .draftClosingReply
    }

    public func title(localeCode: String) -> String {
        ThreadCopilotL10n.string("thread.copilot.action.\(rawValue).title", localeCode: localeCode)
    }

    public func subtitle(localeCode: String) -> String {
        ThreadCopilotL10n.string("thread.copilot.action.\(rawValue).subtitle", localeCode: localeCode)
    }

    public func promptQuestion(localeCode: String) -> String {
        ThreadCopilotL10n.string("thread.copilot.action.\(rawValue).prompt", localeCode: localeCode)
    }
}

/// Verified `[#N]` citation linking an AI Copilot answer back to a specific email in the thread.
public struct ThreadCopilotCitation: Codable, Sendable, Equatable, Identifiable {
    public let index: Int
    public let messageId: String
    public let senderName: String
    public let subject: String

    public var id: String { "\(index):\(messageId)" }
    public var tag: String { "[#\(index)]" }

    public init(index: Int, messageId: String, senderName: String, subject: String) {
        self.index = index
        self.messageId = messageId
        self.senderName = senderName
        self.subject = subject
    }
}

public enum ThreadCopilotRole: String, Codable, Sendable, Equatable {
    case user
    case assistant
}

/// Output language selector for the Thread Copilot studio.
public enum ThreadCopilotLanguageOption: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case zhHans = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .auto: ThreadCopilotL10n.string("thread.copilot.lang.auto", localeCode: localeCode)
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        }
    }

    public func shortLabel(localeCode: String) -> String {
        switch self {
        case .auto: ThreadCopilotL10n.string("thread.copilot.lang.auto_short", localeCode: localeCode)
        case .zhHans: "中文"
        case .en: "EN"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "FR"
        case .de: "DE"
        }
    }

    public func apiOutputLanguage(fallbackLocale: String) -> String? {
        switch self {
        case .auto:
            return fallbackLocale.lowercased().hasPrefix("zh") ? "zh-CN" : "en"
        default:
            return rawValue
        }
    }

    public func promptDescription(fallbackLocale: String) -> String {
        switch self {
        case .auto:
            return fallbackLocale.lowercased().hasPrefix("zh")
                ? "Simplified Chinese (简体中文)"
                : "English"
        case .zhHans: return "Simplified Chinese (简体中文)"
        case .en: return "English"
        case .ja: return "Japanese (日本語)"
        case .ko: return "Korean (한국어)"
        case .fr: return "French (Français)"
        case .de: return "German (Deutsch)"
        }
    }

    public static func from(rawOrLocale code: String?) -> ThreadCopilotLanguageOption {
        guard let code else { return .auto }
        let norm = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if norm.isEmpty || norm == "auto" || norm == "follow_target" { return .auto }
        if norm.hasPrefix("zh") { return .zhHans }
        if norm.hasPrefix("en") { return .en }
        if norm.hasPrefix("ja") { return .ja }
        if norm.hasPrefix("ko") { return .ko }
        if norm.hasPrefix("fr") { return .fr }
        if norm.hasPrefix("de") { return .de }
        return .auto
    }
}

/// A single turn in a multi-turn Thread Copilot conversation.
public struct ThreadCopilotTurn: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let role: ThreadCopilotRole
    public let text: String
    public let citations: [ThreadCopilotCitation]
    public let outputLanguage: String
    public let createdAtTs: Int64
    public let isDemoFallback: Bool
    public let latencyMs: Int?
    public var translatedText: String?
    public var translatedLanguage: String?
    public var isShowingTranslation: Bool
    public var isDraftSuggestion: Bool

    public init(
        id: String = UUID().uuidString,
        role: ThreadCopilotRole,
        text: String,
        citations: [ThreadCopilotCitation] = [],
        outputLanguage: String = "auto",
        createdAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool = false,
        latencyMs: Int? = nil,
        translatedText: String? = nil,
        translatedLanguage: String? = nil,
        isShowingTranslation: Bool = false,
        isDraftSuggestion: Bool = false
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.citations = citations
        self.outputLanguage = outputLanguage
        self.createdAtTs = createdAtTs
        self.isDemoFallback = isDemoFallback
        self.latencyMs = latencyMs
        self.translatedText = translatedText
        self.translatedLanguage = translatedLanguage
        self.isShowingTranslation = isShowingTranslation
        self.isDraftSuggestion = isDraftSuggestion
    }
}

/// Persisted conversation snapshot stored via `translation.cache_set` under `thread_copilot:<threadId>`.
public struct ThreadCopilotThreadCache: Codable, Sendable, Equatable {
    public let threadId: String
    public let updatedAtTs: Int64
    public let outputLanguage: String
    public let turns: [ThreadCopilotTurn]

    public init(
        threadId: String,
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        outputLanguage: String = ThreadCopilotLanguageOption.auto.rawValue,
        turns: [ThreadCopilotTurn]
    ) {
        self.threadId = threadId
        self.updatedAtTs = updatedAtTs
        self.outputLanguage = outputLanguage
        self.turns = turns
    }
}
