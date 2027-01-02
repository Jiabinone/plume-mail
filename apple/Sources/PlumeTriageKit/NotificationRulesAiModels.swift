import Foundation
import PlumeModels

// MARK: - AI Notification Rules Risk Severity & Finding Kinds

public enum NotificationAiRiskSeverity: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case calm = "calm"
    case caution = "caution"
    case noisyOrLeaky = "noisy_or_leaky"

    public var l10nKey: String {
        switch self {
        case .calm: "notif_ai.severity.calm"
        case .caution: "notif_ai.severity.caution"
        case .noisyOrLeaky: "notif_ai.severity.noisy_or_leaky"
        }
    }
}

public enum NotificationAiFindingKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case noisyMarketingOrNewsletter = "noisy_marketing_or_newsletter"
    case lockScreenOtpLeak = "lock_screen_otp_leak"
    case vipSilencedByAccountOverride = "vip_silenced_by_account_override"
    case primaryMutedWithoutVipGuard = "primary_muted_without_vip_guard"
    case disabledExceptionClutter = "disabled_exception_clutter"
    case contradictorySenderOverride = "contradictory_sender_override"

    public var l10nKey: String {
        switch self {
        case .noisyMarketingOrNewsletter: "notif_ai.finding_kind.noisy_marketing"
        case .lockScreenOtpLeak: "notif_ai.finding_kind.lock_screen_otp"
        case .vipSilencedByAccountOverride: "notif_ai.finding_kind.vip_silenced"
        case .primaryMutedWithoutVipGuard: "notif_ai.finding_kind.primary_muted"
        case .disabledExceptionClutter: "notif_ai.finding_kind.disabled_clutter"
        case .contradictorySenderOverride: "notif_ai.finding_kind.contradictory_sender"
        }
    }
}

// MARK: - Deterministic 1-Click Safe Remediation Patch

public enum NotificationAiPatchAction: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case silencePromotionsAndNewsletters = "silence_promotions_and_newsletters"
    case hardenLockScreenPrivacy = "harden_lock_screen_privacy"
    case restoreVipAudible = "restore_vip_audible"
    case promoteAccountOverrideToPrimaryAndVip = "promote_account_override_to_primary_and_vip"
    case pruneDisabledExceptions = "prune_disabled_exceptions"

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .silencePromotionsAndNewsletters: "notif_ai.patch.silence_marketing"
        case .hardenLockScreenPrivacy: "notif_ai.patch.harden_privacy"
        case .restoreVipAudible: "notif_ai.patch.restore_vip"
        case .promoteAccountOverrideToPrimaryAndVip: "notif_ai.patch.promote_account_vip"
        case .pruneDisabledExceptions: "notif_ai.patch.prune_disabled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        NotificationRulesAiL10n.string(titleKey, localeCode: localeCode)
    }

    public var rationaleZh: String {
        switch self {
        case .silencePromotionsAndNewsletters:
            "将「推广促销」与「订阅简报」统一关闭通知，消除高频营销弹窗与打断。"
        case .hardenLockScreenPrivacy:
            "将锁屏隐私升级为「仅发件人与主题」，隐藏正文摘要与 OTP 验证码防偷窥。"
        case .restoreVipAudible:
            "恢复「VIP 发件人」为「横幅 + 声音」，确保核心联系人来信不被遗漏。"
        case .promoteAccountOverrideToPrimaryAndVip:
            "将「全部静音」的账号覆盖策略调整为「仅重要与 VIP」，保留高优先级通道。"
        case .pruneDisabledExceptions:
            "清理已暂停的冗余发件人/域名例外规则，保持规则矩阵清爽可读。"
        }
    }

    public var rationaleEn: String {
        switch self {
        case .silencePromotionsAndNewsletters:
            "Set both Promotions and Newsletters to Off to stop marketing alert fatigue."
        case .hardenLockScreenPrivacy:
            "Upgrade lock-screen privacy to Sender + Subject so OTP codes and snippets stay redacted."
        case .restoreVipAudible:
            "Restore VIP Senders to Banner + Sound so critical contacts always break through."
        case .promoteAccountOverrideToPrimaryAndVip:
            "Promote Off account overrides to Primary & VIP so urgent mail is not silently dropped."
        case .pruneDisabledExceptions:
            "Remove paused sender/domain exception rules to keep the exception table concise."
        }
    }

    public func localizedRationale(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? rationaleZh : rationaleEn
    }

    public func apply(to config: NotificationRulesConfig) -> NotificationRulesConfig {
        var updated = config
        switch self {
        case .silencePromotionsAndNewsletters:
            updated.categoryModes[.promotions] = .off
            updated.categoryModes[.newsletters] = .off
        case .hardenLockScreenPrivacy:
            if updated.contentPrivacy == .full {
                updated.contentPrivacy = .senderAndSubject
            }
        case .restoreVipAudible:
            updated.categoryModes[.vip] = .bannerAndSound
        case .promoteAccountOverrideToPrimaryAndVip:
            for (accountId, mode) in updated.accountModes where mode == .off {
                updated.accountModes[accountId] = .primaryAndVip
            }
        case .pruneDisabledExceptions:
            updated.senderRules = updated.senderRules.filter(\.isEnabled)
        }
        return updated
    }
}

// MARK: - Finding & Audit Report

public struct NotificationAiFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let severity: NotificationAiRiskSeverity
    public let kind: NotificationAiFindingKind
    public let titleZh: String
    public let titleEn: String
    public let detailZh: String
    public let detailEn: String
    public let recommendedPatch: NotificationAiPatchAction?

    public init(
        id: String,
        severity: NotificationAiRiskSeverity,
        kind: NotificationAiFindingKind,
        titleZh: String,
        titleEn: String,
        detailZh: String,
        detailEn: String,
        recommendedPatch: NotificationAiPatchAction?
    ) {
        self.id = id
        self.severity = severity
        self.kind = kind
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.detailZh = detailZh
        self.detailEn = detailEn
        self.recommendedPatch = recommendedPatch
    }

    public func primaryTitle(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? titleZh : titleEn
    }

    public func secondaryTitle(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? titleEn : titleZh
    }

    public func primaryDetail(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? detailZh : detailEn
    }

    public func secondaryDetail(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? detailEn : detailZh
    }
}

public struct NotificationAiAuditReport: Codable, Sendable, Equatable {
    public let calmScore: Int
    public let overallSeverity: NotificationAiRiskSeverity
    public let audibleCategoryCount: Int
    public let silencedCategoryCount: Int
    public let activeExceptionCount: Int
    public let findings: [NotificationAiFinding]
    public let executiveSummaryZh: String
    public let executiveSummaryEn: String
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        calmScore: Int,
        overallSeverity: NotificationAiRiskSeverity,
        audibleCategoryCount: Int,
        silencedCategoryCount: Int,
        activeExceptionCount: Int,
        findings: [NotificationAiFinding],
        executiveSummaryZh: String,
        executiveSummaryEn: String,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.calmScore = min(max(calmScore, 0), 100)
        self.overallSeverity = overallSeverity
        self.audibleCategoryCount = audibleCategoryCount
        self.silencedCategoryCount = silencedCategoryCount
        self.activeExceptionCount = activeExceptionCount
        self.findings = findings
        self.executiveSummaryZh = executiveSummaryZh
        self.executiveSummaryEn = executiveSummaryEn
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }

    public func primarySummary(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? executiveSummaryZh : executiveSummaryEn
    }

    public func secondarySummary(localeCode: String) -> String {
        NotificationRulesAiL10n.isChineseLocale(localeCode) ? executiveSummaryEn : executiveSummaryZh
    }

    public var topPatchableFinding: NotificationAiFinding? {
        findings.first { $0.recommendedPatch != nil }
    }
}

// MARK: - Fact Guard & Compiled Matrix Patch

public struct NotificationAiFactGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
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

public struct NotificationAiFactGuardReport: Codable, Sendable, Equatable {
    public let items: [NotificationAiFactGuardItem]
    public let matchedCount: Int
    public let totalCount: Int
    public let allMatched: Bool

    public init(items: [NotificationAiFactGuardItem]) {
        self.items = items
        self.totalCount = items.count
        self.matchedCount = items.filter(\.matched).count
        self.allMatched = items.allSatisfy(\.matched)
    }
}

public struct NotificationAiCompiledPatch: Codable, Sendable, Equatable {
    public let categoryChanges: [NotificationRuleCategory: NotificationDeliveryMode]
    public let contentPrivacy: NotificationContentPrivacy?
    public let accountOverrides: [String: AccountNotificationMode]
    public let senderRulesToUpsert: [SenderNotificationRule]
    public let plainSummaryZh: String
    public let plainSummaryEn: String
    public let impactNoteZh: String
    public let impactNoteEn: String
    public let safetyWarnings: [String]
    public let factGuard: NotificationAiFactGuardReport
    public let reasoningSummary: String
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        categoryChanges: [NotificationRuleCategory: NotificationDeliveryMode] = [:],
        contentPrivacy: NotificationContentPrivacy? = nil,
        accountOverrides: [String: AccountNotificationMode] = [:],
        senderRulesToUpsert: [SenderNotificationRule] = [],
        plainSummaryZh: String,
        plainSummaryEn: String,
        impactNoteZh: String,
        impactNoteEn: String,
        safetyWarnings: [String] = [],
        factGuard: NotificationAiFactGuardReport,
        reasoningSummary: String,
        isDemoFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.categoryChanges = categoryChanges
        self.contentPrivacy = contentPrivacy
        self.accountOverrides = accountOverrides
        self.senderRulesToUpsert = NotificationRulesConfig.sanitizeSenderRules(senderRulesToUpsert)
        self.plainSummaryZh = plainSummaryZh
        self.plainSummaryEn = plainSummaryEn
        self.impactNoteZh = impactNoteZh
        self.impactNoteEn = impactNoteEn
        self.safetyWarnings = safetyWarnings
        self.factGuard = factGuard
        self.reasoningSummary = reasoningSummary
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }

    public func previewConfig(applyingTo current: NotificationRulesConfig) -> NotificationRulesConfig {
        var next = current
        for (category, mode) in categoryChanges {
            next.categoryModes[category] = mode
        }
        if let contentPrivacy {
            next.contentPrivacy = contentPrivacy
        }
        for (accountId, mode) in accountOverrides {
            let trimmed = accountId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if mode == .inherit {
                next.accountModes.removeValue(forKey: trimmed)
            } else {
                next.accountModes[trimmed] = mode
            }
        }
        for incoming in senderRulesToUpsert.reversed() {
            guard let normalized = SenderNotificationRule.normalizePattern(incoming.pattern) else { continue }
            if let idx = next.senderRules.firstIndex(where: { $0.pattern == normalized }) {
                next.senderRules[idx].action = incoming.action
                next.senderRules[idx].isEnabled = incoming.isEnabled
            } else {
                next.senderRules.insert(
                    SenderNotificationRule(
                        id: incoming.id,
                        pattern: normalized,
                        action: incoming.action,
                        isEnabled: incoming.isEnabled
                    ),
                    at: 0
                )
            }
        }
        next.senderRules = NotificationRulesConfig.sanitizeSenderRules(next.senderRules)
        return next
    }

    public func hasEffectiveDiff(comparedTo current: NotificationRulesConfig) -> Bool {
        previewConfig(applyingTo: current) != current
    }

    @MainActor
    public func apply(to rulesStore: NotificationRulesStore) {
        rulesStore.config = previewConfig(applyingTo: rulesStore.config)
    }
}

// MARK: - Curated Bilingual Quick-Intent Presets

public enum NotificationAiIntentPreset: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case deepFocusVipOnly = "deep_focus_vip_only"
    case privacyHardenedLockScreen = "privacy_hardened_lock_screen"
    case financeBillingExceptionGuard = "finance_billing_exception_guard"
    case calmZeroPromoInbox = "calm_zero_promo_inbox"

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .deepFocusVipOnly: "notif_ai.preset.deep_focus.title"
        case .privacyHardenedLockScreen: "notif_ai.preset.privacy_hardened.title"
        case .financeBillingExceptionGuard: "notif_ai.preset.finance_guard.title"
        case .calmZeroPromoInbox: "notif_ai.preset.calm_zero_promo.title"
        }
    }

    public var promptKey: String {
        switch self {
        case .deepFocusVipOnly: "notif_ai.preset.deep_focus.prompt"
        case .privacyHardenedLockScreen: "notif_ai.preset.privacy_hardened.prompt"
        case .financeBillingExceptionGuard: "notif_ai.preset.finance_guard.prompt"
        case .calmZeroPromoInbox: "notif_ai.preset.calm_zero_promo.prompt"
        }
    }

    public var iconName: String {
        switch self {
        case .deepFocusVipOnly: "moon.stars.fill"
        case .privacyHardenedLockScreen: "lock.shield.fill"
        case .financeBillingExceptionGuard: "creditcard.fill"
        case .calmZeroPromoInbox: "bell.slash.fill"
        }
    }
}
