import Foundation
import PlumeModels

public enum ThreadBriefTab: String, CaseIterable, Identifiable, Sendable {
    case overview
    case decisions
    case questions
    case commitments

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ThreadBriefL10n.string("thread.brief.tab.\(rawValue)", localeCode: localeCode)
    }

    public var systemImage: String {
        switch self {
        case .overview: "rectangle.3.group"
        case .decisions: "checkmark.seal"
        case .questions: "questionmark.bubble"
        case .commitments: "calendar.badge.clock"
        }
    }
}

public enum ThreadBriefQuestionStatus: String, Codable, Sendable, Hashable {
    case open
    case likelyAnswered
}

public enum ThreadBriefEntryKind: String, Codable, Sendable, CaseIterable, Hashable {
    case decision
    case question
    case deadline
    case amount
}

public struct ThreadBriefItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let kind: ThreadBriefEntryKind
    public let text: String
    public let messageId: String
    public let senderName: String
    public let senderAddress: String
    public let dateTs: Int64
    public let questionStatus: ThreadBriefQuestionStatus?
    public let answeredByName: String?
    public let confidence: Double

    public init(
        id: String,
        kind: ThreadBriefEntryKind,
        text: String,
        messageId: String,
        senderName: String,
        senderAddress: String,
        dateTs: Int64,
        questionStatus: ThreadBriefQuestionStatus? = nil,
        answeredByName: String? = nil,
        confidence: Double
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.messageId = messageId
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.dateTs = dateTs
        self.questionStatus = questionStatus
        self.answeredByName = answeredByName
        self.confidence = min(1.0, max(0.0, confidence))
    }
}

public struct ThreadParticipantPulse: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String { email }
    public let email: String
    public let displayName: String
    public let messageCount: Int
    public let shareRatio: Double
    public let isLastSender: Bool
    public let isVip: Bool
    public let averageReplyGapSeconds: Int64?

    public init(
        email: String,
        displayName: String,
        messageCount: Int,
        shareRatio: Double,
        isLastSender: Bool,
        isVip: Bool,
        averageReplyGapSeconds: Int64?
    ) {
        self.email = email
        self.displayName = displayName
        self.messageCount = messageCount
        self.shareRatio = shareRatio
        self.isLastSender = isLastSender
        self.isVip = isVip
        self.averageReplyGapSeconds = averageReplyGapSeconds
    }
}

public struct ThreadExecutiveBrief: Codable, Sendable, Equatable {
    public let subject: String
    public let messageCount: Int
    public let participantCount: Int
    public let spanHours: Int
    public let lastSenderName: String
    public let lastMessageTs: Int64
    public let decisions: [ThreadBriefItem]
    public let openQuestions: [ThreadBriefItem]
    public let deadlines: [ThreadBriefItem]
    public let amounts: [ThreadBriefItem]
    public let participants: [ThreadParticipantPulse]
    public let isDemoSample: Bool

    public var unresolvedQuestionCount: Int {
        openQuestions.filter { $0.questionStatus != .likelyAnswered }.count
    }

    public var likelyAnsweredQuestionCount: Int {
        openQuestions.filter { $0.questionStatus == .likelyAnswered }.count
    }

    public var commitmentsCount: Int {
        deadlines.count + amounts.count
    }

    public var totalExtractedCount: Int {
        decisions.count + openQuestions.count + deadlines.count + amounts.count
    }

    public init(
        subject: String,
        messageCount: Int,
        participantCount: Int,
        spanHours: Int,
        lastSenderName: String,
        lastMessageTs: Int64,
        decisions: [ThreadBriefItem],
        openQuestions: [ThreadBriefItem],
        deadlines: [ThreadBriefItem],
        amounts: [ThreadBriefItem],
        participants: [ThreadParticipantPulse],
        isDemoSample: Bool
    ) {
        self.subject = subject
        self.messageCount = messageCount
        self.participantCount = participantCount
        self.spanHours = spanHours
        self.lastSenderName = lastSenderName
        self.lastMessageTs = lastMessageTs
        self.decisions = decisions
        self.openQuestions = openQuestions
        self.deadlines = deadlines
        self.amounts = amounts
        self.participants = participants
        self.isDemoSample = isDemoSample
    }
}
