import Foundation
import PlumeModels

/// Overall schedule congestion risk tier produced by the AI Schedule Strategist.
public enum UnifiedScheduleOverloadTier: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case balanced
    case tight
    case overloaded
    case critical

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .balanced: return "checkmark.seal.fill"
        case .tight: return "gauge.with.dots.needle.50percent"
        case .overloaded: return "exclamationmark.triangle.fill"
        case .critical: return "flame.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleAiL10n.string("sched_ai.tier.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> UnifiedScheduleOverloadTier {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "balanced", "light", "healthy", "low": return .balanced
        case "tight", "busy", "moderate": return .tight
        case "overloaded", "heavy", "high": return .overloaded
        case "critical", "severe", "urgent": return .critical
        default: return .tight
        }
    }
}

/// Recommended resolution action for a conflicting or bottleneck schedule item.
public enum UnifiedScheduleAiActionKind: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case keep
    case reschedule
    case switchAsync = "switch_async"
    case batchFollowUp = "batch_followup"
    case delegate

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .keep: return "pin.fill"
        case .reschedule: return "calendar.badge.clock"
        case .switchAsync: return "text.bubble.fill"
        case .batchFollowUp: return "tray.full.fill"
        case .delegate: return "person.2.fill"
        }
    }

    public var defaultRescheduleIntent: UnifiedScheduleRescheduleIntent {
        switch self {
        case .keep: return .preMeetingAgendaPing
        case .reschedule: return .proposeNewSlot
        case .switchAsync: return .switchToAsync
        case .batchFollowUp: return .gracefulDelayUpdate
        case .delegate: return .switchToAsync
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleAiL10n.string("sched_ai.action.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> UnifiedScheduleAiActionKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "keep", "protect": return .keep
        case "reschedule", "move", "defer": return .reschedule
        case "switch_async", "async", "cancel_async": return .switchAsync
        case "batch_followup", "batch_follow_up", "batch": return .batchFollowUp
        case "delegate", "reassign": return .delegate
        default:
            if norm.contains("async") { return .switchAsync }
            if norm.contains("batch") || norm.contains("follow") { return .batchFollowUp }
            if norm.contains("deleg") { return .delegate }
            if norm.contains("keep") || norm.contains("protect") { return .keep }
            return .reschedule
        }
    }
}

/// Actionable advice linking back to a specific event in the Unified Schedule Calendar.
public struct UnifiedScheduleAiConflictAdvice: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let eventId: String
    public let eventTitle: String
    public let action: UnifiedScheduleAiActionKind
    public let rationale: String
    public let suggestedWindow: String

    enum CodingKeys: String, CodingKey {
        case id
        case eventId = "event_id"
        case eventTitle = "event_title"
        case action
        case rationale
        case suggestedWindow = "suggested_window"
    }

    public init(
        id: String,
        eventId: String,
        eventTitle: String,
        action: UnifiedScheduleAiActionKind,
        rationale: String,
        suggestedWindow: String = ""
    ) {
        self.id = id
        self.eventId = eventId
        self.eventTitle = eventTitle
        self.action = action
        self.rationale = rationale
        self.suggestedWindow = suggestedWindow
    }
}

/// Protected deep-work focus block recommended by the AI Strategist.
public struct UnifiedScheduleAiFocusBlock: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let timeRange: String
    public let purpose: String
    public let protectedMinutes: Int

    enum CodingKeys: String, CodingKey {
        case id
        case timeRange = "time_range"
        case purpose
        case protectedMinutes = "protected_minutes"
    }

    public init(id: String, timeRange: String, purpose: String, protectedMinutes: Int) {
        self.id = id
        self.timeRange = timeRange
        self.purpose = purpose
        self.protectedMinutes = max(15, protectedMinutes)
    }
}

/// Complete structured strategy returned by `UnifiedScheduleAiEngine` and displayed in the drawer.
public struct UnifiedScheduleAiPlan: Codable, Sendable, Equatable {
    public let overloadTier: UnifiedScheduleOverloadTier
    public let headline: String
    public let summary: String
    public let topPriorities: [String]
    public let conflictAdvices: [UnifiedScheduleAiConflictAdvice]
    public let focusBlocks: [UnifiedScheduleAiFocusBlock]
    public let deadlineAlerts: [String]
    public let targetLanguage: TranslationTargetLanguage
    public let generatedAtTs: Int64
    public var fromCache: Bool
    public var isDemoFallback: Bool
    public var isHeuristicOnly: Bool

    public init(
        overloadTier: UnifiedScheduleOverloadTier,
        headline: String,
        summary: String,
        topPriorities: [String],
        conflictAdvices: [UnifiedScheduleAiConflictAdvice],
        focusBlocks: [UnifiedScheduleAiFocusBlock],
        deadlineAlerts: [String],
        targetLanguage: TranslationTargetLanguage,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        fromCache: Bool = false,
        isDemoFallback: Bool = false,
        isHeuristicOnly: Bool = false
    ) {
        self.overloadTier = overloadTier
        self.headline = headline
        self.summary = summary
        self.topPriorities = topPriorities
        self.conflictAdvices = conflictAdvices
        self.focusBlocks = focusBlocks
        self.deadlineAlerts = deadlineAlerts
        self.targetLanguage = targetLanguage
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
        self.isHeuristicOnly = isHeuristicOnly
    }
}

/// Communication intent inside `UnifiedScheduleAiRescheduleSheetView`.
public enum UnifiedScheduleRescheduleIntent: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case proposeNewSlot = "propose_new_slot"
    case switchToAsync = "switch_to_async"
    case gracefulDelayUpdate = "graceful_delay_update"
    case preMeetingAgendaPing = "pre_meeting_agenda_ping"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .proposeNewSlot: return "calendar.badge.clock"
        case .switchToAsync: return "doc.text.fill"
        case .gracefulDelayUpdate: return "clock.arrow.2.circlepath"
        case .preMeetingAgendaPing: return "list.bullet.clipboard"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleAiL10n.string("sched_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        UnifiedScheduleAiL10n.string("sched_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .proposeNewSlot:
            return "Propose rescheduling the event to one of the selected alternative conflict-free time slots, referencing both local and counterparty timezone labels cleanly so there is zero ambiguity."
        case .switchToAsync:
            return "Suggest converting the live meeting or synchronous commitment into an asynchronous written update / thread review to save both sides calendar time, offering clear next steps."
        case .gracefulDelayUpdate:
            return "Send a proactive, courteous status update acknowledging a schedule shift or delayed follow-up, setting a realistic new commitment time."
        case .preMeetingAgendaPing:
            return "Confirm the upcoming meeting/commitment time, share a crisp 2-3 bullet pre-read agenda, and check if any timing adjustment is needed."
        }
    }
}

/// Cultural tone selector for drafting bilingual reschedule emails.
public enum UnifiedScheduleRescheduleTone: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case warm
    case diplomatic
    case executive
    case concise

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .warm: return "sun.max"
        case .diplomatic: return "hand.raised"
        case .executive: return "briefcase"
        case .concise: return "bolt"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        UnifiedScheduleAiL10n.string("sched_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .warm: return "Warm & Collaborative: appreciative, friendly, relationship-building phrasing."
        case .diplomatic: return "Diplomatic & Tactful: respectful of counterparty constraints while clearly proposing alternatives."
        case .executive: return "Executive & Structured: crisp decision-oriented framing with clear options and next steps."
        case .concise: return "Concise & Direct: 3-5 tight sentences, zero fluff, easy to skim on mobile."
        }
    }
}

/// Curated counterparty timezone options for cross-border reschedule proposals.
public enum UnifiedScheduleCounterpartyTimeZone: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case local = "local"
    case utc = "UTC"
    case americaNY = "America/New_York"
    case americaLA = "America/Los_Angeles"
    case europeLondon = "Europe/London"
    case asiaTokyo = "Asia/Tokyo"
    case asiaShanghai = "Asia/Shanghai"

    public var id: String { rawValue }

    public var timeZone: TimeZone {
        if self == .local { return .current }
        return TimeZone(identifier: rawValue) ?? .current
    }

    public var shortTag: String {
        switch self {
        case .local: return TimeZone.current.abbreviation() ?? "Local"
        case .utc: return "UTC"
        case .americaNY: return "ET"
        case .americaLA: return "PT"
        case .europeLondon: return "UK"
        case .asiaTokyo: return "JST"
        case .asiaShanghai: return "CST"
        }
    }

    public var verificationAliases: [String] {
        switch self {
        case .local:
            let abbr = TimeZone.current.abbreviation() ?? ""
            return abbr.isEmpty ? [] : [abbr]
        case .utc:
            return ["UTC", "GMT+0", "Z"]
        case .americaNY:
            return ["ET", "EST", "EDT", "New York", "美东", "纽约"]
        case .americaLA:
            return ["PT", "PST", "PDT", "Los Angeles", "美西", "洛杉矶"]
        case .europeLondon:
            return ["UK", "GMT", "BST", "London", "伦敦", "英国"]
        case .asiaTokyo:
            return ["JST", "Tokyo", "UTC+9", "UTC+09", "东京", "日本"]
        case .asiaShanghai:
            return ["CST", "Shanghai", "Beijing", "UTC+8", "UTC+08", "北京时间", "上海"]
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .local: return UnifiedScheduleAiL10n.string("sched_ai.tz.local", localeCode: localeCode)
        case .utc: return UnifiedScheduleAiL10n.string("sched_ai.tz.utc", localeCode: localeCode)
        case .americaNY: return UnifiedScheduleAiL10n.string("sched_ai.tz.america_ny", localeCode: localeCode)
        case .americaLA: return UnifiedScheduleAiL10n.string("sched_ai.tz.america_la", localeCode: localeCode)
        case .europeLondon: return UnifiedScheduleAiL10n.string("sched_ai.tz.europe_london", localeCode: localeCode)
        case .asiaTokyo: return UnifiedScheduleAiL10n.string("sched_ai.tz.asia_tokyo", localeCode: localeCode)
        case .asiaShanghai: return UnifiedScheduleAiL10n.string("sched_ai.tz.asia_shanghai", localeCode: localeCode)
        }
    }
}

/// Proposed alternative conflict-free time slot formatted in both local and counterparty timezones.
public struct UnifiedScheduleProposedSlot: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let startDate: Date
    public let endDate: Date
    public let localLabel: String
    public let counterpartyLabel: String
    public var isSelected: Bool

    public init(
        id: String,
        startDate: Date,
        endDate: Date,
        localLabel: String,
        counterpartyLabel: String,
        isSelected: Bool = true
    ) {
        self.id = id
        self.startDate = startDate
        self.endDate = endDate
        self.localLabel = localLabel
        self.counterpartyLabel = counterpartyLabel
        self.isSelected = isSelected
    }
}

/// Deterministic Time & Timezone Fact Guard verification result.
public struct UnifiedScheduleTimeFactCheck: Codable, Sendable, Equatable, Hashable {
    public let verifiedTokens: [String]
    public let missingTokens: [String]
    public let isAllPreserved: Bool

    public init(verifiedTokens: [String], missingTokens: [String], isAllPreserved: Bool? = nil) {
        self.verifiedTokens = verifiedTokens
        self.missingTokens = missingTokens
        self.isAllPreserved = isAllPreserved ?? missingTokens.isEmpty
    }
}

/// Generated cross-language reschedule/follow-up email draft with back-translation & fact guard.
public struct UnifiedScheduleRescheduleDraft: Codable, Sendable, Equatable {
    public var recipientEmail: String
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var backTranslationSubject: String
    public let targetLanguage: TranslationTargetLanguage
    public let intent: UnifiedScheduleRescheduleIntent
    public let tone: UnifiedScheduleRescheduleTone
    public var factCheck: UnifiedScheduleTimeFactCheck
    public let glossaryAppliedCount: Int
    public let isDemoFallback: Bool
    public let generatedAtTs: Int64

    public init(
        recipientEmail: String,
        subject: String,
        body: String,
        backTranslation: String,
        backTranslationSubject: String = "",
        targetLanguage: TranslationTargetLanguage,
        intent: UnifiedScheduleRescheduleIntent,
        tone: UnifiedScheduleRescheduleTone,
        factCheck: UnifiedScheduleTimeFactCheck,
        glossaryAppliedCount: Int = 0,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.recipientEmail = recipientEmail
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.backTranslationSubject = backTranslationSubject
        self.targetLanguage = targetLanguage
        self.intent = intent
        self.tone = tone
        self.factCheck = factCheck
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// SQLite KV cache envelope with creation timestamp for 12-hour TTL invalidation.
public struct UnifiedScheduleAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let plan: UnifiedScheduleAiPlan

    public init(cachedAtTs: Int64, plan: UnifiedScheduleAiPlan) {
        self.cachedAtTs = cachedAtTs
        self.plan = plan
    }
}

extension UnifiedScheduleEvent {
    /// Whether this schedule item benefits from cross-language reschedule / time-proposal drafting.
    public var supportsAiReschedule: Bool {
        switch kind {
        case .meeting, .followUpDue, .snoozeWake:
            return true
        case .scheduledSend, .recurringSend:
            return isConflict || isOverdue
        }
    }
}
