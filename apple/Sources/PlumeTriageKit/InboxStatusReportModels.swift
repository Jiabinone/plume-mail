import Foundation

/// Time horizon filter applied to visible inbox messages before compiling a status report.
public enum StatusReportTimeWindow: String, CaseIterable, Codable, Sendable, Identifiable {
    case last7Days
    case last14Days
    case last30Days
    case allVisible

    public var id: String { rawValue }

    public var dayCount: Int? {
        switch self {
        case .last7Days: 7
        case .last14Days: 14
        case .last30Days: 30
        case .allVisible: nil
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        InboxStatusReportL10n.string("status_report.window.\(rawValue)", localeCode: localeCode)
    }

    public func shortLabel(localeCode: String) -> String {
        InboxStatusReportL10n.string("status_report.window.short.\(rawValue)", localeCode: localeCode)
    }
}

/// Target audience framing for the compiled bilingual executive memo.
public enum StatusReportTemplate: String, CaseIterable, Codable, Sendable, Identifiable {
    case weeklyExecutive
    case clientMemo
    case teamHandover

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .weeklyExecutive: "chart.line.uptrend.xyaxis"
        case .clientMemo: "person.2.badge.key"
        case .teamHandover: "arrow.triangle.swap"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        InboxStatusReportL10n.string("status_report.template.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        InboxStatusReportL10n.string("status_report.template.\(rawValue).subtitle", localeCode: localeCode)
    }

    public var defaultSectionOrder: [StatusReportSectionKind] {
        switch self {
        case .weeklyExecutive:
            [.completedWins, .inProgress, .blockersAndRisks, .decisionsMade, .nextActions]
        case .clientMemo:
            [.completedWins, .nextActions, .decisionsMade, .inProgress, .blockersAndRisks]
        case .teamHandover:
            [.inProgress, .blockersAndRisks, .decisionsMade, .nextActions, .completedWins]
        }
    }
}

/// Output presentation mode: parallel bilingual bullets or single target language.
public enum StatusReportOutputMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case bilingualParallel
    case singleTarget

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        InboxStatusReportL10n.string("status_report.output.\(rawValue)", localeCode: localeCode)
    }
}

/// Semantic tone token for section headers (kept free of SwiftUI imports).
public enum StatusReportAccentTone: String, Codable, Sendable {
    case success
    case primary
    case danger
    case ai
    case warning
}

/// Canonical sections of an executive progress report / status memo.
public enum StatusReportSectionKind: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case completedWins
    case inProgress
    case blockersAndRisks
    case decisionsMade
    case nextActions

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .completedWins: "checkmark.seal.fill"
        case .inProgress: "arrow.triangle.2.circlepath.circle.fill"
        case .blockersAndRisks: "exclamationmark.triangle.fill"
        case .decisionsMade: "signature"
        case .nextActions: "calendar.badge.clock"
        }
    }

    public var accentTone: StatusReportAccentTone {
        switch self {
        case .completedWins: .success
        case .inProgress: .primary
        case .blockersAndRisks: .danger
        case .decisionsMade: .ai
        case .nextActions: .warning
        }
    }

    public func localizedTitle(
        localeCode: String,
        template: StatusReportTemplate = .weeklyExecutive
    ) -> String {
        if template == .clientMemo {
            switch self {
            case .completedWins:
                return InboxStatusReportL10n.string("status_report.section.client.completedWins", localeCode: localeCode)
            case .nextActions:
                return InboxStatusReportL10n.string("status_report.section.client.nextActions", localeCode: localeCode)
            case .decisionsMade:
                return InboxStatusReportL10n.string("status_report.section.client.decisionsMade", localeCode: localeCode)
            case .inProgress, .blockersAndRisks:
                break
            }
        } else if template == .teamHandover {
            switch self {
            case .inProgress:
                return InboxStatusReportL10n.string("status_report.section.handover.inProgress", localeCode: localeCode)
            case .decisionsMade:
                return InboxStatusReportL10n.string("status_report.section.handover.decisionsMade", localeCode: localeCode)
            case .blockersAndRisks:
                return InboxStatusReportL10n.string("status_report.section.handover.blockersAndRisks", localeCode: localeCode)
            case .completedWins, .nextActions:
                break
            }
        }
        return InboxStatusReportL10n.string("status_report.section.\(rawValue)", localeCode: localeCode)
    }

    /// Tolerant parser supporting snake_case and alias keys emitted by LLMs.
    public static func from(raw: String) -> StatusReportSectionKind {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "completedwins", "completed_wins", "completed", "wins", "delivered", "accomplishments":
            return .completedWins
        case "inprogress", "in_progress", "ongoing", "active", "active_threads", "workstreams":
            return .inProgress
        case "blockersandrisks", "blockers_and_risks", "blockers", "risks", "watchlist", "issues":
            return .blockersAndRisks
        case "decisionsmade", "decisions_made", "decisions", "approvals", "decisions_needed":
            return .decisionsMade
        case "nextactions", "next_actions", "next", "upcoming", "action_items", "next_week":
            return .nextActions
        default:
            return .inProgress
        }
    }
}

/// Verified email provenance entry referenced by `[M#]` tags in the report.
public struct StatusReportCitation: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let messageId: String
    public let senderName: String
    public let subject: String
    public let languageBadge: String
    public let dateTs: Int64

    public init(
        id: String,
        messageId: String,
        senderName: String,
        subject: String,
        languageBadge: String = "EN",
        dateTs: Int64 = 0
    ) {
        self.id = id
        self.messageId = messageId
        self.senderName = senderName
        self.subject = subject
        self.languageBadge = languageBadge
        self.dateTs = dateTs
    }
}

/// Single executive bullet item grounded in one or more `[M#]` email citations.
public struct StatusReportBulletItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let headline: String
    public let bilingualSubtitle: String
    public let ownerOrSender: String
    public let statusLabel: String
    public let citationTags: [String]

    public init(
        id: String,
        headline: String,
        bilingualSubtitle: String,
        ownerOrSender: String,
        statusLabel: String,
        citationTags: [String]
    ) {
        self.id = id
        self.headline = headline
        self.bilingualSubtitle = bilingualSubtitle
        self.ownerOrSender = ownerOrSender
        self.statusLabel = statusLabel
        self.citationTags = citationTags
    }
}

/// Logical section containing related bullet items.
public struct StatusReportSection: Codable, Sendable, Identifiable, Equatable {
    public var id: String { kind.rawValue }
    public let kind: StatusReportSectionKind
    public var items: [StatusReportBulletItem]

    public init(kind: StatusReportSectionKind, items: [StatusReportBulletItem]) {
        self.kind = kind
        self.items = items
    }
}

/// Live local metrics for the currently scoped inbox slice before/after compilation.
public struct StatusReportScopeStats: Sendable, Equatable {
    public let messageCount: Int
    public let uniqueSenderCount: Int
    public let needsReplyCount: Int
    public let starredCount: Int
    public let scriptTags: [String]

    public init(
        messageCount: Int,
        uniqueSenderCount: Int,
        needsReplyCount: Int,
        starredCount: Int,
        scriptTags: [String]
    ) {
        self.messageCount = messageCount
        self.uniqueSenderCount = uniqueSenderCount
        self.needsReplyCount = needsReplyCount
        self.starredCount = starredCount
        self.scriptTags = scriptTags
    }
}

/// Complete compiled report rendered and exported by the Status Report Studio.
public struct InboxStatusReportResult: Codable, Sendable, Equatable {
    public let reportTitle: String
    public let reportSubtitle: String
    public let executiveSummary: String
    public let executiveSummarySecondary: String
    public let template: StatusReportTemplate
    public let outputMode: StatusReportOutputMode
    public let targetLanguageCode: String
    public let sections: [StatusReportSection]
    public let citations: [StatusReportCitation]
    public let analyzedMessageCount: Int
    public let isAiGenerated: Bool
    public let isDemoData: Bool
    public let generatedAt: Date

    public init(
        reportTitle: String,
        reportSubtitle: String,
        executiveSummary: String,
        executiveSummarySecondary: String,
        template: StatusReportTemplate,
        outputMode: StatusReportOutputMode,
        targetLanguageCode: String,
        sections: [StatusReportSection],
        citations: [StatusReportCitation],
        analyzedMessageCount: Int,
        isAiGenerated: Bool,
        isDemoData: Bool,
        generatedAt: Date = Date()
    ) {
        self.reportTitle = reportTitle
        self.reportSubtitle = reportSubtitle
        self.executiveSummary = executiveSummary
        self.executiveSummarySecondary = executiveSummarySecondary
        self.template = template
        self.outputMode = outputMode
        self.targetLanguageCode = targetLanguageCode
        self.sections = sections
        self.citations = citations
        self.analyzedMessageCount = analyzedMessageCount
        self.isAiGenerated = isAiGenerated
        self.isDemoData = isDemoData
        self.generatedAt = generatedAt
    }

    public func citation(for tag: String) -> StatusReportCitation? {
        citations.first { $0.id == tag }
    }
}
