import Foundation

public struct AiAutopilotConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var pretranslateForeign: Bool
    public var autoClassifyInbox: Bool
    public var vipAndPrimaryOnly: Bool
    public var excludedSenderDomains: [String]
    public var dailyCallCap: UInt32
    public var dailyTokenCap: UInt64
    public var maxPerTick: UInt8

    enum CodingKeys: String, CodingKey {
        case enabled
        case pretranslateForeign = "pretranslate_foreign"
        case autoClassifyInbox = "auto_classify_inbox"
        case vipAndPrimaryOnly = "vip_and_primary_only"
        case excludedSenderDomains = "excluded_sender_domains"
        case dailyCallCap = "daily_call_cap"
        case dailyTokenCap = "daily_token_cap"
        case maxPerTick = "max_per_tick"
    }

    public init(
        enabled: Bool = false,
        pretranslateForeign: Bool = true,
        autoClassifyInbox: Bool = true,
        vipAndPrimaryOnly: Bool = true,
        excludedSenderDomains: [String] = [],
        dailyCallCap: UInt32 = 40,
        dailyTokenCap: UInt64 = 120_000,
        maxPerTick: UInt8 = 3
    ) {
        self.enabled = enabled
        self.pretranslateForeign = pretranslateForeign
        self.autoClassifyInbox = autoClassifyInbox
        self.vipAndPrimaryOnly = vipAndPrimaryOnly
        self.excludedSenderDomains = excludedSenderDomains
        self.dailyCallCap = max(1, min(dailyCallCap, 500))
        self.dailyTokenCap = max(5_000, min(dailyTokenCap, 5_000_000))
        self.maxPerTick = max(1, min(maxPerTick, 10))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        self.pretranslateForeign = try c.decodeIfPresent(Bool.self, forKey: .pretranslateForeign) ?? true
        self.autoClassifyInbox = try c.decodeIfPresent(Bool.self, forKey: .autoClassifyInbox) ?? true
        self.vipAndPrimaryOnly = try c.decodeIfPresent(Bool.self, forKey: .vipAndPrimaryOnly) ?? true
        self.excludedSenderDomains = try c.decodeIfPresent([String].self, forKey: .excludedSenderDomains) ?? []
        let rawCalls = try c.decodeIfPresent(UInt32.self, forKey: .dailyCallCap) ?? 40
        let rawTokens = try c.decodeIfPresent(UInt64.self, forKey: .dailyTokenCap) ?? 120_000
        let rawTick = try c.decodeIfPresent(UInt8.self, forKey: .maxPerTick) ?? 3
        self.dailyCallCap = max(1, min(rawCalls, 500))
        self.dailyTokenCap = max(5_000, min(rawTokens, 5_000_000))
        self.maxPerTick = max(1, min(rawTick, 10))
    }

    public var effectiveDailyCallCap: UInt32 {
        max(1, min(dailyCallCap, 500))
    }

    public var effectiveDailyTokenCap: UInt64 {
        max(5_000, min(dailyTokenCap, 5_000_000))
    }

    public var effectiveMaxPerTick: UInt8 {
        max(1, min(maxPerTick, 10))
    }
}

public enum AiAutopilotCandidateStatus: String, Codable, Sendable, Equatable {
    case eligibleTranslate = "eligible_translate"
    case eligibleClassify = "eligible_classify"
    case skippedCached = "skipped_cached"
    case skippedSameLanguage = "skipped_same_language"
    case skippedExcludedDomain = "skipped_excluded_domain"
    case skippedBudgetCap = "skipped_budget_cap"

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = AiAutopilotCandidateStatus(rawValue: raw) ?? .skippedCached
    }

    public var isEligible: Bool {
        self == .eligibleTranslate || self == .eligibleClassify
    }
}

public struct AiAutopilotCandidateItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { messageId }
    public let messageId: String
    public let subject: String
    public let senderAddress: String
    public let senderDomain: String
    public let detectedLanguage: String
    public let targetLanguage: String
    public let status: AiAutopilotCandidateStatus
    public let estimatedTokens: UInt64
    public let reason: String

    enum CodingKeys: String, CodingKey {
        case subject, status, reason
        case messageId = "message_id"
        case senderAddress = "sender_address"
        case senderDomain = "sender_domain"
        case detectedLanguage = "detected_language"
        case targetLanguage = "target_language"
        case estimatedTokens = "estimated_tokens"
    }

    public init(
        messageId: String,
        subject: String,
        senderAddress: String,
        senderDomain: String,
        detectedLanguage: String,
        targetLanguage: String,
        status: AiAutopilotCandidateStatus,
        estimatedTokens: UInt64,
        reason: String
    ) {
        self.messageId = messageId
        self.subject = subject
        self.senderAddress = senderAddress
        self.senderDomain = senderDomain
        self.detectedLanguage = detectedLanguage
        self.targetLanguage = targetLanguage
        self.status = status
        self.estimatedTokens = estimatedTokens
        self.reason = reason
    }
}

public struct AiAutopilotRunEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let timestampTs: Int64
    public let messageId: String
    public let subject: String
    public let senderDomain: String
    public let detectedLanguage: String
    public let targetLanguage: String
    public let action: String
    public let outcome: String
    public let tokensUsed: UInt64
    public let latencyMs: UInt64
    public let reason: String

    enum CodingKeys: String, CodingKey {
        case id, subject, action, outcome, reason
        case timestampTs = "timestamp_ts"
        case messageId = "message_id"
        case senderDomain = "sender_domain"
        case detectedLanguage = "detected_language"
        case targetLanguage = "target_language"
        case tokensUsed = "tokens_used"
        case latencyMs = "latency_ms"
    }

    public init(
        id: String,
        timestampTs: Int64,
        messageId: String,
        subject: String,
        senderDomain: String,
        detectedLanguage: String,
        targetLanguage: String,
        action: String,
        outcome: String,
        tokensUsed: UInt64,
        latencyMs: UInt64,
        reason: String
    ) {
        self.id = id
        self.timestampTs = timestampTs
        self.messageId = messageId
        self.subject = subject
        self.senderDomain = senderDomain
        self.detectedLanguage = detectedLanguage
        self.targetLanguage = targetLanguage
        self.action = action
        self.outcome = outcome
        self.tokensUsed = tokensUsed
        self.latencyMs = latencyMs
        self.reason = reason
    }
}

public struct AiAutopilotBudgetSnapshot: Codable, Sendable, Equatable {
    public var callsToday: UInt32
    public var dailyCallCap: UInt32
    public var tokensToday: UInt64
    public var dailyTokenCap: UInt64
    public var budgetExhausted: Bool
    public var remainingCalls: UInt32
    public var remainingTokens: UInt64

    enum CodingKeys: String, CodingKey {
        case callsToday = "calls_today"
        case dailyCallCap = "daily_call_cap"
        case tokensToday = "tokens_today"
        case dailyTokenCap = "daily_token_cap"
        case budgetExhausted = "budget_exhausted"
        case remainingCalls = "remaining_calls"
        case remainingTokens = "remaining_tokens"
    }

    public init(
        callsToday: UInt32 = 0,
        dailyCallCap: UInt32 = 40,
        tokensToday: UInt64 = 0,
        dailyTokenCap: UInt64 = 120_000,
        budgetExhausted: Bool = false,
        remainingCalls: UInt32 = 40,
        remainingTokens: UInt64 = 120_000
    ) {
        self.callsToday = callsToday
        self.dailyCallCap = max(1, dailyCallCap)
        self.tokensToday = tokensToday
        self.dailyTokenCap = max(1, dailyTokenCap)
        self.budgetExhausted = budgetExhausted
        self.remainingCalls = remainingCalls
        self.remainingTokens = remainingTokens
    }

    public static let empty = AiAutopilotBudgetSnapshot()
}

public struct AiAutopilotStatusResult: Codable, Sendable, Equatable {
    public var config: AiAutopilotConfig
    public var budget: AiAutopilotBudgetSnapshot
    public var pendingCandidateCount: UInt32
    public var warmedToday: UInt32
    public var skippedPrivacyToday: UInt32
    public var lastRunTs: Int64?
    public var recentRuns: [AiAutopilotRunEntry]
    public var isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case config, budget
        case pendingCandidateCount = "pending_candidate_count"
        case warmedToday = "warmed_today"
        case skippedPrivacyToday = "skipped_privacy_today"
        case lastRunTs = "last_run_ts"
        case recentRuns = "recent_runs"
        case isDemo = "is_demo"
    }

    public init(
        config: AiAutopilotConfig = AiAutopilotConfig(),
        budget: AiAutopilotBudgetSnapshot = .empty,
        pendingCandidateCount: UInt32 = 0,
        warmedToday: UInt32 = 0,
        skippedPrivacyToday: UInt32 = 0,
        lastRunTs: Int64? = nil,
        recentRuns: [AiAutopilotRunEntry] = [],
        isDemo: Bool = false
    ) {
        self.config = config
        self.budget = budget
        self.pendingCandidateCount = pendingCandidateCount
        self.warmedToday = warmedToday
        self.skippedPrivacyToday = skippedPrivacyToday
        self.lastRunTs = lastRunTs
        self.recentRuns = recentRuns
        self.isDemo = isDemo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.config = try c.decodeIfPresent(AiAutopilotConfig.self, forKey: .config) ?? AiAutopilotConfig()
        self.budget = try c.decodeIfPresent(AiAutopilotBudgetSnapshot.self, forKey: .budget) ?? .empty
        self.pendingCandidateCount = try c.decodeIfPresent(UInt32.self, forKey: .pendingCandidateCount) ?? 0
        self.warmedToday = try c.decodeIfPresent(UInt32.self, forKey: .warmedToday) ?? 0
        self.skippedPrivacyToday = try c.decodeIfPresent(UInt32.self, forKey: .skippedPrivacyToday) ?? 0
        self.lastRunTs = try c.decodeIfPresent(Int64.self, forKey: .lastRunTs)
        self.recentRuns = try c.decodeIfPresent([AiAutopilotRunEntry].self, forKey: .recentRuns) ?? []
        self.isDemo = try c.decodeIfPresent(Bool.self, forKey: .isDemo) ?? false
    }

    public static let empty = AiAutopilotStatusResult()
}

public struct AiAutopilotDryRunResult: Codable, Sendable, Equatable {
    public var budget: AiAutopilotBudgetSnapshot
    public var candidates: [AiAutopilotCandidateItem]
    public var eligibleCount: UInt32
    public var estimatedTotalTokens: UInt64
    public var isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case budget, candidates
        case eligibleCount = "eligible_count"
        case estimatedTotalTokens = "estimated_total_tokens"
        case isDemo = "is_demo"
    }

    public init(
        budget: AiAutopilotBudgetSnapshot = .empty,
        candidates: [AiAutopilotCandidateItem] = [],
        eligibleCount: UInt32 = 0,
        estimatedTotalTokens: UInt64 = 0,
        isDemo: Bool = false
    ) {
        self.budget = budget
        self.candidates = candidates
        self.eligibleCount = eligibleCount
        self.estimatedTotalTokens = estimatedTotalTokens
        self.isDemo = isDemo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.budget = try c.decodeIfPresent(AiAutopilotBudgetSnapshot.self, forKey: .budget) ?? .empty
        self.candidates = try c.decodeIfPresent([AiAutopilotCandidateItem].self, forKey: .candidates) ?? []
        self.eligibleCount = try c.decodeIfPresent(UInt32.self, forKey: .eligibleCount) ?? 0
        self.estimatedTotalTokens = try c.decodeIfPresent(UInt64.self, forKey: .estimatedTotalTokens) ?? 0
        self.isDemo = try c.decodeIfPresent(Bool.self, forKey: .isDemo) ?? false
    }

    public static let empty = AiAutopilotDryRunResult()
}

public struct AiAutopilotRunNowResult: Codable, Sendable, Equatable {
    public var processedCount: UInt32
    public var warmedCount: UInt32
    public var classifiedCount: UInt32
    public var skippedCount: UInt32
    public var budgetCapped: Bool
    public var entries: [AiAutopilotRunEntry]
    public var status: AiAutopilotStatusResult

    enum CodingKeys: String, CodingKey {
        case entries, status
        case processedCount = "processed_count"
        case warmedCount = "warmed_count"
        case classifiedCount = "classified_count"
        case skippedCount = "skipped_count"
        case budgetCapped = "budget_capped"
    }

    public init(
        processedCount: UInt32 = 0,
        warmedCount: UInt32 = 0,
        classifiedCount: UInt32 = 0,
        skippedCount: UInt32 = 0,
        budgetCapped: Bool = false,
        entries: [AiAutopilotRunEntry] = [],
        status: AiAutopilotStatusResult = .empty
    ) {
        self.processedCount = processedCount
        self.warmedCount = warmedCount
        self.classifiedCount = classifiedCount
        self.skippedCount = skippedCount
        self.budgetCapped = budgetCapped
        self.entries = entries
        self.status = status
    }
}

public struct AiAutopilotResetLogResult: Codable, Sendable, Equatable {
    public var clearedCount: UInt32
    public var status: AiAutopilotStatusResult

    enum CodingKeys: String, CodingKey {
        case status
        case clearedCount = "cleared_count"
    }

    public init(clearedCount: UInt32 = 0, status: AiAutopilotStatusResult = .empty) {
        self.clearedCount = clearedCount
        self.status = status
    }
}
