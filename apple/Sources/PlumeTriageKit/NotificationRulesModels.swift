import Foundation
import PlumeModels

/// Delivery mode for a notification category or evaluated message.
public enum NotificationDeliveryMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case bannerAndSound = "banner_and_sound"
    case silentBanner = "silent_banner"
    case off = "off"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .bannerAndSound: return "bell.badge.fill"
        case .silentBanner: return "bell.fill"
        case .off: return "bell.slash"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        NotificationRulesL10n.string("notif_rules.mode.\(rawValue)", localeCode: localeCode)
    }

    public func localizedShortTitle(localeCode: String) -> String {
        switch self {
        case .bannerAndSound:
            return NotificationRulesL10n.string("notif_rules.mode.banner_and_sound_short", localeCode: localeCode)
        case .silentBanner:
            return NotificationRulesL10n.string("notif_rules.mode.silent_banner_short", localeCode: localeCode)
        case .off:
            return NotificationRulesL10n.string("notif_rules.mode.off", localeCode: localeCode)
        }
    }
}

/// Lock-screen notification content redaction policy.
public enum NotificationContentPrivacy: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case full = "full"
    case senderAndSubject = "sender_and_subject"
    case minimal = "minimal"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .full: return "text.bubble"
        case .senderAndSubject: return "eye.slash"
        case .minimal: return "lock.shield"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        NotificationRulesL10n.string("notif_rules.privacy.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        NotificationRulesL10n.string("notif_rules.privacy.\(rawValue)_desc", localeCode: localeCode)
    }
}

/// Per-account notification override policy.
public enum AccountNotificationMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case inherit = "inherit"
    case primaryAndVip = "primary_and_vip"
    case vipOnly = "vip_only"
    case off = "off"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        NotificationRulesL10n.string("notif_rules.account_mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Notification rule category bucket combining `MailCategory`, VIP status, and OTP status.
public enum NotificationRuleCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case primary = "primary"
    case vip = "vip"
    case updates = "updates"
    case newsletters = "newsletters"
    case promotions = "promotions"
    case otp = "otp"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .primary: return "person.2.fill"
        case .vip: return "crown.fill"
        case .updates: return "bell.fill"
        case .newsletters: return "newspaper.fill"
        case .promotions: return "megaphone.fill"
        case .otp: return "key.fill"
        }
    }

    public static func resolve(category: MailCategory, isVip: Bool, isOtp: Bool) -> NotificationRuleCategory {
        if isOtp { return .otp }
        if isVip { return .vip }
        switch category {
        case .primary: return .primary
        case .updates: return .updates
        case .newsletters: return .newsletters
        case .promotions: return .promotions
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        NotificationRulesL10n.string("notif_rules.category.\(rawValue)", localeCode: localeCode)
    }
}

/// Exception action for an exact email or `@domain` rule.
public enum SenderNotificationAction: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case always = "always"
    case muted = "muted"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        NotificationRulesL10n.string("notif_rules.sender_action.\(rawValue)", localeCode: localeCode)
    }
}

/// Exact email (`alice@acme.io`) or domain (`@promo.example`) notification exception rule.
public struct SenderNotificationRule: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String
    public var pattern: String
    public var action: SenderNotificationAction
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        pattern: String,
        action: SenderNotificationAction,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.pattern = Self.normalizePattern(pattern) ?? pattern.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.action = action
        self.isEnabled = isEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        let rawPattern = try c.decode(String.self, forKey: .pattern)
        self.pattern = Self.normalizePattern(rawPattern) ?? rawPattern.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.action = try c.decodeIfPresent(SenderNotificationAction.self, forKey: .action) ?? .always
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }

    public var isDomainRule: Bool {
        pattern.hasPrefix("@")
    }

    /// Normalizes and validates user input into either `local@domain.tld` or `@domain.tld`.
    /// Returns `nil` when invalid.
    public static func normalizePattern(_ raw: String) -> String? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty { return nil }

        // Support pasted display-name angle bracket syntax like "Alice <alice@acme.io>".
        if let open = trimmed.lastIndex(of: "<"),
           let close = trimmed.lastIndex(of: ">"),
           open < close {
            trimmed = String(trimmed[trimmed.index(after: open)..<close])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard !trimmed.isEmpty,
              !trimmed.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) })
        else {
            return nil
        }

        if trimmed.contains("@") {
            let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
            guard parts.count == 2 else { return nil }
            let local = String(parts[0])
            let domain = String(parts[1])
            guard isValidDomain(domain) else { return nil }
            if local.isEmpty {
                return "@\(domain)"
            }
            guard isValidLocalPart(local) else { return nil }
            return "\(local)@\(domain)"
        }

        // Bare domain without '@' -> normalize to "@domain.tld" if valid.
        guard isValidDomain(trimmed) else { return nil }
        return "@\(trimmed)"
    }

    /// Extracts a normalized email address from a sender string (`"Name <a@b.com>"` or `"a@b.com"`).
    public static func extractNormalizedAddress(from sender: String?) -> String? {
        guard let sender else { return nil }
        var candidate = sender.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let open = candidate.lastIndex(of: "<"),
           let close = candidate.lastIndex(of: ">"),
           open < close {
            candidate = String(candidate[candidate.index(after: open)..<close])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !candidate.isEmpty,
              !candidate.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) })
        else {
            return nil
        }
        let parts = candidate.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              isValidLocalPart(String(parts[0])),
              isValidDomain(String(parts[1]))
        else {
            return nil
        }
        return candidate
    }

    public func matches(address: String?) -> Bool {
        guard isEnabled, let normalizedAddress = Self.extractNormalizedAddress(from: address) else {
            return false
        }
        if pattern.hasPrefix("@") {
            return normalizedAddress.hasSuffix(pattern)
        }
        return normalizedAddress == pattern
    }

    private static func isValidLocalPart(_ local: String) -> Bool {
        guard !local.isEmpty,
              local.count <= 128,
              !local.hasPrefix("."),
              !local.hasSuffix("."),
              !local.contains("..")
        else { return false }
        let forbidden = CharacterSet(charactersIn: "<>,;:\"'\\()[] ")
        return local.unicodeScalars.allSatisfy { !forbidden.contains($0) }
    }

    private static func isValidDomain(_ domain: String) -> Bool {
        guard !domain.isEmpty,
              domain.count <= 253,
              domain.contains("."),
              !domain.hasPrefix("."),
              !domain.hasSuffix("."),
              !domain.contains("..")
        else {
            return false
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
        guard domain.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return false
        }
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        return labels.allSatisfy { label in
            !label.isEmpty && !label.hasPrefix("-") && !label.hasSuffix("-")
        }
    }
}

/// Complete configuration for the Notification Rules Matrix & Lock-Screen Privacy.
public struct NotificationRulesConfig: Codable, Equatable, Sendable {
    public static let defaultCategoryModes: [NotificationRuleCategory: NotificationDeliveryMode] = [
        .primary: .bannerAndSound,
        .vip: .bannerAndSound,
        .updates: .silentBanner,
        .newsletters: .off,
        .promotions: .off,
        .otp: .bannerAndSound,
    ]

    public var categoryModes: [NotificationRuleCategory: NotificationDeliveryMode]
    public var accountModes: [String: AccountNotificationMode]
    public var senderRules: [SenderNotificationRule]
    public var contentPrivacy: NotificationContentPrivacy

    public static let `default` = NotificationRulesConfig()

    public init(
        categoryModes: [NotificationRuleCategory: NotificationDeliveryMode] = defaultCategoryModes,
        accountModes: [String: AccountNotificationMode] = [:],
        senderRules: [SenderNotificationRule] = [],
        contentPrivacy: NotificationContentPrivacy = .full
    ) {
        var merged = Self.defaultCategoryModes
        for (cat, mode) in categoryModes {
            merged[cat] = mode
        }
        self.categoryModes = merged
        self.accountModes = accountModes
        self.senderRules = Self.sanitizeSenderRules(senderRules)
        self.contentPrivacy = contentPrivacy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedCategories = try c.decodeIfPresent([NotificationRuleCategory: NotificationDeliveryMode].self, forKey: .categoryModes) ?? [:]
        let decodedAccounts = try c.decodeIfPresent([String: AccountNotificationMode].self, forKey: .accountModes) ?? [:]
        let decodedSenders = try c.decodeIfPresent([SenderNotificationRule].self, forKey: .senderRules) ?? []
        let decodedPrivacy = try c.decodeIfPresent(NotificationContentPrivacy.self, forKey: .contentPrivacy) ?? .full
        self.init(
            categoryModes: decodedCategories,
            accountModes: decodedAccounts,
            senderRules: decodedSenders,
            contentPrivacy: decodedPrivacy
        )
    }

    public func deliveryMode(for category: NotificationRuleCategory) -> NotificationDeliveryMode {
        categoryModes[category] ?? Self.defaultCategoryModes[category] ?? .bannerAndSound
    }

    public func accountMode(for accountId: String?) -> AccountNotificationMode {
        guard let accountId, !accountId.isEmpty else { return .inherit }
        return accountModes[accountId] ?? .inherit
    }

    /// Normalizes, validates, and deduplicates sender rules while preserving order.
    public static func sanitizeSenderRules(_ rules: [SenderNotificationRule]) -> [SenderNotificationRule] {
        var seenPatterns = Set<String>()
        var sanitized: [SenderNotificationRule] = []
        for var rule in rules {
            guard let normalized = SenderNotificationRule.normalizePattern(rule.pattern) else {
                continue
            }
            guard seenPatterns.insert(normalized).inserted else {
                continue
            }
            rule.pattern = normalized
            sanitized.append(rule)
        }
        return sanitized
    }
}

/// Input payload for deterministic rule evaluation.
public struct NotificationEvalInput: Equatable, Sendable {
    public var accountId: String?
    public var senderAddress: String?
    public var senderName: String
    public var subject: String
    public var snippet: String
    public var category: MailCategory
    public var isVip: Bool
    public var isOtp: Bool
    public var otpCode: String?
    public var localeCode: String

    public init(
        accountId: String? = nil,
        senderAddress: String? = nil,
        senderName: String,
        subject: String,
        snippet: String,
        category: MailCategory = .primary,
        isVip: Bool = false,
        isOtp: Bool = false,
        otpCode: String? = nil,
        localeCode: String = "en"
    ) {
        self.accountId = accountId
        self.senderAddress = senderAddress
        self.senderName = senderName
        self.subject = subject
        self.snippet = snippet
        self.category = category
        self.isVip = isVip
        self.isOtp = isOtp
        self.otpCode = otpCode
        self.localeCode = localeCode
    }
}

/// Redacted banner strings produced after applying `NotificationContentPrivacy`.
public struct NotificationRenderedContent: Equatable, Sendable {
    public var title: String
    public var subtitle: String
    public var body: String

    public init(title: String, subtitle: String, body: String) {
        self.title = title
        self.subtitle = subtitle
        self.body = body
    }
}

/// Deterministic decision reason explaining why a notification was delivered, silenced, or held.
public enum NotificationSuppressReason: String, Codable, Equatable, Sendable {
    case senderMuted = "sender_muted"
    case senderAlways = "sender_always"
    case otpRule = "otp_rule"
    case accountOff = "account_off"
    case accountVipOnly = "account_vip_only"
    case accountPrimaryAndVip = "account_primary_and_vip"
    case categoryRule = "category_rule"
    case focusHeld = "focus_held"
    case focusBreakthroughVip = "focus_breakthrough_vip"
    case focusBreakthroughOtp = "focus_breakthrough_otp"
}

/// Full output from `NotificationRulesEngine.evaluate(...)`.
public struct NotificationEvalResult: Equatable, Sendable {
    public var shouldNotify: Bool
    public var deliveryMode: NotificationDeliveryMode
    public var shouldPlaySound: Bool
    public var shouldHoldInFocus: Bool
    public var reason: NotificationSuppressReason
    public var matchedPattern: String?
    public var resolvedRuleCategory: NotificationRuleCategory
    public var rendered: NotificationRenderedContent

    public init(
        shouldNotify: Bool,
        deliveryMode: NotificationDeliveryMode,
        shouldPlaySound: Bool,
        shouldHoldInFocus: Bool,
        reason: NotificationSuppressReason,
        matchedPattern: String? = nil,
        resolvedRuleCategory: NotificationRuleCategory,
        rendered: NotificationRenderedContent
    ) {
        self.shouldNotify = shouldNotify
        self.deliveryMode = deliveryMode
        self.shouldPlaySound = shouldPlaySound
        self.shouldHoldInFocus = shouldHoldInFocus
        self.reason = reason
        self.matchedPattern = matchedPattern
        self.resolvedRuleCategory = resolvedRuleCategory
        self.rendered = rendered
    }

    public func localizedReasonSummary(localeCode: String) -> String {
        switch reason {
        case .senderMuted:
            return NotificationRulesL10n.format(
                "notif_rules.reason.sender_muted",
                localeCode: localeCode,
                matchedPattern ?? ""
            )
        case .senderAlways:
            return NotificationRulesL10n.format(
                "notif_rules.reason.sender_always",
                localeCode: localeCode,
                matchedPattern ?? ""
            )
        case .otpRule:
            return NotificationRulesL10n.format(
                "notif_rules.reason.otp_rule",
                localeCode: localeCode,
                deliveryMode.localizedTitle(localeCode: localeCode)
            )
        case .accountOff:
            return NotificationRulesL10n.string("notif_rules.reason.account_off", localeCode: localeCode)
        case .accountVipOnly:
            return NotificationRulesL10n.string("notif_rules.reason.account_vip_only", localeCode: localeCode)
        case .accountPrimaryAndVip:
            return NotificationRulesL10n.string("notif_rules.reason.account_primary_vip", localeCode: localeCode)
        case .categoryRule:
            return NotificationRulesL10n.format(
                "notif_rules.reason.category_rule",
                localeCode: localeCode,
                resolvedRuleCategory.localizedTitle(localeCode: localeCode),
                deliveryMode.localizedTitle(localeCode: localeCode)
            )
        case .focusHeld:
            return NotificationRulesL10n.string("notif_rules.reason.focus_held", localeCode: localeCode)
        case .focusBreakthroughVip:
            return NotificationRulesL10n.string("notif_rules.reason.focus_breakthrough_vip", localeCode: localeCode)
        case .focusBreakthroughOtp:
            return NotificationRulesL10n.string("notif_rules.reason.focus_breakthrough_otp", localeCode: localeCode)
        }
    }
}

/// Pure, deterministic evaluation engine for the Notification Rules Matrix & Privacy redaction.
public enum NotificationRulesEngine {
    public static func evaluate(
        config: NotificationRulesConfig,
        input: NotificationEvalInput,
        focusDecision: NotificationDeliveryDecision = .deliver
    ) -> NotificationEvalResult {
        let resolvedCategory = NotificationRuleCategory.resolve(
            category: input.category,
            isVip: input.isVip,
            isOtp: input.isOtp
        )
        let rendered = renderContent(for: input, privacy: config.contentPrivacy)

        // 1. Exact email / @domain muted rule -> suppress immediately.
        let matchingRules = config.senderRules.filter { $0.matches(address: input.senderAddress) }
        if let mutedMatch = matchingRules.first(where: { $0.action == .muted }) {
            return NotificationEvalResult(
                shouldNotify: false,
                deliveryMode: .off,
                shouldPlaySound: false,
                shouldHoldInFocus: false,
                reason: .senderMuted,
                matchedPattern: mutedMatch.pattern,
                resolvedRuleCategory: resolvedCategory,
                rendered: rendered
            )
        }

        // 2. Exact email / @domain always rule -> deliver (bypassing account/category silence), still honoring Focus hold.
        if let alwaysMatch = matchingRules.first(where: { $0.action == .always }) {
            return finalizeWithFocus(
                deliveryMode: .bannerAndSound,
                baseReason: .senderAlways,
                matchedPattern: alwaysMatch.pattern,
                resolvedCategory: resolvedCategory,
                rendered: rendered,
                focusDecision: focusDecision
            )
        }

        // 3. OTP fast-path -> follows OTP category rule & Focus Mode bypass.
        if input.isOtp {
            let otpMode = config.deliveryMode(for: .otp)
            if otpMode == .off {
                return NotificationEvalResult(
                    shouldNotify: false,
                    deliveryMode: .off,
                    shouldPlaySound: false,
                    shouldHoldInFocus: false,
                    reason: .otpRule,
                    resolvedRuleCategory: .otp,
                    rendered: rendered
                )
            }
            return finalizeWithFocus(
                deliveryMode: otpMode,
                baseReason: .otpRule,
                matchedPattern: nil,
                resolvedCategory: .otp,
                rendered: rendered,
                focusDecision: focusDecision
            )
        }

        // 4. Per-account override (off, vipOnly, primaryAndVip).
        let accountMode = config.accountMode(for: input.accountId)
        switch accountMode {
        case .inherit:
            break
        case .off:
            return NotificationEvalResult(
                shouldNotify: false,
                deliveryMode: .off,
                shouldPlaySound: false,
                shouldHoldInFocus: false,
                reason: .accountOff,
                resolvedRuleCategory: resolvedCategory,
                rendered: rendered
            )
        case .vipOnly:
            if !input.isVip {
                return NotificationEvalResult(
                    shouldNotify: false,
                    deliveryMode: .off,
                    shouldPlaySound: false,
                    shouldHoldInFocus: false,
                    reason: .accountVipOnly,
                    resolvedRuleCategory: resolvedCategory,
                    rendered: rendered
                )
            }
        case .primaryAndVip:
            if !input.isVip && input.category != .primary {
                return NotificationEvalResult(
                    shouldNotify: false,
                    deliveryMode: .off,
                    shouldPlaySound: false,
                    shouldHoldInFocus: false,
                    reason: .accountPrimaryAndVip,
                    resolvedRuleCategory: resolvedCategory,
                    rendered: rendered
                )
            }
        }

        // 5. Category matrix.
        let categoryMode = config.deliveryMode(for: resolvedCategory)
        if categoryMode == .off {
            return NotificationEvalResult(
                shouldNotify: false,
                deliveryMode: .off,
                shouldPlaySound: false,
                shouldHoldInFocus: false,
                reason: .categoryRule,
                resolvedRuleCategory: resolvedCategory,
                rendered: rendered
            )
        }

        // 6. Focus Mode hold / break-through decision.
        return finalizeWithFocus(
            deliveryMode: categoryMode,
            baseReason: .categoryRule,
            matchedPattern: nil,
            resolvedCategory: resolvedCategory,
            rendered: rendered,
            focusDecision: focusDecision
        )
    }

    public static func renderContent(
        for input: NotificationEvalInput,
        privacy: NotificationContentPrivacy
    ) -> NotificationRenderedContent {
        let locale = input.localeCode
        let trimmedSubject = input.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSubject = trimmedSubject.isEmpty
            ? L10n.string("common.no_subject", localeCode: locale)
            : trimmedSubject

        let rawTitle: String
        let rawSubtitle: String
        let rawBody: String

        if input.isOtp {
            let trimmedService = input.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedService.isEmpty && trimmedService != L10n.string("otp.title", localeCode: locale) {
                rawTitle = L10n.format("otp.banner_service", localeCode: locale, trimmedService)
            } else {
                rawTitle = L10n.string("otp.title", localeCode: locale)
            }
            rawSubtitle = (input.otpCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            rawBody = trimmedSubject
        } else {
            let trimmedName = input.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedAddr = (input.senderAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedName.isEmpty {
                rawTitle = trimmedName
            } else if !trimmedAddr.isEmpty {
                rawTitle = trimmedAddr
            } else {
                rawTitle = "Plume Mail"
            }
            rawSubtitle = resolvedSubject
            rawBody = input.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        switch privacy {
        case .full:
            return NotificationRenderedContent(title: rawTitle, subtitle: rawSubtitle, body: rawBody)
        case .senderAndSubject:
            return NotificationRenderedContent(
                title: rawTitle,
                subtitle: input.isOtp ? resolvedSubject : rawSubtitle,
                body: ""
            )
        case .minimal:
            return NotificationRenderedContent(
                title: "Plume Mail",
                subtitle: "",
                body: NotificationRulesL10n.string("notif_rules.privacy.minimal_body", localeCode: locale)
            )
        }
    }

    private static func finalizeWithFocus(
        deliveryMode: NotificationDeliveryMode,
        baseReason: NotificationSuppressReason,
        matchedPattern: String?,
        resolvedCategory: NotificationRuleCategory,
        rendered: NotificationRenderedContent,
        focusDecision: NotificationDeliveryDecision
    ) -> NotificationEvalResult {
        switch focusDecision {
        case .hold:
            return NotificationEvalResult(
                shouldNotify: false,
                deliveryMode: deliveryMode,
                shouldPlaySound: false,
                shouldHoldInFocus: true,
                reason: .focusHeld,
                matchedPattern: matchedPattern,
                resolvedRuleCategory: resolvedCategory,
                rendered: rendered
            )
        case .deliverBreakthrough(let breakthrough):
            let resolvedReason: NotificationSuppressReason = if baseReason == .senderAlways {
                .senderAlways
            } else {
                switch breakthrough {
                case .vip: .focusBreakthroughVip
                case .otp: .focusBreakthroughOtp
                }
            }
            return NotificationEvalResult(
                shouldNotify: true,
                deliveryMode: deliveryMode,
                shouldPlaySound: deliveryMode == .bannerAndSound,
                shouldHoldInFocus: false,
                reason: resolvedReason,
                matchedPattern: matchedPattern,
                resolvedRuleCategory: resolvedCategory,
                rendered: rendered
            )
        case .deliver:
            return NotificationEvalResult(
                shouldNotify: true,
                deliveryMode: deliveryMode,
                shouldPlaySound: deliveryMode == .bannerAndSound,
                shouldHoldInFocus: false,
                reason: baseReason,
                matchedPattern: matchedPattern,
                resolvedRuleCategory: resolvedCategory,
                rendered: rendered
            )
        }
    }
}
