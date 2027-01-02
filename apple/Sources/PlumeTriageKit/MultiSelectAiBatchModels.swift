import Foundation
import PlumeModels

/// The 4 synthesis lenses supported by Multi-Select AI Batch Intelligence.
public enum MultiSelectAiLens: String, CaseIterable, Identifiable, Sendable, Hashable {
    case executiveBrief = "executive_brief"
    case commitmentsDeadlines = "commitments_deadlines"
    case compareQuotes = "compare_quotes"
    case priorityTriage = "priority_triage"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveBrief: "sparkles.rectangle.stack"
        case .commitmentsDeadlines: "calendar.badge.clock"
        case .compareQuotes: "tablecells"
        case .priorityTriage: "line.3.horizontal.decrease.circle"
        }
    }

    public init(rawMode: String) {
        self = MultiSelectAiLens(rawValue: rawMode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            ?? .executiveBrief
    }

    public func localizedTitle(localeCode: String) -> String {
        MultiSelectAiBatchL10n.string("batch.ai.lens.\(rawValue)", localeCode: localeCode)
    }

    public func localizedHint(count: Int, localeCode: String) -> String {
        MultiSelectAiBatchL10n.format("batch.ai.lens.hint.\(rawValue)", localeCode: localeCode, Int64(count))
    }
}

/// Output language selector options for cross-language batch synthesis.
public enum MultiSelectAiOutputLanguageOption: String, CaseIterable, Identifiable, Sendable, Hashable {
    case auto = ""
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue.isEmpty ? "auto" : rawValue }

    public var rpcValue: String? {
        rawValue.isEmpty ? nil : rawValue
    }

    public func localizedTitle(localeCode: String) -> String {
        let key: String = switch self {
        case .auto: "batch.ai.lang.auto"
        case .zhHans: "batch.ai.lang.zh_hans"
        case .en: "batch.ai.lang.en"
        case .ja: "batch.ai.lang.ja"
        case .ko: "batch.ai.lang.ko"
        case .fr: "batch.ai.lang.fr"
        case .de: "batch.ai.lang.de"
        case .es: "batch.ai.lang.es"
        }
        return MultiSelectAiBatchL10n.string(key, localeCode: localeCode)
    }
}

/// Canonical P0 / P1 / P2 triage priority tier.
public enum MultiSelectAiPriority: String, CaseIterable, Identifiable, Sendable, Hashable, Comparable {
    case p0 = "p0"
    case p1 = "p1"
    case p2 = "p2"

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .p0: 0
        case .p1: 1
        case .p2: 2
        }
    }

    public static func < (lhs: MultiSelectAiPriority, rhs: MultiSelectAiPriority) -> Bool {
        lhs.rank < rhs.rank
    }

    public init(rawPriority: String) {
        switch rawPriority.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "p0", "high", "urgent", "critical":
            self = .p0
        case "p1", "medium", "normal":
            self = .p1
        default:
            self = .p2
        }
    }

    public var badgeCode: String {
        rawValue.uppercased()
    }

    public func localizedLabel(localeCode: String) -> String {
        MultiSelectAiBatchL10n.string("batch.ai.priority.\(rawValue)", localeCode: localeCode)
    }
}

/// Recommended per-message triage action emitted by `ai.batch_analyze`.
public enum MultiSelectAiRecommendedAction: String, CaseIterable, Identifiable, Sendable, Hashable {
    case reply = "reply"
    case star = "star"
    case snooze = "snooze"
    case archive = "archive"
    case keep = "keep"

    public var id: String { rawValue }

    public init(rawAction: String) {
        self = MultiSelectAiRecommendedAction(
            rawValue: rawAction.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        ) ?? .keep
    }

    public var systemImage: String {
        switch self {
        case .reply: "arrowshape.turn.up.left"
        case .star: "star.fill"
        case .snooze: "clock"
        case .archive: "archivebox"
        case .keep: "tray"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        MultiSelectAiBatchL10n.string("batch.ai.rec.\(rawValue)", localeCode: localeCode)
    }
}

/// UI-decoupled fact row representing one email in the structured comparison matrix.
public struct MultiSelectAiFactRow: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { messageId }

    public let messageId: String
    public let sender: String
    public let topic: String
    public let keyValue: String
    public let detectedLanguage: String
    public let translatedSummary: String

    public init(
        messageId: String,
        sender: String,
        topic: String,
        keyValue: String,
        detectedLanguage: String,
        translatedSummary: String
    ) {
        self.messageId = messageId
        self.sender = sender
        self.topic = topic
        self.keyValue = keyValue
        self.detectedLanguage = detectedLanguage
        self.translatedSummary = translatedSummary
    }
}

/// UI-decoupled priority triage recommendation for one email.
public struct MultiSelectAiTriageItem: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { messageId }

    public let messageId: String
    public let priority: MultiSelectAiPriority
    public let recommendedAction: MultiSelectAiRecommendedAction
    public let reason: String

    public init(
        messageId: String,
        priority: MultiSelectAiPriority,
        recommendedAction: MultiSelectAiRecommendedAction,
        reason: String
    ) {
        self.messageId = messageId
        self.priority = priority
        self.recommendedAction = recommendedAction
        self.reason = reason
    }
}

/// Presentation-ready report model decoupled from RPC transport structs.
public struct MultiSelectAiBatchReport: Sendable, Equatable {
    public let selectionFingerprint: String
    public let lens: MultiSelectAiLens
    public let outputLanguage: String
    public let headline: String
    public let keyFindings: [String]
    public let comparisonRows: [MultiSelectAiFactRow]
    public let triageItems: [MultiSelectAiTriageItem]
    public let analyzedCount: Int
    public let languagesDetected: [String]
    public let cached: Bool

    public init(
        selectionFingerprint: String,
        lens: MultiSelectAiLens,
        outputLanguage: String,
        headline: String,
        keyFindings: [String],
        comparisonRows: [MultiSelectAiFactRow],
        triageItems: [MultiSelectAiTriageItem],
        analyzedCount: Int,
        languagesDetected: [String],
        cached: Bool
    ) {
        self.selectionFingerprint = selectionFingerprint
        self.lens = lens
        self.outputLanguage = outputLanguage
        self.headline = headline
        self.keyFindings = keyFindings
        self.comparisonRows = comparisonRows
        self.triageItems = triageItems
        self.analyzedCount = analyzedCount
        self.languagesDetected = languagesDetected
        self.cached = cached
    }
}

/// Resolved slices of live `MessageSummary` items partitioned by AI triage priority.
public struct MultiSelectAiPriorityBuckets: Sendable, Equatable {
    public let p0Messages: [MessageSummary]
    public let p1Messages: [MessageSummary]
    public let p2Messages: [MessageSummary]
    public let unstarredP0Messages: [MessageSummary]
    public let highPriorityMessages: [MessageSummary]

    public var p0Count: Int { p0Messages.count }
    public var p1Count: Int { p1Messages.count }
    public var p2Count: Int { p2Messages.count }

    public init(
        p0Messages: [MessageSummary],
        p1Messages: [MessageSummary],
        p2Messages: [MessageSummary]
    ) {
        self.p0Messages = p0Messages
        self.p1Messages = p1Messages
        self.p2Messages = p2Messages
        self.unstarredP0Messages = p0Messages.filter { !$0.isStarred }
        self.highPriorityMessages = p0Messages + p1Messages
    }
}
