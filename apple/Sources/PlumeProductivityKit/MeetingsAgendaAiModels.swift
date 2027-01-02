import Foundation
import PlumeModels

/// Scope selector for cross-meeting AI executive briefing and triage.
public enum MeetingsAgendaAiFocusScope: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case visibleSlate = "visible_slate"
    case todayOnly = "today_only"
    case conflictsAndRsvp = "conflicts_and_rsvp"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .visibleSlate: return "meetings_agenda_ai.scope.visible_slate"
        case .todayOnly: return "meetings_agenda_ai.scope.today_only"
        case .conflictsAndRsvp: return "meetings_agenda_ai.scope.conflicts_and_rsvp"
        }
    }

    public var systemImage: String {
        switch self {
        case .visibleSlate: return "square.stack.3d.up"
        case .todayOnly: return "sun.max.fill"
        case .conflictsAndRsvp: return "exclamationmark.triangle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MeetingsAgendaAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Action-oriented triage tier assigned to each meeting in the portfolio matrix.
public enum MeetingsAgendaTriageTier: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case mustAttend = "must_attend"
    case prepNeeded = "prep_needed"
    case rescheduleCandidate = "reschedule_candidate"
    case delegateOrAsync = "delegate_or_async"

    public var id: String { rawValue }

    public var l10nKey: String {
        "meetings_agenda_ai.tier.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .mustAttend: return "star.circle.fill"
        case .prepNeeded: return "checklist"
        case .rescheduleCandidate: return "calendar.badge.exclamationmark"
        case .delegateOrAsync: return "arrow.triangle.branch"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .rescheduleCandidate: return 0
        case .mustAttend: return 1
        case .prepNeeded: return 2
        case .delegateOrAsync: return 3
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MeetingsAgendaAiL10n.string(l10nKey, localeCode: localeCode)
    }

    public static func from(raw: String?) -> MeetingsAgendaTriageTier {
        let norm = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_") ?? ""
        if let exact = MeetingsAgendaTriageTier(rawValue: norm) {
            return exact
        }
        if norm.contains("reschedule") || norm.contains("conflict") {
            return .rescheduleCandidate
        }
        if norm.contains("must") || norm.contains("critical") || norm.contains("high") {
            return .mustAttend
        }
        if norm.contains("delegate") || norm.contains("async") || norm.contains("skip") {
            return .delegateOrAsync
        }
        return .prepNeeded
    }
}

/// Outbound communication / handover intent supported by the Studio composer.
public enum MeetingsAgendaAiDraftIntent: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case preReadReminder = "pre_read_reminder"
    case conflictRescheduleNote = "conflict_reschedule_note"
    case executiveHandoverPack = "executive_handover_pack"

    public var id: String { rawValue }

    public var l10nKey: String {
        "meetings_agenda_ai.intent.\(rawValue)"
    }

    public var subtitleL10nKey: String {
        "meetings_agenda_ai.intent.\(rawValue).desc"
    }

    public var systemImage: String {
        switch self {
        case .preReadReminder: return "doc.text.magnifyingglass"
        case .conflictRescheduleNote: return "calendar.badge.clock"
        case .executiveHandoverPack: return "paperplane.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MeetingsAgendaAiL10n.string(l10nKey, localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        MeetingsAgendaAiL10n.string(subtitleL10nKey, localeCode: localeCode)
    }
}

/// Studio workspace tab selector.
public enum MeetingsAgendaAiStudioTab: String, CaseIterable, Identifiable, Sendable, Hashable {
    case executiveDigest = "executive_digest"
    case triageMatrix = "triage_matrix"
    case handoverStudio = "handover_studio"

    public var id: String { rawValue }

    public var l10nKey: String {
        "meetings_agenda_ai.studio.tab.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .executiveDigest: return "text.document"
        case .triageMatrix: return "square.grid.2x2"
        case .handoverStudio: return "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        MeetingsAgendaAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Generation provenance indicator for AI briefings and drafts.
public enum MeetingsAgendaAiSource: String, Codable, Sendable, Hashable {
    case ai
    case localFallback = "local_fallback"

    public func localizedBadge(isDemo: Bool, localeCode: String) -> String {
        switch self {
        case .ai:
            return MeetingsAgendaAiL10n.string("meetings_agenda_ai.badge.ai", localeCode: localeCode)
        case .localFallback:
            return MeetingsAgendaAiL10n.string(
                isDemo ? "meetings_agenda_ai.badge.demo" : "meetings_agenda_ai.badge.local",
                localeCode: localeCode
            )
        }
    }
}

/// Prioritized triage entry anchored to an existing `MeetingAgendaItem`.
public struct MeetingsAgendaAiMeetingRank: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let meetingId: String
    public let title: String
    public let organizer: String
    public var tier: MeetingsAgendaTriageTier
    public var readinessGap: String
    public var recommendedAction: String
    public var secondaryAction: String

    public init(
        id: String? = nil,
        meetingId: String,
        title: String,
        organizer: String,
        tier: MeetingsAgendaTriageTier,
        readinessGap: String,
        recommendedAction: String,
        secondaryAction: String = ""
    ) {
        self.id = id ?? meetingId
        self.meetingId = meetingId
        self.title = title
        self.organizer = organizer
        self.tier = tier
        self.readinessGap = readinessGap
        self.recommendedAction = recommendedAction
        self.secondaryAction = secondaryAction
    }
}

/// Cross-meeting bilingual executive briefing and triage matrix payload.
public struct MeetingsAgendaAiBriefing: Codable, Equatable, Sendable {
    public var headline: String
    public var secondaryHeadline: String
    public var executiveSummary: String
    public var secondarySummary: String
    public var prepChecklist: [String]
    public var crossMeetingThemes: [String]
    public var rankedMeetings: [MeetingsAgendaAiMeetingRank]
    public var conflictAdvice: String
    public var source: MeetingsAgendaAiSource
    public var targetLanguage: TranslationTargetLanguage
    public var scope: MeetingsAgendaAiFocusScope
    public var generatedAt: Date
    public var fromCache: Bool

    public init(
        headline: String,
        secondaryHeadline: String = "",
        executiveSummary: String,
        secondarySummary: String = "",
        prepChecklist: [String],
        crossMeetingThemes: [String],
        rankedMeetings: [MeetingsAgendaAiMeetingRank],
        conflictAdvice: String,
        source: MeetingsAgendaAiSource,
        targetLanguage: TranslationTargetLanguage,
        scope: MeetingsAgendaAiFocusScope = .visibleSlate,
        generatedAt: Date = Date(),
        fromCache: Bool = false
    ) {
        self.headline = headline
        self.secondaryHeadline = secondaryHeadline
        self.executiveSummary = executiveSummary
        self.secondarySummary = secondarySummary
        self.prepChecklist = prepChecklist
        self.crossMeetingThemes = crossMeetingThemes
        self.rankedMeetings = rankedMeetings
        self.conflictAdvice = conflictAdvice
        self.source = source
        self.targetLanguage = targetLanguage
        self.scope = scope
        self.generatedAt = generatedAt
        self.fromCache = fromCache
    }
}

/// Localized outbound pre-read / reschedule / handover draft with native back-translation verification.
public struct MeetingsAgendaAiDraft: Codable, Equatable, Sendable {
    public var intent: MeetingsAgendaAiDraftIntent
    public var targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var source: MeetingsAgendaAiSource

    public init(
        intent: MeetingsAgendaAiDraftIntent,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        source: MeetingsAgendaAiSource
    ) {
        self.intent = intent
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.source = source
    }
}
