import Foundation
import PlumeModels

/// Quick preset scenarios supported by the AI Recurring Email Strategist.
public enum RecurringAiScenario: String, Codable, Hashable, CaseIterable, Identifiable, Sendable {
    case weeklyExecStatus = "weekly_exec_status"
    case monthlyBillingReminder = "monthly_billing_reminder"
    case biweeklyPartnerUpdate = "biweekly_partner_update"
    case sprintStandupPrompt = "sprint_standup_prompt"
    case quarterlyRenewalCheck = "quarterly_renewal_check"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .weeklyExecStatus: return "chart.bar.doc.horizontal"
        case .monthlyBillingReminder: return "doc.text.magnifyingglass"
        case .biweeklyPartnerUpdate: return "person.2.wave.2"
        case .sprintStandupPrompt: return "bolt.horizontal.circle"
        case .quarterlyRenewalCheck: return "arrow.triangle.2.circlepath.circle"
        }
    }

    public var defaultCadence: RecurrenceCadence {
        switch self {
        case .weeklyExecStatus: return .weekly
        case .monthlyBillingReminder: return .monthly
        case .biweeklyPartnerUpdate: return .biweekly
        case .sprintStandupPrompt: return .weekdays
        case .quarterlyRenewalCheck: return .monthly
        }
    }

    public var defaultHour: Int {
        switch self {
        case .weeklyExecStatus: return 9
        case .monthlyBillingReminder: return 10
        case .biweeklyPartnerUpdate: return 9
        case .sprintStandupPrompt: return 9
        case .quarterlyRenewalCheck: return 10
        }
    }

    public var defaultMinute: Int {
        switch self {
        case .weeklyExecStatus: return 0
        case .monthlyBillingReminder: return 0
        case .biweeklyPartnerUpdate: return 30
        case .sprintStandupPrompt: return 15
        case .quarterlyRenewalCheck: return 30
        }
    }

    public var defaultWeekday: Int? {
        switch self {
        case .weeklyExecStatus: return 1
        case .biweeklyPartnerUpdate: return 3
        case .sprintStandupPrompt: return 1
        case .monthlyBillingReminder, .quarterlyRenewalCheck: return nil
        }
    }

    public var defaultDayOfMonth: Int? {
        switch self {
        case .monthlyBillingReminder: return 25
        case .quarterlyRenewalCheck: return 1
        case .weeklyExecStatus, .biweeklyPartnerUpdate, .sprintStandupPrompt: return nil
        }
    }

    public var promptDirective: String {
        switch self {
        case .weeklyExecStatus:
            return "Weekly executive status digest summarizing wins, blockers, KPI deltas, and next-week focus."
        case .monthlyBillingReminder:
            return "Monthly billing, invoice reconciliation, or KPI check-in reminder with clear due dates and contact info."
        case .biweeklyPartnerUpdate:
            return "Biweekly external partner or customer alignment update covering milestones, upcoming deliverables, and open asks."
        case .sprintStandupPrompt:
            return "Recurring engineering/product sprint standup prompt asking for yesterday's progress, today's plan, and blockers."
        case .quarterlyRenewalCheck:
            return "Quarterly renewal and account health check-in highlighting SLA metrics, usage value, and renewal timing."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RecurringAiStrategistL10n.string("rec_ai.scenario.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        RecurringAiStrategistL10n.string("rec_ai.scenario.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Editorial tone presets for recurring blueprints and multilingual localization.
public enum RecurringAiTone: String, Codable, Hashable, CaseIterable, Identifiable, Sendable {
    case executive
    case warm
    case concise
    case formal

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: return "briefcase"
        case .warm: return "hand.wave"
        case .concise: return "text.alignleft"
        case .formal: return "building.columns"
        }
    }

    public var promptDirective: String {
        switch self {
        case .executive: return "Crisp, decision-oriented executive register with scannable bullet points."
        case .warm: return "Friendly, collaborative, and appreciative tone without losing clarity."
        case .concise: return "Ultra-brief, high-signal phrasing with minimal filler."
        case .formal: return "Polite, structured business-formal register suitable for finance, legal, or external stakeholders."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RecurringAiStrategistL10n.string("rec_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Severity level for cadence fatigue & deliverability warnings.
public enum RecurringAiWarningSeverity: String, Codable, Hashable, Sendable {
    case caution
    case info
}

/// A deterministic or AI-surfaced cadence fatigue / deliverability alert.
public struct RecurringAiFatigueWarning: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let severity: RecurringAiWarningSeverity
    public let title: String
    public let detail: String

    public init(id: String, severity: RecurringAiWarningSeverity, title: String, detail: String) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
    }
}

/// Recommended cadence parameters and rationale produced by the Strategist.
public struct RecurringAiCadenceAdvice: Codable, Hashable, Sendable {
    public var cadence: RecurrenceCadence
    public var hour: Int
    public var minute: Int
    public var weekday: Int?
    public var dayOfMonth: Int?
    public var rationale: String

    public init(
        cadence: RecurrenceCadence,
        hour: Int,
        minute: Int,
        weekday: Int? = nil,
        dayOfMonth: Int? = nil,
        rationale: String
    ) {
        self.cadence = cadence
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
        self.weekday = weekday.map { min(max($0, 1), 7) }
        self.dayOfMonth = dayOfMonth.map { min(max($0, 1), 31) }
        self.rationale = rationale
    }

    public var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }

    public func summaryLabel(localeCode: String) -> String {
        let base = cadence.localizedTitle(localeCode: localeCode)
        switch cadence {
        case .daily, .weekdays, .lastDayOfMonth:
            return "\(base) · \(formattedTime)"
        case .weekly, .biweekly:
            let wd = min(max(weekday ?? 1, 1), 7)
            let wdText = RecurringEmailL10n.string("rec.weekday.\(wd)", localeCode: localeCode)
            return "\(base) (\(wdText)) · \(formattedTime)"
        case .monthly:
            let dom = min(max(dayOfMonth ?? 1, 1), 31)
            return "\(base) \(dom) · \(formattedTime)"
        }
    }
}

/// Complete AI Strategist recurring email blueprint ready for one-click application.
public struct RecurringAiBlueprint: Codable, Hashable, Sendable {
    public var title: String
    public var subject: String
    public var textBody: String
    public var cadenceAdvice: RecurringAiCadenceAdvice
    public var warnings: [RecurringAiFatigueWarning]
    public var detectedPlaceholders: [String]
    public var targetLanguage: TranslationTargetLanguage
    public var tone: RecurringAiTone
    public var isFromCache: Bool
    public var isDemoFallback: Bool
    public var generatedAtTs: Int64

    public init(
        title: String,
        subject: String,
        textBody: String,
        cadenceAdvice: RecurringAiCadenceAdvice,
        warnings: [RecurringAiFatigueWarning],
        detectedPlaceholders: [String],
        targetLanguage: TranslationTargetLanguage,
        tone: RecurringAiTone,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.title = title
        self.subject = subject
        self.textBody = textBody
        self.cadenceAdvice = cadenceAdvice
        self.warnings = warnings
        self.detectedPlaceholders = detectedPlaceholders
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Deterministic verification report ensuring `{{tokens}}` and key facts survived localization.
public struct RecurringAiTokenGuardResult: Codable, Hashable, Sendable {
    public var expectedTokens: [String]
    public var preservedTokens: [String]
    public var missingTokens: [String]
    public var expectedFacts: [String]
    public var missingFacts: [String]

    public var isFullyPreserved: Bool {
        missingTokens.isEmpty && missingFacts.isEmpty
    }

    public init(
        expectedTokens: [String],
        preservedTokens: [String],
        missingTokens: [String],
        expectedFacts: [String],
        missingFacts: [String]
    ) {
        self.expectedTokens = expectedTokens
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.expectedFacts = expectedFacts
        self.missingFacts = missingFacts
    }
}

/// Localized variant produced by the Multilingual Cadence Studio with back-translation & Guard status.
public struct RecurringAiLocalizedVariant: Codable, Hashable, Sendable {
    public var targetLanguage: TranslationTargetLanguage
    public var tone: RecurringAiTone
    public var localizedTitle: String
    public var localizedSubject: String
    public var localizedBody: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var culturalNote: String
    public var guardResult: RecurringAiTokenGuardResult
    public var isFromCache: Bool
    public var isDemoFallback: Bool
    public var generatedAtTs: Int64

    public init(
        targetLanguage: TranslationTargetLanguage,
        tone: RecurringAiTone,
        localizedTitle: String,
        localizedSubject: String,
        localizedBody: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        culturalNote: String,
        guardResult: RecurringAiTokenGuardResult,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.localizedTitle = localizedTitle
        self.localizedSubject = localizedSubject
        self.localizedBody = localizedBody
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.culturalNote = culturalNote
        self.guardResult = guardResult
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Instant 1-click Undo snapshot capturing pre-AI schedule fields.
public struct RecurringAiUndoSnapshot: Equatable, Hashable, Sendable {
    public let title: String
    public let subject: String
    public let textBody: String
    public let cadence: RecurrenceCadence
    public let hour: Int
    public let minute: Int
    public let weekday: Int?
    public let dayOfMonth: Int?
    public let capturedAtTs: Int64

    public init(from schedule: RecurringSchedule, capturedAtTs: Int64 = Int64(Date().timeIntervalSince1970)) {
        self.title = schedule.title
        self.subject = schedule.subject
        self.textBody = schedule.textBody
        self.cadence = schedule.cadence
        self.hour = schedule.hour
        self.minute = schedule.minute
        self.weekday = schedule.weekday
        self.dayOfMonth = schedule.dayOfMonth
        self.capturedAtTs = capturedAtTs
    }

    public func apply(to schedule: inout RecurringSchedule) {
        schedule.title = title
        schedule.subject = subject
        schedule.textBody = textBody
        schedule.cadence = cadence
        schedule.hour = hour
        schedule.minute = minute
        schedule.weekday = weekday
        schedule.dayOfMonth = dayOfMonth
    }
}

/// Versioned SQLite KV cache envelope with 7-day TTL support.
public struct RecurringAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public let version: Int
    public let cachedAtTs: Int64
    public let payload: Payload

    public init(version: Int = 1, cachedAtTs: Int64, payload: Payload) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
