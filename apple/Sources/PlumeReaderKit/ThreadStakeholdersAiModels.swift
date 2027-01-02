import Foundation
import PlumeModels

/// Functional decision-making or execution role inferred for a thread stakeholder.
public enum StakeholderRole: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case decisionMaker = "decision_maker"
    case approver = "approver"
    case blocker = "blocker"
    case actionOwner = "action_owner"
    case observer = "observer"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .decisionMaker: "crown.fill"
        case .approver: "checkmark.seal.fill"
        case .blocker: "exclamationmark.triangle.fill"
        case .actionOwner: "bolt.fill"
        case .observer: "eye.fill"
        }
    }

    public static func from(raw: String?) -> StakeholderRole {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "decision_maker", "decisionmaker", "decider", "sponsor":
            return .decisionMaker
        case "approver", "sign_off", "signoff", "reviewer":
            return .approver
        case "blocker", "risk_owner", "riskowner", "gatekeeper", "legal_blocker":
            return .blocker
        case "action_owner", "actionowner", "owner", "executor", "assignee":
            return .actionOwner
        case "observer", "silent_observer", "cc", "fyi":
            return .observer
        default:
            return .observer
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadStakeholdersAiL10n.string("st_ai.role.\(rawValue)", localeCode: localeCode)
    }
}

/// Communication register / formality level inferred for a stakeholder's messages.
public enum StakeholderFormality: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case executive = "executive"
    case formal = "formal"
    case neutral = "neutral"
    case collaborative = "collaborative"

    public var id: String { rawValue }

    public static func from(raw: String?) -> StakeholderFormality {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "executive", "exec", "c_suite", "board":
            return .executive
        case "formal", "legal", "business", "polite":
            return .formal
        case "collaborative", "warm", "casual", "friendly":
            return .collaborative
        default:
            return .neutral
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadStakeholdersAiL10n.string("st_ai.formality.\(rawValue)", localeCode: localeCode)
    }

    public func compactChipLabel(for language: TranslationTargetLanguage, localeCode: String) -> String {
        let langCode: String = switch language {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
        let reg = ThreadStakeholdersAiL10n.string("st_ai.formality.short.\(rawValue)", localeCode: localeCode)
        return "\(langCode) · \(reg)"
    }
}

/// Bilingual profile of an individual stakeholder participating in an email thread.
public struct ThreadStakeholderProfile: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let displayName: String
    public let email: String
    public let isExternal: Bool
    public let isVip: Bool
    public let role: StakeholderRole
    public let detectedLanguage: TranslationTargetLanguage
    public let formality: StakeholderFormality
    public let stanceSummary: String
    public let bilingualStanceSummary: String?
    public let openAsks: [String]
    public let messageCount: Int
    public let wasDroppedFromLatest: Bool

    enum CodingKeys: String, CodingKey {
        case id, email, role, formality
        case displayName = "display_name"
        case isExternal = "is_external"
        case isVip = "is_vip"
        case detectedLanguage = "detected_language"
        case stanceSummary = "stance_summary"
        case bilingualStanceSummary = "bilingual_stance_summary"
        case openAsks = "open_asks"
        case messageCount = "message_count"
        case wasDroppedFromLatest = "was_dropped_from_latest"
    }

    public init(
        email: String,
        displayName: String,
        isExternal: Bool = false,
        isVip: Bool = false,
        role: StakeholderRole = .observer,
        detectedLanguage: TranslationTargetLanguage = .en,
        formality: StakeholderFormality = .neutral,
        stanceSummary: String,
        bilingualStanceSummary: String? = nil,
        openAsks: [String] = [],
        messageCount: Int = 1,
        wasDroppedFromLatest: Bool = false
    ) {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = trimmedEmail.lowercased()
        self.email = trimmedEmail
        self.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? trimmedEmail
            : displayName
        self.isExternal = isExternal
        self.isVip = isVip
        self.role = role
        self.detectedLanguage = detectedLanguage
        self.formality = formality
        self.stanceSummary = stanceSummary
        self.bilingualStanceSummary = bilingualStanceSummary
        self.openAsks = openAsks
        self.messageCount = max(1, messageCount)
        self.wasDroppedFromLatest = wasDroppedFromLatest
    }
}

/// Warning emitted when a previously active participant is absent from the latest thread hop.
public struct DroppedParticipantAlert: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { email.lowercased() }
    public let email: String
    public let displayName: String
    public let lastSeenMessageIndex: Int
    public let reason: String

    enum CodingKeys: String, CodingKey {
        case email, reason
        case displayName = "display_name"
        case lastSeenMessageIndex = "last_seen_message_index"
    }

    public init(
        email: String,
        displayName: String,
        lastSeenMessageIndex: Int,
        reason: String
    ) {
        self.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayName = displayName
        self.lastSeenMessageIndex = max(1, lastSeenMessageIndex)
        self.reason = reason
    }
}

/// Complete Bilingual Stakeholder Matrix report synthesized for a conversation thread.
public struct ThreadStakeholdersMatrixReport: Codable, Sendable, Equatable {
    public let threadHeadline: String
    public let bilingualHeadline: String?
    public let consensusSummary: String
    public let stakeholders: [ThreadStakeholderProfile]
    public let droppedAlerts: [DroppedParticipantAlert]
    public let recommendedNextStep: String
    public let outputLanguage: TranslationTargetLanguage
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public var fromCache: Bool
    public let generatedAt: Int64

    enum CodingKeys: String, CodingKey {
        case stakeholders
        case threadHeadline = "thread_headline"
        case bilingualHeadline = "bilingual_headline"
        case consensusSummary = "consensus_summary"
        case droppedAlerts = "dropped_alerts"
        case recommendedNextStep = "recommended_next_step"
        case outputLanguage = "output_language"
        case usedLiveAi = "used_live_ai"
        case isDemo = "is_demo"
        case fromCache = "from_cache"
        case generatedAt = "generated_at"
    }

    public init(
        threadHeadline: String,
        bilingualHeadline: String? = nil,
        consensusSummary: String,
        stakeholders: [ThreadStakeholderProfile],
        droppedAlerts: [DroppedParticipantAlert],
        recommendedNextStep: String,
        outputLanguage: TranslationTargetLanguage,
        usedLiveAi: Bool,
        isDemo: Bool = false,
        fromCache: Bool = false,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.threadHeadline = threadHeadline
        self.bilingualHeadline = bilingualHeadline
        self.consensusSummary = consensusSummary
        self.stakeholders = stakeholders
        self.droppedAlerts = droppedAlerts
        self.recommendedNextStep = recommendedNextStep
        self.outputLanguage = outputLanguage
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.fromCache = fromCache
        self.generatedAt = generatedAt
    }

    public var blockersAndDecisionMakers: [ThreadStakeholderProfile] {
        stakeholders.filter { $0.role == .blocker || $0.role == .decisionMaker }
    }

    public func count(for role: StakeholderRole) -> Int {
        stakeholders.filter { $0.role == role }.count
    }
}

/// Targeted outreach intent for the Cross-Language Alignment Nudge Drawer.
public enum StakeholderNudgeIntent: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case requestDecision = "request_decision"
    case unblockIssue = "unblock_issue"
    case reLoopDropped = "re_loop_dropped"
    case confirmOwnership = "confirm_ownership"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .requestDecision: "crown.fill"
        case .unblockIssue: "exclamationmark.triangle.fill"
        case .reLoopDropped: "person.badge.plus"
        case .confirmOwnership: "checkmark.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadStakeholdersAiL10n.string("st_ai.nudge.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ThreadStakeholdersAiL10n.string("st_ai.nudge.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .requestDecision:
            "Request Decision: Concisely present the agreed options, anchor figures/deadlines, and politely request explicit sign-off from the decision maker."
        case .unblockIssue:
            "Unblock Issue: Address the specific open risk or dependency blocking progress and propose a concrete path/date to resolve it."
        case .reLoopDropped:
            "Re-Loop Dropped Stakeholder: Tactfully bring the dropped participant back into the thread, summarize what changed since their last hop, and ask for their review without blame."
        case .confirmOwnership:
            "Confirm Ownership: Confirm the stakeholder's committed deliverables, exact dates/numbers, and next milestone check-in."
        }
    }
}

/// Generated cross-language targeted nudge draft with back-translation & Fact Guard status.
public struct StakeholderNudgeDraft: Codable, Sendable, Equatable {
    public let targetEmails: [String]
    public let ccEmails: [String]
    public let targetLanguage: TranslationTargetLanguage
    public let intent: StakeholderNudgeIntent
    public var subject: String
    public var body: String
    public let backTranslation: String?
    public let factGuardMissingTokens: [String]
    public let factGuardCheckedCount: Int
    public let culturalNote: String?
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public let generatedAt: Int64

    public var isFactGuardClean: Bool {
        factGuardMissingTokens.isEmpty
    }

    public init(
        targetEmails: [String],
        ccEmails: [String] = [],
        targetLanguage: TranslationTargetLanguage,
        intent: StakeholderNudgeIntent,
        subject: String,
        body: String,
        backTranslation: String? = nil,
        factGuardMissingTokens: [String] = [],
        factGuardCheckedCount: Int = 0,
        culturalNote: String? = nil,
        usedLiveAi: Bool = false,
        isDemo: Bool = false,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetEmails = targetEmails
        self.ccEmails = ccEmails
        self.targetLanguage = targetLanguage
        self.intent = intent
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.factGuardMissingTokens = factGuardMissingTokens
        self.factGuardCheckedCount = factGuardCheckedCount
        self.culturalNote = culturalNote
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.generatedAt = generatedAt
    }
}

/// SQLite KV cache envelope for persisted Stakeholder Matrix reports (6h TTL).
public struct ThreadStakeholdersAiCacheEnvelope: Codable, Sendable, Equatable {
    public let cachedAtTs: Int64
    public let report: ThreadStakeholdersMatrixReport

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        report: ThreadStakeholdersMatrixReport
    ) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}
