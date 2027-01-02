import Foundation
import PlumeModels

// MARK: - Ghosting Risk & Stall Diagnosis Enums

/// Ghosting risk tier for an unanswered sent email thread.
public enum SentGhostingRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case low
    case medium
    case high
    case critical

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .critical: 0
        case .high: 1
        case .medium: 2
        case .low: 3
        }
    }

    public var systemImage: String {
        switch self {
        case .critical: "flame.fill"
        case .high: "exclamationmark.triangle.fill"
        case .medium: "clock.badge.exclamationmark"
        case .low: "checkmark.seal"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SentReplyAiStrategistL10n.string("sent_ai.risk.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> SentGhostingRiskLevel {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "critical", "p0", "urgent":
            return .critical
        case "high", "p1":
            return .high
        case "medium", "moderate", "p2":
            return .medium
        case "low", "p3":
            return .low
        default:
            return .medium
        }
    }
}

/// Primary root cause hypothesis for why a sent message has not yet received a reply.
public enum SentStallCause: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case buriedCta = "buried_cta"
    case decisionBottleneck = "decision_bottleneck"
    case languageFriction = "language_friction"
    case timingSlip = "timing_slip"
    case missingContext = "missing_context"
    case stakeholderAlignment = "stakeholder_alignment"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .buriedCta: "scope"
        case .decisionBottleneck: "checklist.unchecked"
        case .languageFriction: "globe"
        case .timingSlip: "calendar.badge.clock"
        case .missingContext: "doc.questionmark"
        case .stakeholderAlignment: "person.2.wave.2"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SentReplyAiStrategistL10n.string("sent_ai.cause.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> SentStallCause? {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
            .lowercased()
        switch norm {
        case "buried_cta", "missing_cta", "unclear_cta", "buriedcta":
            return .buriedCta
        case "decision_bottleneck", "decision", "overload", "decisionbottleneck":
            return .decisionBottleneck
        case "language_friction", "language", "cross_language", "languagefriction":
            return .languageFriction
        case "timing_slip", "timing", "weekend_slip", "timingslip":
            return .timingSlip
        case "missing_context", "context", "missingcontext":
            return .missingContext
        case "stakeholder_alignment", "stakeholder", "procurement", "stakeholderalignment":
            return .stakeholderAlignment
        default:
            return nil
        }
    }
}

/// Three high-conversion re-engagement follow-up strategies.
public enum SentFollowUpAngle: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case gentleValueAdd = "gentle_value_add"
    case executiveYesNo = "executive_yes_no"
    case gracefulCloseLoop = "graceful_close_loop"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .gentleValueAdd: "sparkles"
        case .executiveYesNo: "checkmark.rectangle.stack"
        case .gracefulCloseLoop: "door.left.hand.open"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SentReplyAiStrategistL10n.string("sent_ai.angle.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SentReplyAiStrategistL10n.string("sent_ai.angle.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .gentleValueAdd:
            "Warm value-add follow-up: recap the core ask in 1 crisp sentence and offer a concrete next step or helpful clarification without sounding impatient."
        case .executiveYesNo:
            "10-second executive binary decision: compress the open question into a clean A/B or Yes/No reply option so a busy stakeholder can respond from mobile in seconds."
        case .gracefulCloseLoop:
            "Graceful close-the-loop check-in: politely give permission to pause or hand off if priorities shifted, preserving long-term goodwill while surfacing hidden blockers."
        }
    }

    public static func parse(_ raw: String?) -> SentFollowUpAngle? {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
            .lowercased()
        switch norm {
        case "gentle_value_add", "gentlevalueadd", "value_add", "gentle":
            return .gentleValueAdd
        case "executive_yes_no", "executiveyesno", "yes_no", "binary", "executive":
            return .executiveYesNo
        case "graceful_close_loop", "gracefulcloseloop", "close_loop", "breakup", "close":
            return .gracefulCloseLoop
        default:
            return nil
        }
    }
}

/// Register / tone calibration for cross-language re-engagement drafts.
public enum SentReplyToneOption: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case formal
    case natural
    case concise

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .formal: "briefcase"
        case .natural: "bubble.left.and.text.bubble.right"
        case .concise: "bolt"
        }
    }

    public var aiTranslationTone: String {
        switch self {
        case .formal: "formal"
        case .natural: "natural"
        case .concise: "formal"
        }
    }

    public var promptDescription: String {
        switch self {
        case .formal: "formal, respectful business register with culturally appropriate honorifics and cushion phrasing"
        case .natural: "warm, approachable, confident professional tone"
        case .concise: "crisp executive brevity — under 90 words, zero fluff, clear scannable ask"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SentReplyAiStrategistL10n.string("sent_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Target language selection with an automatic recipient-language matching option.
public enum SentReplyTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto = "auto"
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var shortBadge: String {
        switch self {
        case .auto: "AUTO"
        case .en: "EN"
        case .zhHans: "中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .auto: "Auto"
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .fr: .fr
        case .de: .de
        case .es: .es
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        if self == .auto {
            return SentReplyAiStrategistL10n.string("sent_ai.lang.auto", localeCode: localeCode)
        }
        return nativeName
    }

    public static func from(code: String?) -> SentReplyTargetLanguage {
        let norm = (code ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm.isEmpty || norm == "auto" || norm == "inherit" {
            return .auto
        }
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") || norm.contains("chinese") {
            return .zhHans
        }
        if norm == "ja" || norm.hasPrefix("ja-") || norm == "jp" || norm.contains("japanese") {
            return .ja
        }
        if norm == "ko" || norm.hasPrefix("ko-") || norm == "kr" || norm.contains("korean") {
            return .ko
        }
        if norm == "fr" || norm.hasPrefix("fr-") || norm.contains("french") {
            return .fr
        }
        if norm == "de" || norm.hasPrefix("de-") || norm.contains("german") {
            return .de
        }
        if norm == "es" || norm.hasPrefix("es-") || norm.contains("spanish") {
            return .es
        }
        if norm == "en" || norm.hasPrefix("en-") || norm.contains("english") {
            return .en
        }
        return .auto
    }
}

// MARK: - Structural Signal & Assessment Models

public struct SentStructuralSignal: Codable, Sendable, Equatable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable, Hashable {
        case overdueWait = "overdue_wait"
        case buriedOrMissingCta = "buried_or_missing_cta"
        case multiQuestionOverload = "multi_question_overload"
        case coldExternalOutreach = "cold_external_outreach"
        case weekendSendSlip = "weekend_send_slip"
        case crossLanguageFriction = "cross_language_friction"
    }

    public var id: String { kind.rawValue }
    public let kind: Kind
    public let label: String
    public let severityWeight: Int

    public init(kind: Kind, label: String, severityWeight: Int) {
        self.kind = kind
        self.label = label
        self.severityWeight = severityWeight
    }
}

public struct SentReplyRiskAssessment: Codable, Sendable, Equatable, Identifiable {
    public var id: String { messageId }
    public let messageId: String
    public let recipientAddress: String
    public let recipientDisplayName: String
    public let subject: String
    public let hoursWaiting: Int
    public let riskLevel: SentGhostingRiskLevel
    public let riskScore: Int
    public let stallCause: SentStallCause
    public let detectedLanguageCode: String
    public let preferredHintLanguageCode: String?
    public let structuralSignals: [SentStructuralSignal]
    public let bilingualExplanation: String
    public let recommendedWindow: String
    public let recommendedAngle: SentFollowUpAngle
    public let usedLiveAi: Bool
    public let isDemo: Bool

    public init(
        messageId: String,
        recipientAddress: String,
        recipientDisplayName: String,
        subject: String,
        hoursWaiting: Int,
        riskLevel: SentGhostingRiskLevel,
        riskScore: Int,
        stallCause: SentStallCause,
        detectedLanguageCode: String,
        preferredHintLanguageCode: String? = nil,
        structuralSignals: [SentStructuralSignal],
        bilingualExplanation: String,
        recommendedWindow: String,
        recommendedAngle: SentFollowUpAngle,
        usedLiveAi: Bool,
        isDemo: Bool
    ) {
        self.messageId = messageId
        self.recipientAddress = recipientAddress
        self.recipientDisplayName = recipientDisplayName
        self.subject = subject
        self.hoursWaiting = hoursWaiting
        self.riskLevel = riskLevel
        self.riskScore = riskScore
        self.stallCause = stallCause
        self.detectedLanguageCode = detectedLanguageCode
        self.preferredHintLanguageCode = preferredHintLanguageCode
        self.structuralSignals = structuralSignals
        self.bilingualExplanation = bilingualExplanation
        self.recommendedWindow = recommendedWindow
        self.recommendedAngle = recommendedAngle
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
    }
}

public struct SentReplyPortfolioReport: Codable, Sendable, Equatable {
    public let generatedAtTs: Int64
    public let totalUnanswered: Int
    public let highOrCriticalCount: Int
    public let detectedLanguages: [String]
    public let headline: String
    public let assessments: [SentReplyRiskAssessment]
    public let usedLiveAi: Bool
    public var fromCache: Bool
    public let isDemo: Bool
    public let glossaryAppliedCount: Int

    public init(
        generatedAtTs: Int64,
        totalUnanswered: Int,
        highOrCriticalCount: Int,
        detectedLanguages: [String],
        headline: String,
        assessments: [SentReplyRiskAssessment],
        usedLiveAi: Bool,
        fromCache: Bool = false,
        isDemo: Bool,
        glossaryAppliedCount: Int = 0
    ) {
        self.generatedAtTs = generatedAtTs
        self.totalUnanswered = totalUnanswered
        self.highOrCriticalCount = highOrCriticalCount
        self.detectedLanguages = detectedLanguages
        self.headline = headline
        self.assessments = assessments
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.glossaryAppliedCount = glossaryAppliedCount
    }
}

// MARK: - Fact Guard & Bilingual Nudge Result

public struct SentFactGuardToken: Codable, Sendable, Equatable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable, Hashable {
        case amount
        case date
        case identifier
        case percentage
        case glossaryTerm = "glossary_term"

        public func localizedTitle(localeCode: String) -> String {
            SentReplyAiStrategistL10n.string("sent_ai.fact_kind.\(rawValue)", localeCode: localeCode)
        }
    }

    public var id: String { "\(kind.rawValue):\(value)" }
    public let kind: Kind
    public let value: String
    public let preserved: Bool

    public init(kind: Kind, value: String, preserved: Bool) {
        self.kind = kind
        self.value = value
        self.preserved = preserved
    }
}

public struct SentFactGuardReport: Codable, Sendable, Equatable {
    public let totalChecked: Int
    public let missingTokens: [SentFactGuardToken]
    public let preservedTokens: [SentFactGuardToken]
    public let isClean: Bool
    public let summaryText: String

    public static let cleanEmpty = SentFactGuardReport(
        totalChecked: 0,
        missingTokens: [],
        preservedTokens: [],
        isClean: true,
        summaryText: ""
    )

    public init(
        totalChecked: Int,
        missingTokens: [SentFactGuardToken],
        preservedTokens: [SentFactGuardToken],
        isClean: Bool,
        summaryText: String
    ) {
        self.totalChecked = totalChecked
        self.missingTokens = missingTokens
        self.preservedTokens = preservedTokens
        self.isClean = isClean
        self.summaryText = summaryText
    }
}

public struct SentBilingualNudgeResult: Codable, Sendable, Equatable {
    public let messageId: String
    public let angle: SentFollowUpAngle
    public let tone: SentReplyToneOption
    public let detectedRecipientLanguage: String
    public let resolvedTargetLanguage: TranslationTargetLanguage
    public let targetSubject: String
    public let targetBody: String
    public let backTranslationSubject: String
    public let backTranslationBody: String
    public let culturalEtiquetteNote: String
    public let recommendedSendWindow: String
    public let factGuard: SentFactGuardReport
    public let glossaryAppliedCount: Int
    public let usedLiveAi: Bool
    public var fromCache: Bool
    public let isDemo: Bool
    public let latencyMs: Int

    public init(
        messageId: String,
        angle: SentFollowUpAngle,
        tone: SentReplyToneOption,
        detectedRecipientLanguage: String,
        resolvedTargetLanguage: TranslationTargetLanguage,
        targetSubject: String,
        targetBody: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        culturalEtiquetteNote: String,
        recommendedSendWindow: String,
        factGuard: SentFactGuardReport,
        glossaryAppliedCount: Int,
        usedLiveAi: Bool,
        fromCache: Bool = false,
        isDemo: Bool,
        latencyMs: Int
    ) {
        self.messageId = messageId
        self.angle = angle
        self.tone = tone
        self.detectedRecipientLanguage = detectedRecipientLanguage
        self.resolvedTargetLanguage = resolvedTargetLanguage
        self.targetSubject = targetSubject
        self.targetBody = targetBody
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.culturalEtiquetteNote = culturalEtiquetteNote
        self.recommendedSendWindow = recommendedSendWindow
        self.factGuard = factGuard
        self.glossaryAppliedCount = glossaryAppliedCount
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.latencyMs = latencyMs
    }
}

/// Versioned SQLite KV cache envelope with 6-hour TTL support.
public struct SentReplyAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public static var currentSchemaVersion: Int { 1 }
    public static var defaultTtlSeconds: Int64 { 21_600 }

    public let schemaVersion: Int
    public let cachedAtTs: Int64
    public let ttlSeconds: Int64
    public let payload: Payload

    public init(
        schemaVersion: Int = SentReplyAiCacheEnvelope.currentSchemaVersion,
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = SentReplyAiCacheEnvelope.defaultTtlSeconds,
        payload: Payload
    ) {
        self.schemaVersion = schemaVersion
        self.cachedAtTs = cachedAtTs
        self.ttlSeconds = ttlSeconds
        self.payload = payload
    }

    public func isExpired(now: Date = Date()) -> Bool {
        let nowTs = Int64(now.timeIntervalSince1970)
        return nowTs - cachedAtTs > ttlSeconds
    }
}
