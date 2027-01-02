import Foundation
import PlumeModels

// MARK: - Pre-Flight Verdict & Risk Findings

public enum ScheduledPreflightVerdict: String, Codable, Sendable, CaseIterable, Identifiable {
    case ready = "ready"
    case timingCaution = "timing_caution"
    case reviewBeforeSend = "review_before_send"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .ready: "checkmark.seal.fill"
        case .timingCaution: "clock.badge.exclamationmark.fill"
        case .reviewBeforeSend: "exclamationmark.triangle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ScheduledOutboxAiL10n.string("sched_outbox_ai.verdict.\(rawValue)", localeCode: localeCode)
    }
}

public enum ScheduledRiskKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case offHoursTimezone = "off_hours_timezone"
    case weekendDelivery = "weekend_delivery"
    case relativeDateDrift = "relative_date_drift"
    case missingAttachmentCue = "missing_attachment_cue"
    case crossLanguageToneCheck = "cross_language_tone_check"
    case failedDeliveryRecovery = "failed_delivery_recovery"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .offHoursTimezone: "moon.zzz.fill"
        case .weekendDelivery: "calendar.badge.exclamationmark"
        case .relativeDateDrift: "clock.arrow.2.circlepath"
        case .missingAttachmentCue: "paperclip.badge.ellipsis"
        case .crossLanguageToneCheck: "globe.badge.chevron.backward"
        case .failedDeliveryRecovery: "exclamationmark.arrow.triangle.2.circlepath"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ScheduledOutboxAiL10n.string("sched_outbox_ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

public enum ScheduledRiskSeverity: String, Codable, Sendable, Equatable {
    case danger
    case warning
    case info
}

public struct ScheduledRiskFinding: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let kind: ScheduledRiskKind
    public let severity: ScheduledRiskSeverity
    public let title: String
    public let detail: String
    public let evidenceSnippet: String?

    public init(
        id: String,
        kind: ScheduledRiskKind,
        severity: ScheduledRiskSeverity,
        title: String,
        detail: String,
        evidenceSnippet: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.severity = severity
        self.title = title
        self.detail = detail
        self.evidenceSnippet = evidenceSnippet
    }
}

// MARK: - Cross-Timezone Dispatch Strategy

public struct ScheduledTimingRecommendation: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let sendAtDate: Date
    public let senderLocalLabel: String
    public let recipientLocalLabel: String
    public let recipientTimeZoneId: String
    public let label: String
    public let rationale: String
    public let isRecommended: Bool

    public init(
        id: String,
        sendAtDate: Date,
        senderLocalLabel: String,
        recipientLocalLabel: String,
        recipientTimeZoneId: String,
        label: String,
        rationale: String,
        isRecommended: Bool = false
    ) {
        self.id = id
        self.sendAtDate = sendAtDate
        self.senderLocalLabel = senderLocalLabel
        self.recipientLocalLabel = recipientLocalLabel
        self.recipientTimeZoneId = recipientTimeZoneId
        self.label = label
        self.rationale = rationale
        self.isRecommended = isRecommended
    }
}

// MARK: - Last-Mile AI Rewrite Goals

public enum ScheduledRewriteGoal: String, Codable, Sendable, CaseIterable, Identifiable {
    case executiveConcise = "executive_concise"
    case warmDiplomatic = "warm_diplomatic"
    case formalClient = "formal_client"
    case fixDateAndClarity = "fix_date_and_clarity"
    case localizeRecipientLanguage = "localize_recipient_language"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveConcise: "bolt.fill"
        case .warmDiplomatic: "heart.text.square"
        case .formalClient: "briefcase.fill"
        case .fixDateAndClarity: "calendar.badge.checkmark"
        case .localizeRecipientLanguage: "character.book.closed"
        }
    }

    public var composePolishStyle: ComposePolishStyle {
        switch self {
        case .executiveConcise: .concise
        case .warmDiplomatic: .polite
        case .formalClient: .professional
        case .fixDateAndClarity, .localizeRecipientLanguage: .clarity
        }
    }

    public var translationTone: TranslationTone {
        switch self {
        case .executiveConcise: .natural
        case .warmDiplomatic: .natural
        case .formalClient: .formal
        case .fixDateAndClarity: .literal
        case .localizeRecipientLanguage: .formal
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ScheduledOutboxAiL10n.string("sched_outbox_ai.goal.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ScheduledOutboxAiL10n.string("sched_outbox_ai.goal.\(rawValue).desc", localeCode: localeCode)
    }
}

// MARK: - Queued Payload Snapshot & Pre-Flight Report

public struct ScheduledOutboxPayloadSnapshot: Codable, Sendable, Equatable {
    public let outboxId: String
    public let accountId: String
    public let to: [EmailAddress]
    public let cc: [EmailAddress]
    public let bcc: [EmailAddress]
    public let subject: String
    public let textBody: String
    public let inReplyTo: String?
    public let references: [String]
    public let attachmentNames: [String]
    public let draftUid: UInt32?
    public let sendAtTs: Int64?
    public let createdAtTs: Int64
    public let isDemoFixture: Bool

    public init(
        outboxId: String,
        accountId: String,
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String,
        textBody: String,
        inReplyTo: String? = nil,
        references: [String] = [],
        attachmentNames: [String] = [],
        draftUid: UInt32? = nil,
        sendAtTs: Int64? = nil,
        createdAtTs: Int64,
        isDemoFixture: Bool = false
    ) {
        self.outboxId = outboxId
        self.accountId = accountId
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.textBody = textBody
        self.inReplyTo = inReplyTo
        self.references = references
        self.attachmentNames = attachmentNames
        self.draftUid = draftUid
        self.sendAtTs = sendAtTs
        self.createdAtTs = createdAtTs
        self.isDemoFixture = isDemoFixture
    }

    public var primaryRecipientAddress: String {
        to.first?.address ?? cc.first?.address ?? ""
    }
}

public struct ScheduledPreflightReport: Codable, Sendable, Equatable {
    public let outboxId: String
    public let verdict: ScheduledPreflightVerdict
    public let detectedLanguage: TranslationTargetLanguage
    public let preferredRecipientLanguage: TranslationTargetLanguage?
    public let inferredRecipientTimeZoneId: String
    public let inferredRecipientRegionLabel: String
    public let senderScheduledLabel: String
    public let recipientScheduledLabel: String
    public let findings: [ScheduledRiskFinding]
    public let timingRecommendations: [ScheduledTimingRecommendation]
    public let isDemoFixture: Bool

    public init(
        outboxId: String,
        verdict: ScheduledPreflightVerdict,
        detectedLanguage: TranslationTargetLanguage,
        preferredRecipientLanguage: TranslationTargetLanguage?,
        inferredRecipientTimeZoneId: String,
        inferredRecipientRegionLabel: String,
        senderScheduledLabel: String,
        recipientScheduledLabel: String,
        findings: [ScheduledRiskFinding],
        timingRecommendations: [ScheduledTimingRecommendation],
        isDemoFixture: Bool
    ) {
        self.outboxId = outboxId
        self.verdict = verdict
        self.detectedLanguage = detectedLanguage
        self.preferredRecipientLanguage = preferredRecipientLanguage
        self.inferredRecipientTimeZoneId = inferredRecipientTimeZoneId
        self.inferredRecipientRegionLabel = inferredRecipientRegionLabel
        self.senderScheduledLabel = senderScheduledLabel
        self.recipientScheduledLabel = recipientScheduledLabel
        self.findings = findings
        self.timingRecommendations = timingRecommendations
        self.isDemoFixture = isDemoFixture
    }
}

// MARK: - Fact Guard & Rewrite Result

public struct ScheduledFactGuardItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let category: String
    public let token: String
    public let preservedInRewrite: Bool
    public let preservedInBackTranslation: Bool

    public init(
        id: String,
        category: String,
        token: String,
        preservedInRewrite: Bool,
        preservedInBackTranslation: Bool
    ) {
        self.id = id
        self.category = category
        self.token = token
        self.preservedInRewrite = preservedInRewrite
        self.preservedInBackTranslation = preservedInBackTranslation
    }
}

public struct ScheduledFactGuardReport: Codable, Sendable, Equatable {
    public let items: [ScheduledFactGuardItem]
    public let glossaryMatchedCount: Int

    public init(items: [ScheduledFactGuardItem], glossaryMatchedCount: Int) {
        self.items = items
        self.glossaryMatchedCount = glossaryMatchedCount
    }

    public var allPreserved: Bool {
        items.allSatisfy(\.preservedInRewrite)
    }

    public var missingCount: Int {
        items.filter { !$0.preservedInRewrite }.count
    }

    public static let empty = ScheduledFactGuardReport(items: [], glossaryMatchedCount: 0)
}

public struct ScheduledRewriteResult: Codable, Sendable, Equatable {
    public let goal: ScheduledRewriteGoal
    public let targetLanguage: TranslationTargetLanguage
    public let revisedSubject: String
    public let revisedBody: String
    public let backTranslationLanguage: TranslationTargetLanguage
    public let backTranslatedSubject: String
    public let backTranslatedBody: String
    public let culturalNote: String
    public let factGuard: ScheduledFactGuardReport
    public let isFromCache: Bool
    public let isDemoFallback: Bool

    public init(
        goal: ScheduledRewriteGoal,
        targetLanguage: TranslationTargetLanguage,
        revisedSubject: String,
        revisedBody: String,
        backTranslationLanguage: TranslationTargetLanguage,
        backTranslatedSubject: String,
        backTranslatedBody: String,
        culturalNote: String,
        factGuard: ScheduledFactGuardReport,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.goal = goal
        self.targetLanguage = targetLanguage
        self.revisedSubject = revisedSubject
        self.revisedBody = revisedBody
        self.backTranslationLanguage = backTranslationLanguage
        self.backTranslatedSubject = backTranslatedSubject
        self.backTranslatedBody = backTranslatedBody
        self.culturalNote = culturalNote
        self.factGuard = factGuard
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
    }
}

// MARK: - SQLite KV Cache Envelope

public struct ScheduledOutboxAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let goalRaw: String
    public let targetLanguageCode: String
    public let backTranslationLanguageCode: String
    public let revisedSubject: String
    public let revisedBody: String
    public let backTranslatedSubject: String
    public let backTranslatedBody: String
    public let culturalNote: String

    public init(
        cachedAtTs: Int64,
        goalRaw: String,
        targetLanguageCode: String,
        backTranslationLanguageCode: String,
        revisedSubject: String,
        revisedBody: String,
        backTranslatedSubject: String,
        backTranslatedBody: String,
        culturalNote: String
    ) {
        self.cachedAtTs = cachedAtTs
        self.goalRaw = goalRaw
        self.targetLanguageCode = targetLanguageCode
        self.backTranslationLanguageCode = backTranslationLanguageCode
        self.revisedSubject = revisedSubject
        self.revisedBody = revisedBody
        self.backTranslatedSubject = backTranslatedSubject
        self.backTranslatedBody = backTranslatedBody
        self.culturalNote = culturalNote
    }
}
