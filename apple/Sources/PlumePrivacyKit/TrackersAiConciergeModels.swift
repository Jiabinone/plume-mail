import Foundation
import PlumeModels

/// Supported output and merchant communication languages in the Trackers AI Concierge & Studio.
public enum TrackersAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: return "zh-CN"
        default: return rawValue
        }
    }

    public var translationTarget: TranslationTargetLanguage {
        switch self {
        case .en: return .en
        case .zhHans: return .zhHans
        case .ja: return .ja
        case .ko: return .ko
        case .de: return .de
        case .fr: return .fr
        case .es: return .es
        }
    }

    public static func from(code: String) -> TrackersAiLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") || norm.hasPrefix("zh-hant") {
            return .zhHans
        }
        if norm == "ja" || norm.hasPrefix("ja-") { return .ja }
        if norm == "ko" || norm.hasPrefix("ko-") { return .ko }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        return .en
    }

    public static func from(translationTarget: TranslationTargetLanguage) -> TrackersAiLanguage {
        switch translationTarget {
        case .en: return .en
        case .zhHans: return .zhHans
        case .ja: return .ja
        case .ko: return .ko
        case .de: return .de
        case .fr: return .fr
        case .es: return .es
        }
    }
}

/// Customer-support intent presets tailored for parcels, travel bookings, and billing notices.
public enum TrackersAiSupportIntent: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case trackOrExpedite = "track_or_expedite"
    case rescheduleOrModify = "reschedule_or_modify"
    case disputeOrRefund = "dispute_or_refund"
    case requestInvoiceOrConfirm = "request_invoice_or_confirm"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .trackOrExpedite: return "shippingbox.and.arrow.backward"
        case .rescheduleOrModify: return "calendar.badge.clock"
        case .disputeOrRefund: return "exclamationmark.bubble"
        case .requestInvoiceOrConfirm: return "doc.text.magnifyingglass"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TrackersAiConciergeL10n.string("trackers_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        TrackersAiConciergeL10n.string("trackers_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public static func defaultIntent(for category: TrackersHubCategory) -> TrackersAiSupportIntent {
        switch category {
        case .parcel: return .trackOrExpedite
        case .travel: return .rescheduleOrModify
        case .bill: return .disputeOrRefund
        case .all: return .trackOrExpedite
        }
    }

    public static func parse(_ raw: String?) -> TrackersAiSupportIntent {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let direct = TrackersAiSupportIntent(rawValue: norm) {
            return direct
        }
        if norm.contains("reschedule") || norm.contains("modify") || norm.contains("rebook") {
            return .rescheduleOrModify
        }
        if norm.contains("dispute") || norm.contains("refund") || norm.contains("claim") {
            return .disputeOrRefund
        }
        if norm.contains("invoice") || norm.contains("receipt") || norm.contains("confirm") {
            return .requestInvoiceOrConfirm
        }
        return .trackOrExpedite
    }
}

/// Cultural tone options for cross-language customer support outreach.
public enum TrackersAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case polite
    case firm
    case concise
    case formal

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .polite: return "hand.raised"
        case .firm: return "checkmark.shield"
        case .concise: return "bolt"
        case .formal: return "briefcase"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TrackersAiConciergeL10n.string("trackers_ai.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Priority severity level for concierge queue items and card annotations.
public enum TrackersAiSeverity: String, Codable, Sendable, CaseIterable, Hashable {
    case urgent
    case attention
    case ok

    public func localizedTitle(localeCode: String) -> String {
        TrackersAiConciergeL10n.string("trackers_ai.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> TrackersAiSeverity {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "urgent", "critical", "high": return .urgent
        case "attention", "warning", "medium": return .attention
        case "ok", "normal", "low": return .ok
        default: return .attention
        }
    }
}

/// Actionable recommendation inside the Trackers AI Concierge priority queue.
public struct TrackersAiActionItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let dedupKey: String
    public let title: String
    public let severity: TrackersAiSeverity
    public let nextStep: String
    public let recommendedIntent: TrackersAiSupportIntent

    public init(
        id: String,
        dedupKey: String,
        title: String,
        severity: TrackersAiSeverity,
        nextStep: String,
        recommendedIntent: TrackersAiSupportIntent
    ) {
        self.id = id
        self.dedupKey = dedupKey
        self.title = title
        self.severity = severity
        self.nextStep = nextStep
        self.recommendedIntent = recommendedIntent
    }
}

/// Subtle bilingual status annotation attached to a `TrackersHubCardView`.
public struct TrackersAiCardAnnotation: Codable, Sendable, Equatable, Hashable {
    public let dedupKey: String
    public let sourceLanguageLabel: String
    public let translatedSummary: String
    public let actionHint: String?
    public let severity: TrackersAiSeverity

    public init(
        dedupKey: String,
        sourceLanguageLabel: String,
        translatedSummary: String,
        actionHint: String? = nil,
        severity: TrackersAiSeverity = .ok
    ) {
        self.dedupKey = dedupKey
        self.sourceLanguageLabel = sourceLanguageLabel
        self.translatedSummary = translatedSummary
        self.actionHint = actionHint
        self.severity = severity
    }
}

/// Full AI Concierge report rendered by `TrackersAiConciergeDrawerView` and cached in SQLite.
public struct TrackersAiConciergeReport: Codable, Sendable, Equatable {
    public let targetLanguage: TrackersAiLanguage
    public let executiveBrief: String
    public let actionQueue: [TrackersAiActionItem]
    public let riskStripItems: [String]
    public let annotationsByDedupKey: [String: TrackersAiCardAnnotation]
    public let generatedAtTs: Int64
    public var fromCache: Bool
    public let isDemoFallback: Bool

    public init(
        targetLanguage: TrackersAiLanguage,
        executiveBrief: String,
        actionQueue: [TrackersAiActionItem],
        riskStripItems: [String],
        annotationsByDedupKey: [String: TrackersAiCardAnnotation],
        generatedAtTs: Int64,
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.executiveBrief = executiveBrief
        self.actionQueue = actionQueue
        self.riskStripItems = riskStripItems
        self.annotationsByDedupKey = annotationsByDedupKey
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }
}

/// Generated cross-language support/dispute email draft plus back-translation & ID verification.
public struct TrackersAiOutreachDraft: Codable, Sendable, Equatable {
    public let itemDedupKey: String
    public let intent: TrackersAiSupportIntent
    public let tone: TrackersAiTone
    public let targetLanguage: TrackersAiLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public let missingIdentifiers: [String]
    public let glossaryAppliedCount: Int
    public let generatedAtTs: Int64
    public let isDemoFallback: Bool

    public init(
        itemDedupKey: String,
        intent: TrackersAiSupportIntent,
        tone: TrackersAiTone,
        targetLanguage: TrackersAiLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String = "",
        backTranslationBody: String = "",
        missingIdentifiers: [String] = [],
        glossaryAppliedCount: Int = 0,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoFallback: Bool = false
    ) {
        self.itemDedupKey = itemDedupKey
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.missingIdentifiers = missingIdentifiers
        self.glossaryAppliedCount = glossaryAppliedCount
        self.generatedAtTs = generatedAtTs
        self.isDemoFallback = isDemoFallback
    }
}

/// Sheet presentation payload pairing a `TrackerHubItem` with an initial support intent.
public struct TrackersAiOutreachRequest: Identifiable, Hashable, Sendable {
    public var id: String { "\(item.dedupKey):\(initialIntent.rawValue)" }
    public let item: TrackerHubItem
    public let initialIntent: TrackersAiSupportIntent

    public init(item: TrackerHubItem, initialIntent: TrackersAiSupportIntent? = nil) {
        self.item = item
        self.initialIntent = initialIntent ?? TrackersAiSupportIntent.defaultIntent(for: item.category)
    }
}
