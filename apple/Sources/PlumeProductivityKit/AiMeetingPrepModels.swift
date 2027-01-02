import Foundation
import PlumeModels

/// Active workspace tab inside `AiMeetingPrepSheetView`.
public enum AiMeetingPrepTab: String, CaseIterable, Identifiable, Sendable {
    case prepBrief = "prep_brief"
    case rsvpStudio = "rsvp_studio"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .prepBrief: return "meeting_prep.tab.brief"
        case .rsvpStudio: return "meeting_prep.tab.rsvp"
        }
    }

    public var systemImage: String {
        switch self {
        case .prepBrief: return "doc.text.magnifyingglass"
        case .rsvpStudio: return "envelope.badge.shield.half.filled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiMeetingPrepL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// RSVP decision intent for cross-language reply drafting.
public enum AiMeetingRsvpIntent: String, Codable, CaseIterable, Identifiable, Sendable {
    case accept
    case tentative
    case decline
    case proposeNewTime = "propose_new_time"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .accept: return "meeting_prep.rsvp.intent.accept"
        case .tentative: return "meeting_prep.rsvp.intent.tentative"
        case .decline: return "meeting_prep.rsvp.intent.decline"
        case .proposeNewTime: return "meeting_prep.rsvp.intent.propose_new_time"
        }
    }

    public var systemImage: String {
        switch self {
        case .accept: return "checkmark.circle.fill"
        case .tentative: return "questionmark.circle.fill"
        case .decline: return "xmark.circle.fill"
        case .proposeNewTime: return "calendar.badge.clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiMeetingPrepL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Register / tone for generated cross-language RSVP replies.
public enum AiMeetingRsvpTone: String, Codable, CaseIterable, Identifiable, Sendable {
    case politeFormal = "polite_formal"
    case directExecutive = "direct_executive"
    case warmCollaborative = "warm_collaborative"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .politeFormal: return "meeting_prep.rsvp.tone.polite_formal"
        case .directExecutive: return "meeting_prep.rsvp.tone.direct_executive"
        case .warmCollaborative: return "meeting_prep.rsvp.tone.warm_collaborative"
        }
    }

    public var systemImage: String {
        switch self {
        case .politeFormal: return "briefcase"
        case .directExecutive: return "bolt.horizontal.circle"
        case .warmCollaborative: return "hands.sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiMeetingPrepL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Unified input model constructible from either a Reader `CalendarInvite`
/// or a Meetings Hub `MeetingAgendaItem`.
public struct AiMeetingPrepInput: Identifiable, Equatable, Sendable {
    public let id: String
    public let sourceMessageId: String
    public let accountId: String
    public let title: String
    public let organizerName: String?
    public let organizerEmail: String?
    public let attendees: [CalendarAttendee]
    public let startDate: Date?
    public let endDate: Date?
    public let timeDisplayText: String
    public let timezone: String?
    public let isAllDay: Bool
    public let location: String?
    public let conferenceUrl: String?
    public let meetingCode: String?
    public let passcode: String?
    public let descriptionText: String
    public let emailSubject: String
    public let emailBody: String
    public let conflictingTitles: [String]
    public let conflictNote: String?
    public let isSample: Bool

    public init(
        id: String,
        sourceMessageId: String,
        accountId: String,
        title: String,
        organizerName: String? = nil,
        organizerEmail: String? = nil,
        attendees: [CalendarAttendee] = [],
        startDate: Date? = nil,
        endDate: Date? = nil,
        timeDisplayText: String = "",
        timezone: String? = nil,
        isAllDay: Bool = false,
        location: String? = nil,
        conferenceUrl: String? = nil,
        meetingCode: String? = nil,
        passcode: String? = nil,
        descriptionText: String = "",
        emailSubject: String = "",
        emailBody: String = "",
        conflictingTitles: [String] = [],
        conflictNote: String? = nil,
        isSample: Bool = false
    ) {
        self.id = id
        self.sourceMessageId = sourceMessageId
        self.accountId = accountId
        self.title = title
        self.organizerName = organizerName
        self.organizerEmail = organizerEmail
        self.attendees = attendees
        self.startDate = startDate
        self.endDate = endDate
        self.timeDisplayText = timeDisplayText
        self.timezone = timezone
        self.isAllDay = isAllDay
        self.location = location
        self.conferenceUrl = conferenceUrl
        self.meetingCode = meetingCode
        self.passcode = passcode
        self.descriptionText = descriptionText
        self.emailSubject = emailSubject
        self.emailBody = emailBody
        self.conflictingTitles = conflictingTitles
        self.conflictNote = conflictNote
        self.isSample = isSample
    }

    public init(
        detail: MessageDetail,
        invite: CalendarInvite,
        conflictAssessment: CalendarConflictAssessment? = nil,
        localeCode: String = "en"
    ) {
        let locale = Locale(identifier: localeCode)
        let cal = CalendarConflictEngine.preferredDisplayCalendar(for: invite, fallback: .current)
        let interval = CalendarConflictEngine.resolveEventInterval(for: invite, calendar: cal)
        let timeText = CalendarInviteHelper.formattedTimeRange(for: invite, locale: locale, timeZone: cal.timeZone)
        let resolvedTitle = invite.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? detail.summary.subject
            : invite.summary

        var conflictTitles: [String] = []
        var note: String? = nil
        if let assessment = conflictAssessment {
            switch assessment.status {
            case .conflict(let overlapping):
                conflictTitles = overlapping.map(\.title)
                if let suggestion = assessment.suggestions.first {
                    let altStart = suggestion.startDate.formatted(
                        Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
                    )
                    let altEnd = suggestion.endDate.formatted(
                        Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
                    )
                    note = AiMeetingPrepL10n.format(
                        "meeting_prep.conflict.suggested_slot",
                        localeCode: localeCode,
                        "\(altStart) – \(altEnd)"
                    )
                }
            case .tightBuffer(let adjacent, let minGap):
                conflictTitles = []
                if let first = adjacent.first {
                    note = AiMeetingPrepL10n.format(
                        "meeting_prep.conflict.tight_buffer",
                        localeCode: localeCode,
                        Int64(minGap),
                        first.title
                    )
                }
            case .free, .allDay, .cancelled:
                break
            }
        }

        self.init(
            id: "\(detail.summary.id):\(invite.id)",
            sourceMessageId: detail.summary.id,
            accountId: detail.summary.accountId,
            title: resolvedTitle,
            organizerName: invite.organizerName ?? detail.summary.from.name,
            organizerEmail: invite.organizerEmail ?? detail.summary.from.address,
            attendees: invite.attendees,
            startDate: interval?.start,
            endDate: interval?.end,
            timeDisplayText: timeText,
            timezone: invite.timezone,
            isAllDay: invite.isAllDay,
            location: invite.location,
            conferenceUrl: invite.conferenceUrl,
            meetingCode: nil,
            passcode: nil,
            descriptionText: invite.description ?? "",
            emailSubject: detail.summary.subject,
            emailBody: detail.textBody,
            conflictingTitles: conflictTitles,
            conflictNote: note,
            isSample: false
        )
    }

    public init(
        item: MeetingAgendaItem,
        detail: MessageDetail? = nil,
        localeCode: String = "en"
    ) {
        let locale = Locale(identifier: localeCode)
        let formattedTime: String
        if let invite = item.calendarInvite, !invite.startRaw.isEmpty {
            formattedTime = CalendarInviteHelper.formattedTimeRange(for: invite, locale: locale)
        } else if let start = item.startDate {
            let datePart = start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale))
            if let end = item.endDate, end > start {
                formattedTime = "\(datePart) – \(end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))"
            } else {
                formattedTime = datePart
            }
        } else {
            formattedTime = AiMeetingPrepL10n.string("meeting_prep.meta.time_tbd", localeCode: localeCode)
        }

        self.init(
            id: item.id,
            sourceMessageId: item.sourceMessageId,
            accountId: item.accountId,
            title: item.title,
            organizerName: item.organizer ?? item.calendarInvite?.organizerName ?? detail?.summary.from.name,
            organizerEmail: item.organizerEmail ?? item.calendarInvite?.organizerEmail ?? detail?.summary.from.address,
            attendees: item.calendarInvite?.attendees ?? [],
            startDate: item.startDate,
            endDate: item.endDate,
            timeDisplayText: formattedTime,
            timezone: item.calendarInvite?.timezone,
            isAllDay: item.calendarInvite?.isAllDay ?? false,
            location: item.location ?? item.calendarInvite?.location,
            conferenceUrl: item.verifiedJoinUrl?.absoluteString ?? item.calendarInvite?.conferenceUrl,
            meetingCode: item.meetingCode,
            passcode: item.passcode,
            descriptionText: item.calendarInvite?.description ?? "",
            emailSubject: detail?.summary.subject ?? item.title,
            emailBody: detail?.textBody ?? "",
            conflictingTitles: item.conflictingTitles,
            conflictNote: item.hasConflict
                ? AiMeetingPrepL10n.format(
                    "meeting_prep.conflict.overlaps_list",
                    localeCode: localeCode,
                    item.conflictingTitles.joined(separator: ", ")
                )
                : nil,
            isSample: item.isSample
        )
    }

    public var hasConflict: Bool {
        !conflictingTitles.isEmpty
    }

    public var organizerDisplay: String {
        let name = organizerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let email = organizerEmail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty { return name }
        if !email.isEmpty { return email }
        return AiMeetingPrepL10n.string("meeting_prep.meta.unknown_organizer", localeCode: "en")
    }
}

/// Compact excerpt from a locally matched related mailbox message.
public struct AiMeetingPrepContextItem: Identifiable, Codable, Sendable, Equatable {
    public var id: String { messageId }
    public let messageId: String
    public let sender: String
    public let subject: String
    public let snippet: String
    public let date: Date

    public init(
        messageId: String,
        sender: String,
        subject: String,
        snippet: String,
        date: Date
    ) {
        self.messageId = messageId
        self.sender = sender
        self.subject = subject
        self.snippet = snippet
        self.date = date
    }
}

/// Bilingual agenda line item (original language + localized translation).
public struct AiMeetingAgendaPoint: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let original: String
    public let translated: String
    public let ownerHint: String?

    public init(
        id: String,
        original: String,
        translated: String,
        ownerHint: String? = nil
    ) {
        self.id = id
        self.original = original
        self.translated = translated
        self.ownerHint = ownerHint
    }
}

/// Complete AI meeting preparation brief persisted in SQLite translation cache.
public struct AiMeetingPrepReport: Codable, Sendable, Equatable {
    public let detectedLanguage: TranslationTargetLanguage
    public let targetLanguage: TranslationTargetLanguage
    public let translatedTitle: String
    public let executiveSummary: String
    public let agendaPoints: [AiMeetingAgendaPoint]
    public let openQuestions: [String]
    public let talkingPoints: [String]
    public let riskAndConflictNotes: [String]
    public let recommendedRsvp: AiMeetingRsvpIntent
    public let generatedAt: Date
    public let fromCache: Bool
    public let isDemoFixture: Bool
    public let isBaselineFallback: Bool

    public init(
        detectedLanguage: TranslationTargetLanguage,
        targetLanguage: TranslationTargetLanguage = .zhHans,
        translatedTitle: String,
        executiveSummary: String,
        agendaPoints: [AiMeetingAgendaPoint],
        openQuestions: [String],
        talkingPoints: [String],
        riskAndConflictNotes: [String],
        recommendedRsvp: AiMeetingRsvpIntent,
        generatedAt: Date = Date(),
        fromCache: Bool = false,
        isDemoFixture: Bool = false,
        isBaselineFallback: Bool = false
    ) {
        self.detectedLanguage = detectedLanguage
        self.targetLanguage = targetLanguage
        self.translatedTitle = translatedTitle
        self.executiveSummary = executiveSummary
        self.agendaPoints = agendaPoints
        self.openQuestions = openQuestions
        self.talkingPoints = talkingPoints
        self.riskAndConflictNotes = riskAndConflictNotes
        self.recommendedRsvp = recommendedRsvp
        self.generatedAt = generatedAt
        self.fromCache = fromCache
        self.isDemoFixture = isDemoFixture
        self.isBaselineFallback = isBaselineFallback
    }

    public func withFromCache(_ cached: Bool) -> AiMeetingPrepReport {
        AiMeetingPrepReport(
            detectedLanguage: detectedLanguage,
            targetLanguage: targetLanguage,
            translatedTitle: translatedTitle,
            executiveSummary: executiveSummary,
            agendaPoints: agendaPoints,
            openQuestions: openQuestions,
            talkingPoints: talkingPoints,
            riskAndConflictNotes: riskAndConflictNotes,
            recommendedRsvp: recommendedRsvp,
            generatedAt: generatedAt,
            fromCache: cached,
            isDemoFixture: isDemoFixture,
            isBaselineFallback: isBaselineFallback
        )
    }
}

/// Generated cross-language RSVP reply with mother-tongue back-translation.
public struct AiMeetingRsvpDraft: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let nativeLanguage: TranslationTargetLanguage
    public let intent: AiMeetingRsvpIntent
    public let tone: AiMeetingRsvpTone
    public var subject: String
    public var body: String
    public let backTranslation: String
    public let culturalNote: String
    public let isDemoFixture: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        intent: AiMeetingRsvpIntent,
        tone: AiMeetingRsvpTone,
        subject: String,
        body: String,
        backTranslation: String,
        culturalNote: String = "",
        isDemoFixture: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.nativeLanguage = nativeLanguage
        self.intent = intent
        self.tone = tone
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.culturalNote = culturalNote
        self.isDemoFixture = isDemoFixture
    }
}

/// Category of deterministic factual token verified across the RSVP draft.
public enum AiMeetingFactualKind: String, Codable, Sendable, Equatable {
    case date
    case time
    case timezone
    case meetingCode = "meeting_code"
    case url
    case amount
}

/// Verification badge showing whether a factual token from the invite appears in the RSVP draft.
public struct AiMeetingFactualCheck: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let token: String
    public let kind: AiMeetingFactualKind
    public let preserved: Bool

    public init(
        id: String? = nil,
        token: String,
        kind: AiMeetingFactualKind,
        preserved: Bool
    ) {
        self.id = id ?? "\(kind.rawValue):\(token)"
        self.token = token
        self.kind = kind
        self.preserved = preserved
    }
}
