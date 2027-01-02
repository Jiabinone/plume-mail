import Foundation
import PlumeModels

// MARK: - Risk Severity & Kind

public enum RetentionAiRiskSeverity: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case safe = "safe"
    case caution = "caution"
    case highRisk = "high_risk"

    public var l10nKey: String {
        switch self {
        case .safe: "retention_ai.severity.safe"
        case .caution: "retention_ai.severity.caution"
        case .highRisk: "retention_ai.severity.high_risk"
        }
    }
}

public enum RetentionAiRiskKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case aggressiveTrashShortWindow = "aggressive_trash_short_window"
    case missingVipProtection = "missing_vip_protection"
    case missingStarredOrPinnedProtection = "missing_starred_or_pinned_protection"
    case unreadSweepRisk = "unread_sweep_risk"
    case overlappingScopeConflict = "overlapping_scope_conflict"
    case redundantDisabledPolicy = "redundant_disabled_policy"

    public var l10nKey: String {
        switch self {
        case .aggressiveTrashShortWindow: "retention_ai.risk_kind.aggressive_trash"
        case .missingVipProtection: "retention_ai.risk_kind.missing_vip"
        case .missingStarredOrPinnedProtection: "retention_ai.risk_kind.missing_starred_pinned"
        case .unreadSweepRisk: "retention_ai.risk_kind.unread_sweep"
        case .overlappingScopeConflict: "retention_ai.risk_kind.overlapping_scope"
        case .redundantDisabledPolicy: "retention_ai.risk_kind.redundant_disabled"
        }
    }
}

// MARK: - Deterministic 1-Click Safe Hardening Patch

public enum RetentionAiPatchAction: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case enableAllProtections = "enable_all_protections"
    case switchToArchive = "switch_to_archive"
    case widenWindow30Days = "widen_window_30_days"
    case requireReadOnly = "require_read_only"
    case disableDuplicate = "disable_duplicate"

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .enableAllProtections: "retention_ai.patch.enable_all_protections"
        case .switchToArchive: "retention_ai.patch.switch_to_archive"
        case .widenWindow30Days: "retention_ai.patch.widen_window_30_days"
        case .requireReadOnly: "retention_ai.patch.require_read_only"
        case .disableDuplicate: "retention_ai.patch.disable_duplicate"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RetentionAiArchitectL10n.string(titleKey, localeCode: localeCode)
    }

    public var rationaleZh: String {
        switch self {
        case .enableAllProtections: "强制豁免星标、置顶与 VIP 发件人邮件，防止重要往来被误清理。"
        case .switchToArchive: "将永久删除改为可逆归档，保留全文检索与合规审计可追溯性。"
        case .widenWindow30Days: "将保留窗口延长至至少 30 天，降低短周期误删风险。"
        case .requireReadOnly: "限定仅清理已读邮件，避免未处理的收件箱来信被提前扫除。"
        case .disableDuplicate: "停用重复或冲突的同范围策略，消除多规则叠加的不确定性。"
        }
    }

    public var rationaleEn: String {
        switch self {
        case .enableAllProtections: "Enforce exclusions for Starred, Pinned, and VIP messages to protect critical threads."
        case .switchToArchive: "Switch from destructive Trash to reversible Archive so messages remain searchable."
        case .widenWindow30Days: "Extend the retention window to at least 30 days to reduce premature sweeps."
        case .requireReadOnly: "Restrict sweeping to Read messages so unread mail is never swept unexpectedly."
        case .disableDuplicate: "Disable the overlapping duplicate policy to eliminate conflicting scope execution."
        }
    }

    public func apply(to policy: RetentionPolicy) -> RetentionPolicy {
        var copy = policy
        switch self {
        case .enableAllProtections:
            copy.excludeStarred = true
            copy.excludePinned = true
            copy.excludeVip = true
        case .switchToArchive:
            copy.action = .archive
        case .widenWindow30Days:
            copy.olderThanDays = RetentionPolicy.clampDays(max(policy.olderThanDays, 30))
        case .requireReadOnly:
            copy.onlyIfRead = true
        case .disableDuplicate:
            copy.enabled = false
        }
        return copy
    }
}

// MARK: - Risk Finding & Audit Report

public struct RetentionAiRiskFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let policyId: String
    public let policyName: String
    public let severity: RetentionAiRiskSeverity
    public let kind: RetentionAiRiskKind
    public let titleZh: String
    public let titleEn: String
    public let detailZh: String
    public let detailEn: String
    public let recommendedPatch: RetentionAiPatchAction?

    public init(
        id: String,
        policyId: String,
        policyName: String,
        severity: RetentionAiRiskSeverity,
        kind: RetentionAiRiskKind,
        titleZh: String,
        titleEn: String,
        detailZh: String,
        detailEn: String,
        recommendedPatch: RetentionAiPatchAction?
    ) {
        self.id = id
        self.policyId = policyId
        self.policyName = policyName
        self.severity = severity
        self.kind = kind
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.detailZh = detailZh
        self.detailEn = detailEn
        self.recommendedPatch = recommendedPatch
    }

    public func primaryTitle(localeCode: String) -> String {
        RetentionAiArchitectL10n.isChineseLocale(localeCode) ? titleZh : titleEn
    }

    public func secondaryTitle(localeCode: String) -> String {
        RetentionAiArchitectL10n.isChineseLocale(localeCode) ? titleEn : titleZh
    }

    public func primaryDetail(localeCode: String) -> String {
        RetentionAiArchitectL10n.isChineseLocale(localeCode) ? detailZh : detailEn
    }

    public func secondaryDetail(localeCode: String) -> String {
        RetentionAiArchitectL10n.isChineseLocale(localeCode) ? detailEn : detailZh
    }
}

public struct RetentionAiAuditReport: Codable, Sendable, Equatable {
    public let score: Int
    public let overallSeverity: RetentionAiRiskSeverity
    public let activePolicyCount: Int
    public let destructivePolicyCount: Int
    public let protectedPolicyCount: Int
    public let overlapCount: Int
    public let findings: [RetentionAiRiskFinding]
    public let bilingualExecutiveSummaryZh: String
    public let bilingualExecutiveSummaryEn: String
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        score: Int,
        overallSeverity: RetentionAiRiskSeverity,
        activePolicyCount: Int,
        destructivePolicyCount: Int,
        protectedPolicyCount: Int,
        overlapCount: Int,
        findings: [RetentionAiRiskFinding],
        bilingualExecutiveSummaryZh: String,
        bilingualExecutiveSummaryEn: String,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.score = min(max(score, 0), 100)
        self.overallSeverity = overallSeverity
        self.activePolicyCount = activePolicyCount
        self.destructivePolicyCount = destructivePolicyCount
        self.protectedPolicyCount = protectedPolicyCount
        self.overlapCount = overlapCount
        self.findings = findings
        self.bilingualExecutiveSummaryZh = bilingualExecutiveSummaryZh
        self.bilingualExecutiveSummaryEn = bilingualExecutiveSummaryEn
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }

    public func primarySummary(localeCode: String) -> String {
        RetentionAiArchitectL10n.isChineseLocale(localeCode)
            ? bilingualExecutiveSummaryZh
            : bilingualExecutiveSummaryEn
    }

    public func secondarySummary(localeCode: String) -> String {
        RetentionAiArchitectL10n.isChineseLocale(localeCode)
            ? bilingualExecutiveSummaryEn
            : bilingualExecutiveSummaryZh
    }
}

// MARK: - Fact Guard & Compiled Policy Draft

public struct RetentionAiFactGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let labelKey: String
    public let expectedValue: String
    public let actualValue: String
    public let matched: Bool

    public init(
        id: String,
        labelKey: String,
        expectedValue: String,
        actualValue: String,
        matched: Bool
    ) {
        self.id = id
        self.labelKey = labelKey
        self.expectedValue = expectedValue
        self.actualValue = actualValue
        self.matched = matched
    }
}

public struct RetentionAiFactGuardReport: Codable, Sendable, Equatable {
    public let items: [RetentionAiFactGuardItem]
    public let matchedCount: Int
    public let totalCount: Int
    public let allMatched: Bool

    public init(items: [RetentionAiFactGuardItem]) {
        self.items = items
        self.totalCount = items.count
        self.matchedCount = items.filter(\.matched).count
        self.allMatched = items.allSatisfy(\.matched)
    }
}

public struct RetentionAiCompiledDraft: Codable, Sendable, Equatable {
    public let policy: RetentionPolicy
    public let plainSummaryZh: String
    public let plainSummaryEn: String
    public let blastRadiusNoteZh: String
    public let blastRadiusNoteEn: String
    public let safetyWarnings: [String]
    public let factGuard: RetentionAiFactGuardReport
    public let reasoningSummary: String
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        policy: RetentionPolicy,
        plainSummaryZh: String,
        plainSummaryEn: String,
        blastRadiusNoteZh: String,
        blastRadiusNoteEn: String,
        safetyWarnings: [String],
        factGuard: RetentionAiFactGuardReport,
        reasoningSummary: String,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.policy = policy
        self.plainSummaryZh = plainSummaryZh
        self.plainSummaryEn = plainSummaryEn
        self.blastRadiusNoteZh = blastRadiusNoteZh
        self.blastRadiusNoteEn = blastRadiusNoteEn
        self.safetyWarnings = safetyWarnings
        self.factGuard = factGuard
        self.reasoningSummary = reasoningSummary
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

// MARK: - Curated Bilingual Intent Presets

public enum RetentionAiIntentPreset: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case otp3DayCleanup = "otp_3d_cleanup"
    case promotions30DayArchive = "promotions_30d_archive"
    case newsletters90DayReadOnly = "newsletters_90d_readonly"
    case customSenderDomainHousekeeping = "sender_domain_housekeeping"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .otp3DayCleanup: "key.fill"
        case .promotions30DayArchive: "tag.fill"
        case .newsletters90DayReadOnly: "newspaper.fill"
        case .customSenderDomainHousekeeping: "globe"
        }
    }

    public var titleKey: String {
        switch self {
        case .otp3DayCleanup: "retention_ai.preset.otp_3d.title"
        case .promotions30DayArchive: "retention_ai.preset.promotions_30d.title"
        case .newsletters90DayReadOnly: "retention_ai.preset.newsletters_90d.title"
        case .customSenderDomainHousekeeping: "retention_ai.preset.domain.title"
        }
    }

    public var promptKey: String {
        switch self {
        case .otp3DayCleanup: "retention_ai.preset.otp_3d.prompt"
        case .promotions30DayArchive: "retention_ai.preset.promotions_30d.prompt"
        case .newsletters90DayReadOnly: "retention_ai.preset.newsletters_90d.prompt"
        case .customSenderDomainHousekeeping: "retention_ai.preset.domain.prompt"
        }
    }
}
