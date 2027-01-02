import Foundation
import PlumeModels

/// Action classification bucket for a starred email inside the AI Bilingual Review Studio.
public enum StarredPinboardBucket: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case actionNeeded = "action_needed"
    case awaitingReply = "awaiting_reply"
    case referenceVault = "reference_vault"
    case resolvedUnstar = "resolved_unstar"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .actionNeeded: "exclamationmark.circle.fill"
        case .awaitingReply: "hourglass.tophalf.filled"
        case .referenceVault: "bookmark.fill"
        case .resolvedUnstar: "checkmark.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        StarredPinboardAiL10n.string("starred.ai.bucket.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        StarredPinboardAiL10n.string("starred.ai.bucket.\(rawValue).desc", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> StarredPinboardBucket {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
            .lowercased()
        switch norm {
        case "action_needed", "actionneeded", "action", "reply_needed", "urgent":
            return .actionNeeded
        case "awaiting_reply", "awaitingreply", "awaiting", "waiting", "pending":
            return .awaitingReply
        case "resolved_unstar", "resolvedunstar", "resolved", "unstar", "cleanup", "done":
            return .resolvedUnstar
        case "reference_vault", "referencevault", "reference", "vault", "keep":
            return .referenceVault
        default:
            return .referenceVault
        }
    }
}

/// Review lens controlling prompt prioritization and studio presentation.
public enum StarredPinboardFocus: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case actionTriage = "action_triage"
    case executiveDigest = "executive_digest"
    case staleCleanup = "stale_cleanup"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .actionTriage: "bolt.circle"
        case .executiveDigest: "text.alignleft"
        case .staleCleanup: "sparkles.rectangle.stack"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        StarredPinboardAiL10n.string("starred.ai.focus.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .actionTriage:
            "Prioritize pending obligations, foreign-language commitments, deadlines, and concrete next steps for the user."
        case .executiveDigest:
            "Synthesize cross-language themes, key stakeholders, and decision points into a crisp executive briefing."
        case .staleCleanup:
            "Aggressively identify completed, superseded, or stale (>14 days) starred items that are safe to unstar."
        }
    }
}

/// Age tier for starred messages, highlighting >14d stale candidates.
public enum StarredStalenessTier: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case fresh = "fresh"
    case aging = "aging"
    case staleOver14d = "stale_over_14d"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        StarredPinboardAiL10n.string("starred.ai.staleness.\(rawValue)", localeCode: localeCode)
    }

    public static func ageDays(dateTs: Int64, now: Date = Date()) -> Int {
        max(0, Int((now.timeIntervalSince1970 - TimeInterval(dateTs)) / 86_400))
    }

    public static func from(dateTs: Int64, now: Date = Date()) -> StarredStalenessTier {
        let days = ageDays(dateTs: dateTs, now: now)
        if days > 14 { return .staleOver14d }
        if days >= 4 { return .aging }
        return .fresh
    }
}

/// Lightweight source language tag for starred emails.
public enum StarredSourceLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"
    case other = "other"

    public var id: String { rawValue }

    public var badgeCode: String {
        switch self {
        case .en: "EN"
        case .zhHans: "ZH"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        case .es: "ES"
        case .other: "MULTI"
        }
    }

    public var nativeName: String {
        switch self {
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        case .other: "Other"
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage {
        switch self {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        case .other: .en
        }
    }

    public static func parse(_ raw: String?) -> StarredSourceLanguage {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-") { return .zhHans }
        if norm == "en" || norm.hasPrefix("en-") { return .en }
        if norm == "ja" || norm.hasPrefix("ja-") || norm == "jp" { return .ja }
        if norm == "ko" || norm.hasPrefix("ko-") || norm == "kr" { return .ko }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        return .other
    }
}

/// Fast local metrics computed synchronously for the starred triage strip.
public struct StarredPinboardQuickMetrics: Sendable, Equatable {
    public let totalStarred: Int
    public let foreignCount: Int
    public let staleOver14dCount: Int
    public let unreadCount: Int
    public let languageBadges: [String]

    public init(
        totalStarred: Int,
        foreignCount: Int,
        staleOver14dCount: Int,
        unreadCount: Int,
        languageBadges: [String]
    ) {
        self.totalStarred = totalStarred
        self.foreignCount = foreignCount
        self.staleOver14dCount = staleOver14dCount
        self.unreadCount = unreadCount
        self.languageBadges = languageBadges
    }
}

/// Per-message bilingual review item produced by AI or deterministic demo engine.
public struct StarredPinboardItemReview: Identifiable, Codable, Sendable, Equatable {
    public let messageId: String
    public var id: String { messageId }
    public let bucket: StarredPinboardBucket
    public let sourceLanguage: StarredSourceLanguage
    public let translatedSubject: String
    public let takeaway: String
    public let nextStep: String
    public let urgencyLabel: String
    public let stalenessTier: StarredStalenessTier
    public let ageDays: Int
    public let counterpartyName: String
    public let counterpartyAddress: String
    public let originalSubject: String
    public let followUpLanguage: TranslationTargetLanguage
    public let followUpDraftSubject: String
    public let followUpDraftBody: String
    public let unstarReason: String?

    public init(
        messageId: String,
        bucket: StarredPinboardBucket,
        sourceLanguage: StarredSourceLanguage,
        translatedSubject: String,
        takeaway: String,
        nextStep: String,
        urgencyLabel: String,
        stalenessTier: StarredStalenessTier,
        ageDays: Int,
        counterpartyName: String,
        counterpartyAddress: String,
        originalSubject: String,
        followUpLanguage: TranslationTargetLanguage,
        followUpDraftSubject: String,
        followUpDraftBody: String,
        unstarReason: String? = nil
    ) {
        self.messageId = messageId
        self.bucket = bucket
        self.sourceLanguage = sourceLanguage
        self.translatedSubject = translatedSubject
        self.takeaway = takeaway
        self.nextStep = nextStep
        self.urgencyLabel = urgencyLabel
        self.stalenessTier = stalenessTier
        self.ageDays = ageDays
        self.counterpartyName = counterpartyName
        self.counterpartyAddress = counterpartyAddress
        self.originalSubject = originalSubject
        self.followUpLanguage = followUpLanguage
        self.followUpDraftSubject = followUpDraftSubject
        self.followUpDraftBody = followUpDraftBody
        self.unstarReason = unstarReason
    }
}

/// Complete starred pinboard bilingual review report.
public struct StarredPinboardReviewReport: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let focus: StarredPinboardFocus
    public let headline: String
    public let executiveSummary: String
    public var items: [StarredPinboardItemReview]
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let latencyMs: Int
    public let generatedAt: Date

    public init(
        targetLanguage: TranslationTargetLanguage,
        focus: StarredPinboardFocus,
        headline: String,
        executiveSummary: String,
        items: [StarredPinboardItemReview],
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        latencyMs: Int = 0,
        generatedAt: Date = Date()
    ) {
        self.targetLanguage = targetLanguage
        self.focus = focus
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.items = items
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.latencyMs = latencyMs
        self.generatedAt = generatedAt
    }

    public func count(for bucket: StarredPinboardBucket) -> Int {
        items.filter { $0.bucket == bucket }.count
    }

    public func items(in bucket: StarredPinboardBucket?) -> [StarredPinboardItemReview] {
        guard let bucket else { return items }
        return items.filter { $0.bucket == bucket }
    }

    public var resolvedUnstarIds: [String] {
        items.filter { $0.bucket == .resolvedUnstar }.map(\.messageId)
    }
}

/// UI state machine for the Starred Pinboard AI Bilingual Studio sheet.
public enum StarredPinboardAiState: Sendable, Equatable {
    case idle
    case loading
    case ready(StarredPinboardReviewReport)
    case aiDisabled
    case failed(String)
}
