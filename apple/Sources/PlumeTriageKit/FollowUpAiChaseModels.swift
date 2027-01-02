import Foundation
import PlumeModels

/// Outreach strategy for AI-powered cross-language follow-up drafting.
public enum FollowUpChaseStrategy: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case gentleCheckIn = "gentle_check_in"
    case valueAddPing = "value_add_ping"
    case decisionOptions = "decision_options"
    case deadlineReminder = "deadline_reminder"
    case gracefulClose = "graceful_close"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .gentleCheckIn: "hand.wave"
        case .valueAddPing: "sparkles.rectangle.stack"
        case .decisionOptions: "checklist"
        case .deadlineReminder: "calendar.badge.clock"
        case .gracefulClose: "door.left.hand.open"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FollowUpAiChaseL10n.string("chase.strategy.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        FollowUpAiChaseL10n.string("chase.strategy.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .gentleCheckIn:
            "Warm, low-pressure check-in acknowledging the recipient's schedule and offering to clarify any open detail."
        case .valueAddPing:
            "Proactive follow-up offering a helpful summary, next step, or missing context to unblock the recipient without sounding pushy."
        case .decisionOptions:
            "Present 2-3 concise, easy-to-reply options (e.g. Option A / Option B / defer) so a busy recipient can reply in one sentence."
        case .deadlineReminder:
            "Polite yet clear reminder anchored on the target milestone, timeline, or decision window while preserving goodwill."
        case .gracefulClose:
            "Courteous loop-closing note giving the recipient an easy opt-out or pause without burning the relationship."
        }
    }

    public static func parse(_ raw: String?) -> FollowUpChaseStrategy? {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
            .lowercased()
        switch norm {
        case "gentle_check_in", "gentlecheckin", "gentle":
            return .gentleCheckIn
        case "value_add_ping", "valueaddping", "value_add", "value":
            return .valueAddPing
        case "decision_options", "decisionoptions", "options", "decision":
            return .decisionOptions
        case "deadline_reminder", "deadlinereminder", "deadline", "urgent":
            return .deadlineReminder
        case "graceful_close", "gracefulclose", "close", "breakup":
            return .gracefulClose
        default:
            return nil
        }
    }
}

/// Target reply language for cross-language follow-up generation.
public enum FollowUpChaseLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto = "auto"
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var shortCodeBadge: String {
        switch self {
        case .auto: "AUTO"
        case .en: "EN"
        case .zhHans: "中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "DE"
        case .fr: "FR"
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
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var promptDescription: String {
        switch self {
        case .auto: "the recipient's language"
        case .en: "English (natural professional business English)"
        case .zhHans: "Simplified Chinese (简体中文，礼貌专业商务书信)"
        case .ja: "Japanese (自然なビジネス敬語・クッション言葉を含む日本語)"
        case .ko: "Korean (정중한 비즈니스 한국어)"
        case .de: "German (höfliche, präzise Geschäftskorrespondenz auf Deutsch)"
        case .fr: "French (français professionnel courtois et structuré)"
        case .es: "Spanish (español profesional cordial y claro)"
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage? {
        switch self {
        case .auto: nil
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        if self == .auto {
            return FollowUpAiChaseL10n.string("chase.lang.auto", localeCode: localeCode)
        }
        return nativeName
    }

    public static func from(code: String?) -> FollowUpChaseLanguage {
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
        if norm == "de" || norm.hasPrefix("de-") || norm.contains("german") {
            return .de
        }
        if norm == "fr" || norm.hasPrefix("fr-") || norm.contains("french") {
            return .fr
        }
        if norm == "es" || norm.hasPrefix("es-") || norm.contains("spanish") {
            return .es
        }
        if norm == "en" || norm.hasPrefix("en-") || norm.contains("english") {
            return .en
        }
        return .en
    }
}

/// Estimated risk that the thread stalls without a tailored intervention.
public enum FollowUpStallRisk: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case low
    case medium
    case high

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .low: "checkmark.shield"
        case .medium: "clock.badge.exclamationmark"
        case .high: "exclamationmark.triangle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FollowUpAiChaseL10n.string("chase.risk.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> FollowUpStallRisk {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if norm.contains("high") || norm.contains("高") {
            return .high
        }
        if norm.contains("low") || norm.contains("低") {
            return .low
        }
        return .medium
    }
}

/// Classification of critical factual tokens extracted from the thread.
public enum FollowUpFactualTokenKind: String, Codable, Sendable, Hashable {
    case amount
    case date
    case number
    case reference

    public var systemImage: String {
        switch self {
        case .amount: "dollarsign.circle"
        case .date: "calendar"
        case .number: "number.circle"
        case .reference: "tag"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        FollowUpAiChaseL10n.string("chase.factual.kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic verification record for a critical amount, date, number, or reference ID.
public struct FollowUpFactualToken: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let kind: FollowUpFactualTokenKind
    public let value: String
    public let preserved: Bool

    public init(
        id: String? = nil,
        kind: FollowUpFactualTokenKind,
        value: String,
        preserved: Bool
    ) {
        self.id = id ?? "\(kind.rawValue):\(value)"
        self.kind = kind
        self.value = value
        self.preserved = preserved
    }
}

/// Lightweight per-sender language & etiquette hint bridged from `SenderLanguageProfileStore`.
public struct FollowUpSenderHint: Codable, Sendable, Equatable {
    public let preferredReplyLanguage: String?
    public let toneLabel: String?
    public let culturalNote: String

    public init(
        preferredReplyLanguage: String? = nil,
        toneLabel: String? = nil,
        culturalNote: String = ""
    ) {
        self.preferredReplyLanguage = preferredReplyLanguage
        self.toneLabel = toneLabel
        self.culturalNote = culturalNote
    }

    public var hasContent: Bool {
        (preferredReplyLanguage?.isEmpty == false)
            || (toneLabel?.isEmpty == false)
            || !culturalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Full AI diagnosis, cross-language chase draft, mother-tongue back-translation, and fact checks.
public struct FollowUpChaseAnalysis: Codable, Sendable, Equatable {
    public var waitingOnSummary: String
    public var likelyBlocker: String
    public var stallRisk: FollowUpStallRisk
    public var recommendedStrategy: FollowUpChaseStrategy
    public var detectedRecipientLanguage: FollowUpChaseLanguage
    public var targetLanguage: FollowUpChaseLanguage
    public var targetSubject: String
    public var targetBody: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var culturalNotes: [String]
    public var factualChecks: [FollowUpFactualToken]
    public var cachedAtTs: Int64?
    public var fromCache: Bool
    public var isDemoFallback: Bool
    public var latencyMs: Int

    public init(
        waitingOnSummary: String,
        likelyBlocker: String,
        stallRisk: FollowUpStallRisk,
        recommendedStrategy: FollowUpChaseStrategy,
        detectedRecipientLanguage: FollowUpChaseLanguage,
        targetLanguage: FollowUpChaseLanguage,
        targetSubject: String,
        targetBody: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        culturalNotes: [String],
        factualChecks: [FollowUpFactualToken],
        cachedAtTs: Int64? = nil,
        fromCache: Bool = false,
        isDemoFallback: Bool = false,
        latencyMs: Int = 0
    ) {
        self.waitingOnSummary = waitingOnSummary
        self.likelyBlocker = likelyBlocker
        self.stallRisk = stallRisk
        self.recommendedStrategy = recommendedStrategy
        self.detectedRecipientLanguage = detectedRecipientLanguage
        self.targetLanguage = targetLanguage
        self.targetSubject = targetSubject
        self.targetBody = targetBody
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.culturalNotes = culturalNotes
        self.factualChecks = factualChecks
        self.cachedAtTs = cachedAtTs
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
        self.latencyMs = latencyMs
    }
}
