import Foundation
import Testing
import PlumeModels
import PlumeClient

@Test func decodeDaemonEventsAndMessageSummary() throws {
    let json = #"{"type":"heartbeat","ts":1735276800}"#.data(using: .utf8)!
    let ev = DaemonEvent.decode(from: json)
    if case .heartbeat(let ts) = ev {
        #expect(ts == 1_735_276_800)
    } else {
        Issue.record("Expected heartbeat event")
    }

    let summaryJson = """
    {
      "id": "gmail:INBOX:101",
      "account_id": "gmail",
      "folder_path": "INBOX",
      "uid": 101,
      "message_id_header": "<m1@github.com>",
      "thread_id": "t1",
      "subject": "[GitHub] Verify device",
      "from": {"name": "GitHub", "address": "noreply@github.com"},
      "to": [{"name": "Alice", "address": "alice@gmail.com"}],
      "date_ts": 1735276800,
      "snippet": "Code: 482910",
      "is_read": false,
      "is_starred": true,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "otp_code": "482910",
      "otp_service": "GitHub"
    }
    """.data(using: .utf8)!
    let summary = try JSONDecoder().decode(MessageSummary.self, from: summaryJson)
    #expect(summary.otpCode == "482910")
    #expect(summary.from.displayLabel == "GitHub")
    #expect(summary.isStarred == true)
}

@Test func appSettingsDecodesWithAndWithoutLanguage() throws {
    let legacyJson = """
    {
      "block_remote_images": true,
      "default_undo_window_secs": 10,
      "auto_copy_otp": true,
      "notifications_enabled": true,
      "temp_mail_domain": "temp.plume.local"
    }
    """.data(using: .utf8)!
    let legacy = try JSONDecoder().decode(AppSettings.self, from: legacyJson)
    #expect(legacy.language == "system")
    #expect(legacy.defaultUndoWindowSecs == 10)

    let explicitJson = """
    {
      "language": "zh-Hans",
      "block_remote_images": false,
      "default_undo_window_secs": 5,
      "auto_copy_otp": false,
      "notifications_enabled": true,
      "temp_mail_domain": "temp.plume.local"
    }
    """.data(using: .utf8)!
    let explicit = try JSONDecoder().decode(AppSettings.self, from: explicitJson)
    #expect(explicit.language == "zh-Hans")
    #expect(explicit.blockRemoteImages == false)
}

@Test func appLanguageResolution() {
    #expect(AppLanguage.from(code: "system") == .system)
    #expect(AppLanguage.from(code: "zh-CN") == .zhHans)
    #expect(AppLanguage.from(code: "zh_Hans_CN") == .zhHans)
    #expect(AppLanguage.from(code: "en-US") == .en)

    #expect(AppLanguage.system.resolveLocaleCode(preferredLanguages: ["zh-Hans-CN", "en-US"]) == "zh-Hans")
    #expect(AppLanguage.system.resolveLocaleCode(preferredLanguages: ["zh-CN"]) == "zh-Hans")
    #expect(AppLanguage.system.resolveLocaleCode(preferredLanguages: ["zh"]) == "zh-Hans")
    #expect(AppLanguage.system.resolveLocaleCode(preferredLanguages: ["en-US", "zh-Hans-CN"]) == "en")
    #expect(AppLanguage.system.resolveLocaleCode(preferredLanguages: ["fr-FR"]) == "en")

    #expect(AppLanguage.zhHans.resolveLocaleCode(preferredLanguages: ["en-US"]) == "zh-Hans")
    #expect(AppLanguage.en.resolveLocaleCode(preferredLanguages: ["zh-Hans-CN"]) == "en")
}

@Test func localizationKeyParityAndFormatSpecifiers() throws {
    let en = try #require(L10n.allStrings(for: "en"))
    let zh = try #require(L10n.allStrings(for: "zh-Hans"))

    #expect(en.count > 100)
    #expect(zh.count == en.count)

    let enKeys = Set(en.keys)
    let zhKeys = Set(zh.keys)
    let missingInZh = enKeys.subtracting(zhKeys).sorted()
    let extraInZh = zhKeys.subtracting(enKeys).sorted()
    #expect(missingInZh.isEmpty, "Missing in zh-Hans: \(missingInZh)")
    #expect(extraInZh.isEmpty, "Extra in zh-Hans: \(extraInZh)")

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in enKeys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

        let enMatches = placeholderRegex.numberOfMatches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.numberOfMatches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches == zhMatches, "Placeholder count mismatch for \(key): en=\(enMatches), zh=\(zhMatches)")
    }

    for locale in AppLanguage.supportedLocaleCodes {
        for sf in SmartFolder.allCases {
            let title = sf.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("smart_folder."), "Unresolved smart folder \(sf) for \(locale)")
        }
        for color in AccountColor.allCases {
            let title = color.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("color."), "Unresolved color \(color) for \(locale)")
        }
        for proto in AccountProtocol.allCases {
            let title = proto.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("protocol."), "Unresolved protocol \(proto) for \(locale)")
        }
        for status in OutboxStatus.allCases {
            let title = status.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("outbox.status."), "Unresolved status \(status) for \(locale)")
        }
        for special: SpecialUse in [.inbox, .sent, .drafts, .archive, .trash, .junk, .all, .flagged] {
            let title = try #require(special.localizedTitle(localeCode: locale))
            #expect(!title.hasPrefix("folder.special."), "Unresolved special use \(special) for \(locale)")
        }
        #expect(SpecialUse.custom.localizedTitle(localeCode: locale) == nil)
        for engine in TranslationEngine.allCases {
            let title = engine.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("translation.engine."), "Unresolved engine \(engine) for \(locale)")
        }
        for mode in TranslationDisplayMode.allCases {
            let title = mode.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("translation.mode."), "Unresolved mode \(mode) for \(locale)")
        }
    }
}

@Test func translationHelpersWorkCleanly() {
    let plainParagraphs = EmailTranslationHelper.extractParagraphs(
        textBody: "First paragraph.\r\n\r\nSecond paragraph.\n\nThird line."
    )
    #expect(plainParagraphs == ["First paragraph.", "Second paragraph.", "Third line."])

    let htmlParagraphs = EmailTranslationHelper.extractParagraphs(
        textBody: "",
        fallbackHTML: "<style>.x{}</style><p>Hello &amp; welcome</p><p>Second &lt;block&gt;</p>"
    )
    #expect(htmlParagraphs == ["Hello & welcome", "Second <block>"])

    #expect(EmailTranslationHelper.smartTargetLanguage(for: "Please verify your device sign in attempt.", preferredDefault: .en) == .zhHans)
    #expect(EmailTranslationHelper.smartTargetLanguage(for: "您好，请确认今天下午四点的评审会议时间。", preferredDefault: .zhHans) == .en)

    let pairedExact = EmailTranslationHelper.pairParagraphs(
        originals: ["Hello", "Goodbye"],
        translatedBody: "你好\n\n再见"
    )
    #expect(pairedExact.count == 2)
    #expect(pairedExact[0].original == "Hello" && pairedExact[0].translated == "你好")
    #expect(pairedExact[1].original == "Goodbye" && pairedExact[1].translated == "再见")

    let pairedCollapsed = EmailTranslationHelper.pairParagraphs(
        originals: ["Line one", "Line two"],
        translatedBody: "第一行和第二行"
    )
    #expect(pairedCollapsed.count == 1)
    #expect(pairedCollapsed[0].original.contains("Line one") && pairedCollapsed[0].original.contains("Line two"))
    #expect(pairedCollapsed[0].translated == "第一行和第二行")
}

@Test func accountOnboardingHelpersWorkCleanly() {
    let presets = [
        ProviderPreset(
            id: "gmail", name: "Gmail", domains: ["gmail.com", "googlemail.com"],
            protocolType: .imapSmtp, imapHost: "imap.gmail.com", imapPort: 993, imapTls: true,
            smtpHost: "smtp.gmail.com", smtpPort: 465, smtpTls: true, smtpStarttls: false,
            supportsOauth2: true, oauthProvider: "google", authHint: "", suggestedColor: .blue
        ),
        ProviderPreset(
            id: "qq", name: "QQ Mail", domains: ["qq.com", "foxmail.com"],
            protocolType: .imapSmtp, imapHost: "imap.qq.com", imapPort: 993, imapTls: true,
            smtpHost: "smtp.qq.com", smtpPort: 465, smtpTls: true, smtpStarttls: false,
            supportsOauth2: false, oauthProvider: nil, authHint: "", suggestedColor: .green
        ),
        ProviderPreset(
            id: "linuxdo", name: "LINUX DO Mail", domains: ["linux.do"],
            protocolType: .imapSmtp, imapHost: "mail.linux.do", imapPort: 993, imapTls: true,
            smtpHost: "mail.linux.do", smtpPort: 465, smtpTls: true, smtpStarttls: false,
            supportsOauth2: false, oauthProvider: nil, authHint: "", suggestedColor: .amber
        ),
    ]

    #expect(AccountOnboardingHelper.detectPreset(forEmail: "Alice@Foxmail.com", in: presets)?.id == "qq")
    #expect(AccountOnboardingHelper.detectPreset(forEmail: "dev@gmail.com", in: presets)?.id == "gmail")
    #expect(AccountOnboardingHelper.detectPreset(forEmail: "user@linux.do", in: presets)?.id == "linuxdo")
    #expect(AccountOnboardingHelper.detectPreset(forEmail: "hello@custom.org", in: presets) == nil)

    let id1 = AccountOnboardingHelper.generateAccountId(email: "jiabin@qq.com", existingIds: [])
    #expect(id1 == "jiabin-qq")
    let id2 = AccountOnboardingHelper.generateAccountId(email: "jiabin@qq.com", existingIds: ["jiabin-qq"])
    #expect(id2 == "jiabin-qq-2")

    let authErr = AccountOnboardingHelper.friendlyErrorMessage(rawError: "535 Authentication failed", presetId: "qq", localeCode: "zh-Hans")
    #expect(authErr.contains("授权码"))
    let proxyErr = AccountOnboardingHelper.friendlyErrorMessage(rawError: "Connection timed out", presetId: "gmail", localeCode: "zh-Hans")
    #expect(proxyErr.contains("代理"))
    let tlsErr = AccountOnboardingHelper.friendlyErrorMessage(rawError: "TLS handshake error", presetId: "custom", localeCode: "en")
    #expect(tlsErr.contains("TLS"))

    #expect(AccountOnboardingHelper.isValidEmail("user@linux.do"))
    #expect(AccountOnboardingHelper.isValidEmail("alice.smith+tag@company.co.uk"))
    #expect(!AccountOnboardingHelper.isValidEmail(""))
    #expect(!AccountOnboardingHelper.isValidEmail("invalid"))
    #expect(!AccountOnboardingHelper.isValidEmail("foo@"))
    #expect(!AccountOnboardingHelper.isValidEmail("foo@bar"))
    #expect(!AccountOnboardingHelper.isValidEmail("foo bar@example.com"))

    for pid in ["gmail", "outlook", "icloud", "qq", "exmail", "linuxdo", "netease163", "netease126", "alimail", "fastmail", "custom"] {
        let p = AccountOnboardingHelper.profile(for: pid)
        #expect(p.shortBadgeText != nil || p.symbolName != nil)
        #expect(!L10n.string(p.secretLabelKey, localeCode: "zh-Hans").hasPrefix("onboarding."))
        #expect(!L10n.string(p.secretLabelKey, localeCode: "en").hasPrefix("onboarding."))
    }
}
