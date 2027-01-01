import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Test func notificationRulesDefaultConfigAndCodableRoundTrip() throws {
    let config = NotificationRulesConfig.default
    #expect(config.deliveryMode(for: .primary) == .bannerAndSound)
    #expect(config.deliveryMode(for: .vip) == .bannerAndSound)
    #expect(config.deliveryMode(for: .otp) == .bannerAndSound)
    #expect(config.deliveryMode(for: .updates) == .silentBanner)
    #expect(config.deliveryMode(for: .newsletters) == .off)
    #expect(config.deliveryMode(for: .promotions) == .off)
    #expect(config.contentPrivacy == .full)
    #expect(config.accountModes.isEmpty)
    #expect(config.senderRules.isEmpty)

    let encoded = try JSONEncoder().encode(config)
    let decoded = try JSONDecoder().decode(NotificationRulesConfig.self, from: encoded)
    #expect(decoded == config)

    // Partial JSON merges missing categories with sensible defaults and sanitizes rules
    let partialJson = Data(
        """
        {
          "contentPrivacy": "minimal",
          "senderRules": [
            {"pattern": "  CEO@Acme.IO ", "action": "always"},
            {"pattern": "ceo@acme.io", "action": "muted"},
            {"pattern": "not-a-valid-rule", "action": "muted"}
          ]
        }
        """.utf8
    )
    let partial = try JSONDecoder().decode(NotificationRulesConfig.self, from: partialJson)
    #expect(partial.contentPrivacy == .minimal)
    #expect(partial.deliveryMode(for: .primary) == .bannerAndSound)
    #expect(partial.deliveryMode(for: .promotions) == .off)
    #expect(partial.senderRules.count == 1)
    #expect(partial.senderRules.first?.pattern == "ceo@acme.io")
    #expect(partial.senderRules.first?.action == .always)
}

@Test func senderPatternNormalizationValidationAndMatching() {
    #expect(SenderNotificationRule.normalizePattern("  Alice@Acme.IO ") == "alice@acme.io")
    #expect(SenderNotificationRule.normalizePattern("Alice <Alice@Acme.IO>") == "alice@acme.io")
    #expect(SenderNotificationRule.normalizePattern("  @Promo.Example ") == "@promo.example")
    #expect(SenderNotificationRule.normalizePattern("promo.example") == "@promo.example")

    // Invalid patterns rejected
    #expect(SenderNotificationRule.normalizePattern("") == nil)
    #expect(SenderNotificationRule.normalizePattern("   ") == nil)
    #expect(SenderNotificationRule.normalizePattern("localhost") == nil)
    #expect(SenderNotificationRule.normalizePattern("@") == nil)
    #expect(SenderNotificationRule.normalizePattern("@nodot") == nil)
    #expect(SenderNotificationRule.normalizePattern("user@nodot") == nil)
    #expect(SenderNotificationRule.normalizePattern("bad..dot@acme.io") == nil)
    #expect(SenderNotificationRule.normalizePattern(".leading@acme.io") == nil)
    #expect(SenderNotificationRule.normalizePattern("trailing.@acme.io") == nil)
    #expect(SenderNotificationRule.normalizePattern("two@@acme.io") == nil)
    #expect(SenderNotificationRule.normalizePattern("has space@acme.io") == nil)
    #expect(SenderNotificationRule.normalizePattern("user@-bad.com") == nil)

    let exactRule = SenderNotificationRule(pattern: "noreply@acme.io", action: .muted)
    #expect(exactRule.matches(address: "NoReply <noreply@acme.io>") == true)
    #expect(exactRule.matches(address: "ceo@acme.io") == false)

    let domainRule = SenderNotificationRule(pattern: "@promo.example", action: .muted)
    #expect(domainRule.matches(address: "deals@promo.example") == true)
    #expect(domainRule.matches(address: "deals@notpromo.example") == false)

    let disabledRule = SenderNotificationRule(pattern: "@acme.io", action: .always, isEnabled: false)
    #expect(disabledRule.matches(address: "ceo@acme.io") == false)
}

@Test func notificationRulesEnginePrecedenceOrder() {
    let config = NotificationRulesConfig(
        categoryModes: [
            .primary: .bannerAndSound,
            .vip: .bannerAndSound,
            .updates: .silentBanner,
            .newsletters: .off,
            .promotions: .off,
            .otp: .bannerAndSound,
        ],
        accountModes: [
            "acc-off": .off,
            "acc-vip": .vipOnly,
            "acc-primary-vip": .primaryAndVip,
        ],
        senderRules: [
            SenderNotificationRule(pattern: "noreply@acme.io", action: .muted),
            SenderNotificationRule(pattern: "@acme.io", action: .always),
            SenderNotificationRule(pattern: "vip-deals@promo.example", action: .always),
        ],
        contentPrivacy: .full
    )

    // 1. Exact email muted > domain always > account off > category primary
    let mutedExact = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-off",
            senderAddress: "noreply@acme.io",
            senderName: "Acme Bot",
            subject: "Alert",
            snippet: "Body",
            category: .primary,
            isVip: true
        )
    )
    #expect(mutedExact.shouldNotify == false)
    #expect(mutedExact.deliveryMode == .off)
    #expect(mutedExact.reason == .senderMuted)
    #expect(mutedExact.matchedPattern == "noreply@acme.io")
    #expect(mutedExact.shouldHoldInFocus == false)

    // 2. Domain always bypasses account off & promotions off
    let domainAlways = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-off",
            senderAddress: "ceo@acme.io",
            senderName: "CEO",
            subject: "All hands",
            snippet: "See you at 3pm",
            category: .promotions,
            isVip: false
        )
    )
    #expect(domainAlways.shouldNotify == true)
    #expect(domainAlways.deliveryMode == .bannerAndSound)
    #expect(domainAlways.shouldPlaySound == true)
    #expect(domainAlways.reason == .senderAlways)
    #expect(domainAlways.matchedPattern == "@acme.io")

    // 3. OTP fast-path follows OTP rule and Focus Mode hold/breakthrough
    let otpHeld = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-vip",
            senderAddress: "security@bank.com",
            senderName: "Bank",
            subject: "Your code",
            snippet: "123456",
            category: .primary,
            isVip: false,
            isOtp: true,
            otpCode: "123456"
        ),
        focusDecision: .hold(.quietHours)
    )
    #expect(otpHeld.shouldNotify == false)
    #expect(otpHeld.shouldHoldInFocus == true)
    #expect(otpHeld.reason == .focusHeld)

    let otpBreakthrough = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-vip",
            senderAddress: "security@bank.com",
            senderName: "Bank",
            subject: "Your code",
            snippet: "123456",
            category: .primary,
            isVip: false,
            isOtp: true,
            otpCode: "123456"
        ),
        focusDecision: .deliverBreakthrough(.otp)
    )
    #expect(otpBreakthrough.shouldNotify == true)
    #expect(otpBreakthrough.shouldPlaySound == true)
    #expect(otpBreakthrough.reason == .focusBreakthroughOtp)

    // 4. Account override: vipOnly suppresses non-VIP primary mail
    let vipOnlyRejected = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-vip",
            senderAddress: "peer@other.com",
            senderName: "Peer",
            subject: "Sync",
            snippet: "Hi",
            category: .primary,
            isVip: false
        )
    )
    #expect(vipOnlyRejected.shouldNotify == false)
    #expect(vipOnlyRejected.reason == .accountVipOnly)
    #expect(vipOnlyRejected.shouldHoldInFocus == false)

    // Account override: primaryAndVip allows primary, suppresses updates
    let primaryVipAllowed = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-primary-vip",
            senderAddress: "peer@other.com",
            senderName: "Peer",
            subject: "Sync",
            snippet: "Hi",
            category: .primary,
            isVip: false
        )
    )
    #expect(primaryVipAllowed.shouldNotify == true)
    #expect(primaryVipAllowed.shouldPlaySound == true)

    let primaryVipRejectedUpdates = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-primary-vip",
            senderAddress: "ci@github.com",
            senderName: "GitHub",
            subject: "Build passed",
            snippet: "Green",
            category: .updates,
            isVip: false
        )
    )
    #expect(primaryVipRejectedUpdates.shouldNotify == false)
    #expect(primaryVipRejectedUpdates.reason == .accountPrimaryAndVip)

    // 5. Category defaults: updates -> silentBanner (no sound), promotions -> off
    let updatesSilent = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-inherit",
            senderAddress: "ci@github.com",
            senderName: "GitHub",
            subject: "PR merged",
            snippet: "Merged #42",
            category: .updates
        )
    )
    #expect(updatesSilent.shouldNotify == true)
    #expect(updatesSilent.deliveryMode == .silentBanner)
    #expect(updatesSilent.shouldPlaySound == false)
    #expect(updatesSilent.reason == .categoryRule)

    let promoOff = NotificationRulesEngine.evaluate(
        config: config,
        input: NotificationEvalInput(
            accountId: "acc-inherit",
            senderAddress: "ads@shop.com",
            senderName: "Shop",
            subject: "50% Off",
            snippet: "Buy now",
            category: .promotions
        )
    )
    #expect(promoOff.shouldNotify == false)
    #expect(promoOff.deliveryMode == .off)
    #expect(promoOff.reason == .categoryRule)
    #expect(promoOff.shouldHoldInFocus == false)
}

@Test func notificationContentPrivacyRedactionModes() {
    let mailInput = NotificationEvalInput(
        senderAddress: "elena@acme.io",
        senderName: "Elena Vance",
        subject: "Q4 Board Deck",
        snippet: "Confidential numbers inside",
        category: .primary,
        localeCode: "en"
    )

    let full = NotificationRulesEngine.renderContent(for: mailInput, privacy: .full)
    #expect(full.title == "Elena Vance")
    #expect(full.subtitle == "Q4 Board Deck")
    #expect(full.body == "Confidential numbers inside")

    let senderAndSubject = NotificationRulesEngine.renderContent(for: mailInput, privacy: .senderAndSubject)
    #expect(senderAndSubject.title == "Elena Vance")
    #expect(senderAndSubject.subtitle == "Q4 Board Deck")
    #expect(senderAndSubject.body.isEmpty)

    let minimal = NotificationRulesEngine.renderContent(for: mailInput, privacy: .minimal)
    #expect(minimal.title == "Plume Mail")
    #expect(minimal.subtitle.isEmpty)
    #expect(minimal.body == "You have a new message")
    #expect(!minimal.body.contains("Confidential"))

    // OTP privacy redaction hides code in senderAndSubject and minimal
    let otpInput = NotificationEvalInput(
        senderAddress: "no-reply@github.com",
        senderName: "GitHub",
        subject: "Sign in verification",
        snippet: "Code: 849201",
        category: .primary,
        isOtp: true,
        otpCode: "849201",
        localeCode: "zh-Hans"
    )

    let otpFull = NotificationRulesEngine.renderContent(for: otpInput, privacy: .full)
    #expect(otpFull.subtitle == "849201")
    #expect(otpFull.body == "Sign in verification")

    let otpSenderSubject = NotificationRulesEngine.renderContent(for: otpInput, privacy: .senderAndSubject)
    #expect(!otpSenderSubject.subtitle.contains("849201"))
    #expect(otpSenderSubject.subtitle == "Sign in verification")
    #expect(otpSenderSubject.body.isEmpty)

    let otpMinimal = NotificationRulesEngine.renderContent(for: otpInput, privacy: .minimal)
    #expect(otpMinimal.title == "Plume Mail")
    #expect(otpMinimal.subtitle.isEmpty)
    #expect(otpMinimal.body == "您有一封新邮件")
}

@Test @MainActor func notificationRulesStorePersistsAndIsolatesDemoMode() {
    let suiteName = "com.plume.tests.notifRules.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    // Real store persists across reloads
    let store = NotificationRulesStore(defaults: defaults, isDemoMode: false)
    store.setDeliveryMode(.silentBanner, for: .primary)
    store.setAccountMode(.vipOnly, for: "work-acc")
    store.setContentPrivacy(.minimal)

    let added = store.upsertSenderRule(pattern: "  BOSS@ACME.IO ", action: .always)
    #expect(added?.pattern == "boss@acme.io")
    #expect(store.upsertSenderRule(pattern: "invalid-rule", action: .muted) == nil)

    // Deduplicate upsert updates existing rule rather than duplicating
    _ = store.upsertSenderRule(pattern: "boss@acme.io", action: .muted)
    #expect(store.config.senderRules.filter { $0.pattern == "boss@acme.io" }.count == 1)
    #expect(store.config.senderRules.first?.action == .muted)

    let reloaded = NotificationRulesStore(defaults: defaults, isDemoMode: false)
    #expect(reloaded.config.deliveryMode(for: .primary) == .silentBanner)
    #expect(reloaded.config.accountMode(for: "work-acc") == .vipOnly)
    #expect(reloaded.config.contentPrivacy == .minimal)
    #expect(reloaded.config.senderRules.first?.pattern == "boss@acme.io")

    // Demo store never reads from or writes to UserDefaults
    let demoStore = NotificationRulesStore(defaults: defaults, isDemoMode: true)
    #expect(demoStore.config.senderRules.contains { $0.pattern == "ceo@acme.io" })
    #expect(demoStore.config.senderRules.contains { $0.pattern == "@promo.example" })
    #expect(demoStore.config.contentPrivacy == .senderAndSubject)

    demoStore.setContentPrivacy(.full)
    demoStore.setDeliveryMode(.off, for: .primary)
    _ = demoStore.upsertSenderRule(pattern: "@demo-only.test", action: .muted)

    // Original UserDefaults store untouched by demo mutations
    let afterDemoReload = NotificationRulesStore(defaults: defaults, isDemoMode: false)
    #expect(afterDemoReload.config.contentPrivacy == .minimal)
    #expect(afterDemoReload.config.deliveryMode(for: .primary) == .silentBanner)
    #expect(!afterDemoReload.config.senderRules.contains { $0.pattern == "@demo-only.test" })

    // Toggle and remove operations
    if let ruleId = afterDemoReload.config.senderRules.first?.id {
        afterDemoReload.toggleSenderRuleEnabled(id: ruleId)
        #expect(afterDemoReload.config.senderRules.first?.isEnabled == false)
        afterDemoReload.toggleSenderRuleAction(id: ruleId)
        #expect(afterDemoReload.config.senderRules.first?.action == .always)
        afterDemoReload.removeSenderRule(id: ruleId)
        #expect(afterDemoReload.config.senderRules.isEmpty)
    }

    afterDemoReload.resetToDefaults()
    #expect(afterDemoReload.config == .default)

    // Runtime demo configuration seeds second account override without touching UserDefaults
    let runtimeStore = NotificationRulesStore(defaults: defaults, isDemoMode: false)
    runtimeStore.configureDemoModeIfNeeded(isDemo: true, accountIds: ["acc-personal", "acc-work"])
    #expect(runtimeStore.isDemoMode == true)
    #expect(runtimeStore.config.accountMode(for: "acc-work") == .primaryAndVip)
    #expect(runtimeStore.config.senderRules.contains { $0.pattern == "ceo@acme.io" })
    #expect(NotificationRulesStore(defaults: defaults, isDemoMode: false).config == .default)
}

@Test func notificationRulesOtpOffAndLocalizedReasons() {
    var cfg = NotificationRulesConfig.default
    cfg.categoryModes[.otp] = .off

    let otpSuppressed = NotificationRulesEngine.evaluate(
        config: cfg,
        input: NotificationEvalInput(
            senderAddress: "auth@service.com",
            senderName: "Service",
            subject: "Code 111222",
            snippet: "111222",
            category: .primary,
            isOtp: true,
            otpCode: "111222"
        ),
        focusDecision: .deliverBreakthrough(.otp)
    )
    #expect(otpSuppressed.shouldNotify == false)
    #expect(otpSuppressed.reason == .otpRule)
    #expect(!otpSuppressed.localizedReasonSummary(localeCode: "en").isEmpty)
    #expect(!otpSuppressed.localizedReasonSummary(localeCode: "zh-Hans").isEmpty)
}

@Test func notificationRulesL10nHasCompleteEnZhKeyAndFormatSpecifierParity() throws {
    let en = NotificationRulesL10n.en
    let zh = NotificationRulesL10n.zhHans

    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(zh.keys))

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in en.keys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

        let enMatches = placeholderRegex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches.count == zhMatches.count, "Placeholder count mismatch for \(key)")

        let enSpecs = enMatches.map { (enVal as NSString).substring(with: $0.range) }
        let zhSpecs = zhMatches.map { (zhVal as NSString).substring(with: $0.range) }
        #expect(enSpecs == zhSpecs, "Placeholder specifiers mismatch for \(key)")
    }

    #expect(NotificationRulesL10n.string("notif_rules.studio.title", localeCode: "en") == "Notification Rules Studio")
    #expect(NotificationRulesL10n.string("notif_rules.studio.title", localeCode: "zh-CN") == "通知规则工坊")
    #expect(NotificationRulesL10n.format("notif_rules.pill.exceptions_count", localeCode: "en", Int64(2)) == "2 Exceptions")
    #expect(NotificationRulesL10n.format("notif_rules.pill.exceptions_count", localeCode: "zh-Hans", Int64(2)) == "2 条例外")
}
