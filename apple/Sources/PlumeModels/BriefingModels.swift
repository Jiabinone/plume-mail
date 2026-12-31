import Foundation

public enum BriefingDrawerMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case briefing = "briefing"
    case ask = "ask"

    public var id: String { rawValue }

    public static func from(raw: String) -> BriefingDrawerMode? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "briefing", "daily":
            return .briefing
        case "ask", "qa", "qna", "chat":
            return .ask
        default:
            return nil
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("briefing.tab.\(rawValue)", localeCode: localeCode)
    }
}

public enum BriefingSectionKind: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case urgentReplies = "urgent_replies"
    case billsAndDeliveries = "bills_and_deliveries"
    case followUps = "follow_ups"
    case highlights = "highlights"

    public var id: String { rawValue }
}

public enum BriefingUrgency: String, Codable, Sendable, Hashable {
    case high = "high"
    case normal = "normal"
    case low = "low"
}

public struct BriefingItem: Codable, Sendable, Equatable, Identifiable {
    public var messageId: String
    public var senderName: String
    public var subject: String
    public var summary: String
    public var urgency: BriefingUrgency
    public var dateTs: Int64
    public var isRead: Bool
    public var isStarred: Bool
    public var isSnoozed: Bool
    public var isArchived: Bool

    public var id: String { messageId }

    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(dateTs))
    }

    public init(
        messageId: String,
        senderName: String,
        subject: String,
        summary: String,
        urgency: BriefingUrgency = .normal,
        dateTs: Int64,
        isRead: Bool = false,
        isStarred: Bool = false,
        isSnoozed: Bool = false,
        isArchived: Bool = false
    ) {
        self.messageId = messageId
        self.senderName = senderName
        self.subject = subject
        self.summary = summary
        self.urgency = urgency
        self.dateTs = dateTs
        self.isRead = isRead
        self.isStarred = isStarred
        self.isSnoozed = isSnoozed
        self.isArchived = isArchived
    }

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case senderName = "sender_name"
        case subject
        case summary
        case urgency
        case dateTs = "date_ts"
        case isRead = "is_read"
        case isStarred = "is_starred"
        case isSnoozed = "is_snoozed"
        case isArchived = "is_archived"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.messageId = try container.decode(String.self, forKey: .messageId)
        self.senderName = try container.decodeIfPresent(String.self, forKey: .senderName) ?? ""
        self.subject = try container.decodeIfPresent(String.self, forKey: .subject) ?? ""
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.urgency = try container.decodeIfPresent(BriefingUrgency.self, forKey: .urgency) ?? .normal
        self.dateTs = try container.decodeIfPresent(Int64.self, forKey: .dateTs) ?? 0
        self.isRead = try container.decodeIfPresent(Bool.self, forKey: .isRead) ?? false
        self.isStarred = try container.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        self.isSnoozed = try container.decodeIfPresent(Bool.self, forKey: .isSnoozed) ?? false
        self.isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
}

public struct BriefingSection: Codable, Sendable, Equatable, Identifiable {
    public var kind: BriefingSectionKind
    public var title: String
    public var items: [BriefingItem]

    public var id: String { kind.rawValue }

    public init(kind: BriefingSectionKind, title: String, items: [BriefingItem]) {
        self.kind = kind
        self.title = title
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case kind
        case title
        case items
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(BriefingSectionKind.self, forKey: .kind)
        self.title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.items = try container.decodeIfPresent([BriefingItem].self, forKey: .items) ?? []
    }
}

public struct AiDailyBriefingResult: Codable, Sendable, Equatable {
    public var headline: String
    public var generatedAtTs: Int64
    public var windowHours: Int
    public var analyzedCount: Int
    public var sections: [BriefingSection]

    public var generatedAtDate: Date {
        Date(timeIntervalSince1970: TimeInterval(generatedAtTs))
    }

    public init(
        headline: String,
        generatedAtTs: Int64,
        windowHours: Int,
        analyzedCount: Int,
        sections: [BriefingSection]
    ) {
        self.headline = headline
        self.generatedAtTs = generatedAtTs
        self.windowHours = windowHours
        self.analyzedCount = analyzedCount
        self.sections = sections
    }

    enum CodingKeys: String, CodingKey {
        case headline
        case generatedAtTs = "generated_at_ts"
        case windowHours = "window_hours"
        case analyzedCount = "analyzed_count"
        case sections
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.headline = try container.decodeIfPresent(String.self, forKey: .headline) ?? ""
        self.generatedAtTs = try container.decodeIfPresent(Int64.self, forKey: .generatedAtTs) ?? 0
        self.windowHours = try container.decodeIfPresent(Int.self, forKey: .windowHours) ?? 48
        self.analyzedCount = try container.decodeIfPresent(Int.self, forKey: .analyzedCount) ?? 0
        self.sections = try container.decodeIfPresent([BriefingSection].self, forKey: .sections) ?? []
    }
}

public struct InboxCitation: Codable, Sendable, Equatable, Identifiable {
    public var messageId: String
    public var senderName: String
    public var subject: String
    public var snippet: String
    public var dateTs: Int64

    public var id: String { messageId }

    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(dateTs))
    }

    public init(
        messageId: String,
        senderName: String,
        subject: String,
        snippet: String,
        dateTs: Int64
    ) {
        self.messageId = messageId
        self.senderName = senderName
        self.subject = subject
        self.snippet = snippet
        self.dateTs = dateTs
    }

    enum CodingKeys: String, CodingKey {
        case messageId = "message_id"
        case senderName = "sender_name"
        case subject
        case snippet
        case dateTs = "date_ts"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.messageId = try container.decode(String.self, forKey: .messageId)
        self.senderName = try container.decodeIfPresent(String.self, forKey: .senderName) ?? ""
        self.subject = try container.decodeIfPresent(String.self, forKey: .subject) ?? ""
        self.snippet = try container.decodeIfPresent(String.self, forKey: .snippet) ?? ""
        self.dateTs = try container.decodeIfPresent(Int64.self, forKey: .dateTs) ?? 0
    }
}

public struct AiAskInboxResult: Codable, Sendable, Equatable {
    public var answer: String
    public var citations: [InboxCitation]
    public var retrievedCount: Int

    public init(answer: String, citations: [InboxCitation], retrievedCount: Int) {
        self.answer = answer
        self.citations = citations
        self.retrievedCount = retrievedCount
    }

    enum CodingKeys: String, CodingKey {
        case answer
        case citations
        case retrievedCount = "retrieved_count"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.answer = try container.decodeIfPresent(String.self, forKey: .answer) ?? ""
        self.citations = try container.decodeIfPresent([InboxCitation].self, forKey: .citations) ?? []
        self.retrievedCount = try container.decodeIfPresent(Int.self, forKey: .retrievedCount) ?? 0
    }
}

public enum AiBriefingHelper {
    public static func isNotConfiguredError(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("ai_not_configured")
            || lower.contains("settings -> ai")
            || lower.contains("settings → ai")
            || lower.contains("设置 -> ai")
            || lower.contains("设置 → ai")
    }

    public static func resolveAskQuestion(
        explicit: String?,
        currentInput: String,
        lastQuestion: String
    ) -> String? {
        if let explicit {
            let trimmed = explicit.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        let currentTrimmed = currentInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !currentTrimmed.isEmpty {
            return currentTrimmed
        }
        let lastTrimmed = lastQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        return lastTrimmed.isEmpty ? nil : lastTrimmed
    }
}
