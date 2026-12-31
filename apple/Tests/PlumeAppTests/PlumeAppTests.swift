import Darwin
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
    #expect(legacy.imapIdleEnabled == true)
    #expect(legacy.backgroundSyncIntervalSecs == 60)

    let explicitJson = """
    {
      "language": "zh-Hans",
      "block_remote_images": false,
      "default_undo_window_secs": 5,
      "auto_copy_otp": false,
      "notifications_enabled": true,
      "imap_idle_enabled": false,
      "background_sync_interval_secs": 180,
      "temp_mail_domain": "temp.plume.local"
    }
    """.data(using: .utf8)!
    let explicit = try JSONDecoder().decode(AppSettings.self, from: explicitJson)
    #expect(explicit.language == "zh-Hans")
    #expect(explicit.imapIdleEnabled == false)
    #expect(explicit.backgroundSyncIntervalSecs == 180)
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
        for appearance in AppAppearance.allCases {
            let title = appearance.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("appearance."), "Unresolved appearance \(appearance) for \(locale)")
        }
        for density in ListDensity.allCases {
            let title = density.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("density."), "Unresolved density \(density) for \(locale)")
        }
        for group in MessageDateGroup.allCases {
            let title = group.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("date_group."), "Unresolved date group \(group) for \(locale)")
        }
        for style in ComposePolishStyle.allCases {
            let title = style.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("compose.polish.style."), "Unresolved polish style \(style) for \(locale)")
        }
        for category in MailCategory.allCases {
            let title = category.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("triage.category."), "Unresolved triage category \(category) for \(locale)")
            let badge = category.shortBadgeTitle(localeCode: locale)
            #expect(!badge.hasPrefix("triage.badge."), "Unresolved triage badge \(category) for \(locale)")
        }
        for filter in InboxTriageFilter.allCases {
            let title = filter.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("triage.filter."), "Unresolved triage filter \(filter) for \(locale)")
        }
        for mode in RuleMatchMode.allCases {
            let title = mode.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("rules.match_mode."), "Unresolved rule match mode \(mode) for \(locale)")
        }
        for field in RuleConditionField.allCases {
            let title = field.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("rules.field."), "Unresolved rule field \(field) for \(locale)")
        }
        for op in RuleConditionOp.allCases {
            let title = op.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("rules.op."), "Unresolved rule op \(op) for \(locale)")
        }
        for kind in RuleActionKind.allCases {
            let title = kind.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("rules.action."), "Unresolved rule action \(kind) for \(locale)")
        }
        for authStatus in AuthCheckStatus.allCases {
            let title = authStatus.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("security.auth.status."), "Unresolved auth status \(authStatus) for \(locale)")
        }
        for signalKind in SecuritySignalKind.allCases {
            let desc = signalKind.localizedDescription(localeCode: locale)
            #expect(!desc.hasPrefix("security.signal."), "Unresolved security signal \(signalKind) for \(locale)")
        }
        for mode in BriefingDrawerMode.allCases {
            let key = "briefing.tab.\(mode.rawValue)"
            #expect(en[key] != nil, "Missing EN key \(key)")
            #expect(zh[key] != nil, "Missing ZH key \(key)")
            let title = mode.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("briefing.tab."), "Unresolved briefing tab \(mode) for \(locale)")
        }
    }
    #expect(AppAppearance.from(code: "dark") == .dark)
    #expect(AppAppearance.from(code: "LIGHT") == .light)
    #expect(AppAppearance.from(code: "system") == .system)
    #expect(AppAppearance.from(code: "unknown") == .system)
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

    #expect(
        AccountOnboardingHelper.suggestedPresetSwitch(
            forEmail: "496618601@qq.com",
            currentPresetId: "outlook",
            dismissedPresetId: nil,
            userEditedServer: false,
            in: presets
        )?.id == "qq"
    )
    #expect(
        AccountOnboardingHelper.suggestedPresetSwitch(
            forEmail: "496618601@qq.com",
            currentPresetId: "outlook",
            dismissedPresetId: "qq",
            userEditedServer: false,
            in: presets
        ) == nil
    )
    #expect(
        AccountOnboardingHelper.suggestedPresetSwitch(
            forEmail: "496618601@qq.com",
            currentPresetId: "outlook",
            dismissedPresetId: nil,
            userEditedServer: true,
            in: presets
        ) == nil
    )
    #expect(
        AccountOnboardingHelper.suggestedPresetSwitch(
            forEmail: "496618601@qq.com",
            currentPresetId: "qq",
            dismissedPresetId: nil,
            userEditedServer: false,
            in: presets
        ) == nil
    )
    #expect(
        AccountOnboardingHelper.suggestedPresetSwitch(
            forEmail: "hello@custom.org",
            currentPresetId: "outlook",
            dismissedPresetId: nil,
            userEditedServer: false,
            in: presets
        ) == nil
    )

    let id1 = AccountOnboardingHelper.generateAccountId(email: "jiabin@qq.com", existingIds: [])
    #expect(id1 == "jiabin-qq")
    let id2 = AccountOnboardingHelper.generateAccountId(email: "jiabin@qq.com", existingIds: ["jiabin-qq"])
    #expect(id2 == "jiabin-qq-2")

    let authErr = AccountOnboardingHelper.friendlyErrorMessage(rawError: "535 Authentication failed", presetId: "qq", localeCode: "zh-Hans")
    #expect(authErr.contains("授权码"))
    let outlookAuthErr = AccountOnboardingHelper.friendlyErrorMessage(rawError: "401 Unauthorized", presetId: "outlook", localeCode: "zh-Hans")
    #expect(outlookAuthErr.contains("Azure"))
    #expect(!outlookAuthErr.contains("授权码"))
    #expect(AccountOnboardingHelper.profile(for: "outlook").helpURL?.host == "portal.azure.com")
    #expect(AccountOnboardingHelper.profile(for: "linuxdo").helpURL?.host == "webmail.linux.do")
    #expect(AccountOnboardingHelper.profile(for: "linuxdo").recommendsProxyHint == true)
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

    for pid in ["gmail", "outlook", "icloud", "qq", "exmail", "linuxdo", "netease163", "netease126", "alimail", "custom"] {
        let p = AccountOnboardingHelper.profile(for: pid)
        #expect(p.shortBadgeText != nil || p.symbolName != nil)
        #expect(!L10n.string(p.secretLabelKey, localeCode: "zh-Hans").hasPrefix("onboarding."))
        #expect(!L10n.string(p.secretLabelKey, localeCode: "en").hasPrefix("onboarding."))
        if pid == "custom" {
            #expect(AccountOnboardingHelper.providerIconURL(for: pid) == nil)
        } else {
            #expect(AccountOnboardingHelper.providerIconURL(for: pid) != nil)
        }
    }

    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "fjiabinc@gmail.com", protocolType: .imapSmtp) == "gmail")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "fjiabinc@hotmail.com", protocolType: .microsoftGraph) == "outlook")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "fjiabinc@outlook.com", protocolType: .imapSmtp) == "outlook")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "496618601@qq.com", protocolType: .microsoftGraph) == "outlook")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "fjiabinc@qq.com", protocolType: .imapSmtp) == "qq")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "fjiabinc@icloud.com", protocolType: .imapSmtp) == "icloud")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "fjiabinc@linux.do", protocolType: .imapSmtp) == "linuxdo")
    #expect(AccountOnboardingHelper.providerPresetId(forEmail: "jiabin@studio.example.com", protocolType: .imapSmtp) == nil)
}

@Test func launchOptionsParsingWorksCleanly() {
    let cli = PlumeLaunchOptions.parse(
        arguments: [
            "PlumeApp", "--demo", "--lang", "zh-Hans", "--appearance", "dark",
            "--view", "otp", "--open-settings", "connection",
            "--open-compose", "--open-palette", "--open-translation", "--open-ai",
            "--density", "compact",
        ],
        environment: [:]
    )
    #expect(cli.demoMode == true)
    #expect(cli.language == .zhHans)
    #expect(cli.appearance == .dark)
    #expect(cli.smartFolder == .verificationCodes)
    #expect(cli.openSettingsTab == "connection")
    #expect(cli.openCompose == true)
    #expect(cli.openPalette == true)
    #expect(cli.openTranslation == true)
    #expect(cli.openAi == true)
    #expect(cli.listDensity == .compact)

    let env = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: [
            "PLUME_DEMO": "1",
            "PLUME_LANG": "en",
            "PLUME_APPEARANCE": "light",
            "PLUME_VIEW": "tempmail",
            "PLUME_OPEN_SETTINGS": "AI",
            "PLUME_OPEN_COMPOSE": "1",
            "PLUME_OPEN_PALETTE": "1",
            "PLUME_OPEN_TRANSLATION": "1",
            "PLUME_OPEN_AI": "1",
            "PLUME_DENSITY": "comfortable",
        ]
    )
    #expect(env.demoMode == true)
    #expect(env.language == .en)
    #expect(env.appearance == .light)
    #expect(env.smartFolder == .tempMail)
    #expect(env.openSettingsTab == "ai")
    #expect(env.openCompose == true)
    #expect(env.openPalette == true)
    #expect(env.openTranslation == true)
    #expect(env.openAi == true)
    #expect(env.listDensity == .comfortable)

    let invalid = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--view", "nonexistent", "--open-settings", "unknown", "--density", "ultra"],
        environment: [:]
    )
    #expect(invalid.demoMode == false)
    #expect(invalid.smartFolder == nil)
    #expect(invalid.openSettingsTab == nil)
    #expect(invalid.openCompose == false)
    #expect(invalid.openPalette == false)
    #expect(invalid.openTranslation == false)
    #expect(invalid.openAi == false)
    #expect(invalid.listDensity == nil)
}

@Test func listDensityAndMessageDateGroupingWorkCleanly() {
    #expect(ListDensity.from(code: "compact") == .compact)
    #expect(ListDensity.from(code: "COMPACT") == .compact)
    #expect(ListDensity.from(code: "comfortable") == .comfortable)
    #expect(ListDensity.from(code: "unknown") == .comfortable)

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!

    func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    let now = utcDate(2026, 6, 15, 14) // Monday 14:00 UTC
    let futureSkew = utcDate(2026, 6, 15, 16)
    let todayMorning = utcDate(2026, 6, 15, 8)
    let yesterdayEvening = utcDate(2026, 6, 14, 21)
    let threeDaysAgo = utcDate(2026, 6, 12, 10)
    let sixDaysAgo = utcDate(2026, 6, 9, 0)
    let sevenDaysAgo = utcDate(2026, 6, 8, 23)
    let lastMonth = utcDate(2026, 5, 1, 9)

    #expect(MessageDateGroup.bucket(for: futureSkew, now: now, calendar: calendar) == .today)
    #expect(MessageDateGroup.bucket(for: todayMorning, now: now, calendar: calendar) == .today)
    #expect(MessageDateGroup.bucket(for: yesterdayEvening, now: now, calendar: calendar) == .yesterday)
    #expect(MessageDateGroup.bucket(for: threeDaysAgo, now: now, calendar: calendar) == .thisWeek)
    #expect(MessageDateGroup.bucket(for: sixDaysAgo, now: now, calendar: calendar) == .thisWeek)
    #expect(MessageDateGroup.bucket(for: sevenDaysAgo, now: now, calendar: calendar) == .earlier)
    #expect(MessageDateGroup.bucket(for: lastMonth, now: now, calendar: calendar) == .earlier)

    struct StubMsg: Sendable, Equatable {
        let id: String
        let date: Date
    }

    let items = [
        StubMsg(id: "a", date: todayMorning),
        StubMsg(id: "b", date: futureSkew),
        StubMsg(id: "c", date: threeDaysAgo),
        StubMsg(id: "d", date: lastMonth),
        StubMsg(id: "e", date: sevenDaysAgo),
    ]
    let sections = MessageDateGroup.groupItems(items, date: \.date, now: now, calendar: calendar)
    // Yesterday has no items, so it must be omitted; order preserved within sections
    #expect(sections.map(\.group) == [.today, .thisWeek, .earlier])
    #expect(sections[0].items.map(\.id) == ["a", "b"])
    #expect(sections[1].items.map(\.id) == ["c"])
    #expect(sections[2].items.map(\.id) == ["d", "e"])
}

@Test func htmlLayoutPreservingTranslationWorksCleanly() {
    let sampleHtml = """
    <style>div > p { color: #24292f; }</style>
    <!--[if mso]><table><tr><td>MSO Fallback</td></tr></table><![endif]-->
    <div class="card">
      <h2>Deploy Website to GitHub Pages: Some jobs were not successful</h2>
      <a class="btn" style="background:#2da44e;color:#fff" href="https://github.com/org/repo/actions/runs/1?email_source=notifications&amp;email_token=ABC">View workflow run</a>
      <table>
        <thead><tr><th>Status</th><th>Job</th></tr></thead>
        <tbody>
          <tr>
            <td><strong>Deploy Website / build</strong><br>Succeeded in 14 seconds</td>
            <td>1</td>
          </tr>
        </tbody>
      </table>
      <p>Release <code>v0.1.16</code> commit e8d9c87 at https://github.com/org/repo/actions/runs/1</p>
      <p>Click <a href="https://github.com/settings/notifications">here</a> to manage notifications.</p>
      <p>GitHub, Inc.</p>
    </div>
    """

    let prepared = EmailHtmlTranslator.prepare(html: sampleHtml)
    #expect(prepared.hasTranslatableContent)

    // Non-translatable items must NOT appear in uniqueTexts
    #expect(!prepared.uniqueTexts.contains(where: { $0.contains("div > p") }))
    #expect(!prepared.uniqueTexts.contains(where: { $0.contains("MSO Fallback") }))
    #expect(!prepared.uniqueTexts.contains("v0.1.16"))
    #expect(!prepared.uniqueTexts.contains("e8d9c87"))
    #expect(!prepared.uniqueTexts.contains("1"))
    #expect(!prepared.uniqueTexts.contains(where: { $0.contains("email_source=notifications") }))
    #expect(!prepared.uniqueTexts.contains(where: { $0.hasPrefix("https://") }))

    // Translatable texts must be extracted
    #expect(prepared.uniqueTexts.contains("View workflow run"))
    #expect(prepared.uniqueTexts.contains("Status"))
    #expect(prepared.uniqueTexts.contains("Succeeded in 14 seconds"))

    var translations: [Int: String] = [:]
    for (idx, text) in prepared.uniqueTexts.enumerated() {
        switch text {
        case "Deploy Website to GitHub Pages: Some jobs were not successful":
            translations[idx] = "将网站部署到 GitHub Pages：部分作业 <未成功> & 需检查"
        case "View workflow run":
            translations[idx] = "查看工作流运行"
        case "Status":
            translations[idx] = "状态"
        case "Job":
            translations[idx] = "作业"
        case "Deploy Website / build":
            translations[idx] = "部署网站 / 构建"
        case "Succeeded in 14 seconds":
            translations[idx] = "14 秒内成功"
        case "Click":
            translations[idx] = "点击"
        case "here":
            translations[idx] = "这里"
        case "to manage notifications.":
            translations[idx] = "以管理通知。"
        case "GitHub, Inc.":
            translations[idx] = "GitHub, Inc."
        default:
            translations[idx] = text
        }
    }

    let translated = prepared.renderTranslatedHtml(translations: translations)
    // Preserves style, MSO comment, button href/style, code, numeric cell
    #expect(translated.contains("<style>div > p { color: #24292f; }</style>"))
    #expect(translated.contains("<!--[if mso]><table><tr><td>MSO Fallback</td></tr></table><![endif]-->"))
    #expect(translated.contains("href=\"https://github.com/org/repo/actions/runs/1?email_source=notifications&amp;email_token=ABC\""))
    #expect(translated.contains(">查看工作流运行</a>"))
    #expect(translated.contains("<code>v0.1.16</code>"))
    #expect(translated.contains("<td>1</td>"))
    // Escapes < and & in translated text safely
    #expect(translated.contains("部分作业 &lt;未成功&gt; &amp; 需检查"))

    let bilingual = prepared.renderBilingualHtml(translations: translations)
    // Compact inline inside button <a> and table header <th>
    #expect(bilingual.contains("View workflow run<span class=\"plume-bi-tr-inline\"> · 查看工作流运行</span>"))
    #expect(bilingual.contains("Status<span class=\"plume-bi-tr-inline\"> · 状态</span>"))
    // Block bilingual wrapper for headings and <br>-separated cell lines
    #expect(bilingual.contains("<span class=\"plume-bi-tr-wrap\"><span class=\"plume-bi-tr-block\">14 秒内成功</span></span>"))
    // Inline flow sentence must NOT break mid-line with block wrapper
    #expect(bilingual.contains("Click<span class=\"plume-bi-tr-inline\"> · 点击</span> "))
    #expect(bilingual.contains("here<span class=\"plume-bi-tr-inline\"> · 这里</span>"))
    // Unchanged translation ("GitHub, Inc.") must NOT emit duplicate bilingual span
    #expect(bilingual.contains("<p>GitHub, Inc.</p>"))
}

@Test func aiConfigDualProtocolAndCliDecodingWorksCleanly() throws {
    // Legacy AiConfig JSON without new fields must decode cleanly with safe defaults
    let legacyJson = """
    {
      "enabled": true,
      "base_url": "https://sub2api.example.com/v1",
      "model": "gpt-4o-mini",
      "api_key_vault_id": "ai_api_key",
      "target_language": "zh-CN"
    }
    """.data(using: .utf8)!
    let legacy = try JSONDecoder().decode(AiConfig.self, from: legacyJson)
    #expect(legacy.enabled == true)
    #expect(legacy.backend == .api)
    #expect(legacy.apiProtocol == .auto)
    #expect(legacy.reasoningEffort == .defaultValue)
    #expect(legacy.cliPreset == .agy)
    #expect(legacy.cliProtocol == .acpFirst)
    #expect(legacy.cliTimeoutSecs == 90)
    #expect(legacy.outputLanguage == "follow_target")
    #expect(legacy.autoSummarize == false)

    // Full new AiConfig round-trip
    let modern = AiConfig(
        enabled: true,
        backend: .cli,
        apiProtocol: .responses,
        reasoningEffort: .xhigh,
        baseUrl: "https://api.openai.com/v1",
        model: "gpt-5.3-codex",
        apiKeyVaultId: "ai_api_key",
        cliPreset: .codex,
        cliProtocol: .acp,
        cliCommand: "/opt/homebrew/bin/codex",
        cliModel: "o3",
        cliTimeoutSecs: 120,
        targetLanguage: "zh-CN",
        outputLanguage: "zh-CN",
        autoSummarize: true,
        proxy: nil
    )
    let encoded = try JSONEncoder().encode(modern)
    let decoded = try JSONDecoder().decode(AiConfig.self, from: encoded)
    #expect(decoded == modern)

    for locale in AppLanguage.supportedLocaleCodes {
        for backend in AiBackend.allCases {
            #expect(!backend.localizedTitle(localeCode: locale).hasPrefix("settings.ai.backend."))
        }
        for proto in OpenAiProtocol.allCases {
            #expect(!proto.localizedTitle(localeCode: locale).hasPrefix("settings.ai.protocol."))
        }
        for effort in ReasoningEffort.allCases {
            #expect(!effort.localizedTitle(localeCode: locale).hasPrefix("settings.ai.reasoning."))
        }
        for preset in AiCliPreset.allCases {
            #expect(!preset.localizedTitle(localeCode: locale).hasPrefix("settings.ai.cli_preset."))
        }
        for cliProto in AiCliProtocol.allCases {
            #expect(!cliProto.localizedTitle(localeCode: locale).hasPrefix("settings.ai.cli_protocol."))
        }
        for outLang in AiOutputLanguage.allCases {
            #expect(!outLang.localizedTitle(localeCode: locale).hasPrefix("settings.ai.output_language."))
        }
    }
}

@Test func syncProgressEventDecodingAndDemoSyncingFlag() {
    let enrichedJSON = """
    {"type":"sync_progress","account_id":"acc-1","folder":"INBOX","synced":4,"folder_display_name":"Inbox","completed_folders":3,"total_folders":8,"phase":"syncing_folder"}
    """
    let enriched = DaemonEvent.decode(from: Data(enrichedJSON.utf8))
    if case let .syncProgress(accountId, folder, synced, displayName, completed, total, phase) = enriched {
        #expect(accountId == "acc-1")
        #expect(folder == "INBOX")
        #expect(synced == 4)
        #expect(displayName == "Inbox")
        #expect(completed == 3)
        #expect(total == 8)
        #expect(phase == "syncing_folder")
    } else {
        Issue.record("Expected enriched syncProgress event, got \(enriched)")
    }

    let legacyJSON = """
    {"type":"sync_progress","account_id":"acc-2","folder":"Sent","synced":1}
    """
    let legacy = DaemonEvent.decode(from: Data(legacyJSON.utf8))
    if case let .syncProgress(accountId, folder, synced, displayName, completed, total, phase) = legacy {
        #expect(accountId == "acc-2")
        #expect(folder == "Sent")
        #expect(synced == 1)
        #expect(displayName == nil)
        #expect(completed == nil)
        #expect(total == nil)
        #expect(phase == nil)
    } else {
        Issue.record("Expected legacy syncProgress event, got \(legacy)")
    }

    let opts = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--demo", "--demo-syncing"],
        environment: [:]
    )
    #expect(opts.demoMode == true)
    #expect(opts.demoSyncing == true)

    let envOpts = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: ["PLUME_DEMO_SYNCING": "1"]
    )
    #expect(envOpts.demoSyncing == true)
}

@Test func rfc5322RecipientParsingAndValidationWorkCleanly() {
    let named = AccountOnboardingHelper.parseRecipientAddress("Alice <alice@example.com>")
    #expect(named == EmailAddress(name: "Alice", address: "alice@example.com"))
    #expect(named.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let quoted = AccountOnboardingHelper.parseRecipientAddress(#""Alice Smith" <alice.smith@example.com>"#)
    #expect(quoted == EmailAddress(name: "Alice Smith", address: "alice.smith@example.com"))
    #expect(quoted.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let angleOnly = AccountOnboardingHelper.parseRecipientAddress("<bob@example.com>")
    #expect(angleOnly == EmailAddress(name: nil, address: "bob@example.com"))
    #expect(angleOnly.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let plain = AccountOnboardingHelper.parseRecipientAddress("bob@example.com")
    #expect(plain == EmailAddress(name: nil, address: "bob@example.com"))
    #expect(plain.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let empty = AccountOnboardingHelper.parseRecipientAddress("   ")
    #expect(empty == nil)

    let mixed = AccountOnboardingHelper.parseRecipientAddresses(
        "Alice <alice@example.com>, bob@example.com; \"Team Lead\" <lead@company.io>"
    )
    #expect(mixed == [
        EmailAddress(name: "Alice", address: "alice@example.com"),
        EmailAddress(name: nil, address: "bob@example.com"),
        EmailAddress(name: "Team Lead", address: "lead@company.io"),
    ])
    #expect(mixed.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) })

    let invalidCases = [
        "Alice <not-an-email>",
        "Alice <>",
        "Alice <alice@example.com> trailing",
        "plain-invalid",
    ]
    for raw in invalidCases {
        let parsed = AccountOnboardingHelper.parseRecipientAddress(raw)
        #expect(parsed != nil)
        #expect(parsed.map { AccountOnboardingHelper.isValidEmail($0.address) } == false)
    }

    let mixedWithInvalid = AccountOnboardingHelper.parseRecipientAddresses(
        "Alice <alice@example.com>, bad-recipient"
    )
    #expect(mixedWithInvalid.count == 2)
    #expect(!mixedWithInvalid.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) })
}

@Test func messageDateGroupedKeyboardNavigationFollowsVisualOrder() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!

    func utcTs(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Int64 {
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        return Int64(date.timeIntervalSince1970)
    }

    func makeSummary(id: String, dateTs: Int64) throws -> MessageSummary {
        let json = """
        {
          "id": "\(id)",
          "account_id": "acc",
          "folder_path": "INBOX",
          "uid": 1,
          "thread_id": "t-\(id)",
          "subject": "Subject \(id)",
          "from": {"name": "Sender", "address": "sender@example.com"},
          "to": [{"address": "me@example.com"}],
          "date_ts": \(dateTs),
          "snippet": "",
          "is_read": true,
          "is_starred": false,
          "is_draft": false,
          "has_attachments": false,
          "needs_reply": false
        }
        """
        return try JSONDecoder().decode(MessageSummary.self, from: Data(json.utf8))
    }

    let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 14))!
    // Intentionally out-of-bucket-order raw array: earlier, today-1, yesterday, today-2
    let messages = try [
        makeSummary(id: "earlier-1", dateTs: utcTs(2026, 5, 1, 9)),
        makeSummary(id: "today-1", dateTs: utcTs(2026, 6, 15, 10)),
        makeSummary(id: "yesterday-1", dateTs: utcTs(2026, 6, 14, 18)),
        makeSummary(id: "today-2", dateTs: utcTs(2026, 6, 15, 8)),
    ]

    // Visual order must be: today-1 -> today-2 -> yesterday-1 -> earlier-1
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: nil, delta: 1, now: now, calendar: calendar) == "today-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "today-1", delta: 1, now: now, calendar: calendar) == "today-2")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "today-2", delta: 1, now: now, calendar: calendar) == "yesterday-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "yesterday-1", delta: 1, now: now, calendar: calendar) == "earlier-1")
    // Clamps at bounds
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "earlier-1", delta: 1, now: now, calendar: calendar) == "earlier-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "earlier-1", delta: -1, now: now, calendar: calendar) == "yesterday-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "today-1", delta: -1, now: now, calendar: calendar) == "today-1")
    #expect(MessageDateGroup.steppedMessageId(in: [], currentId: nil, delta: 1, now: now, calendar: calendar) == nil)
}

@Test func searchResultsRespectUnreadOnlyFilter() throws {
    func makeSummary(id: String, isRead: Bool) throws -> MessageSummary {
        let json = """
        {
          "id": "\(id)",
          "account_id": "acc",
          "folder_path": "INBOX",
          "uid": 1,
          "thread_id": "t-\(id)",
          "subject": "Subject \(id)",
          "from": {"name": "Sender", "address": "sender@example.com"},
          "to": [{"address": "me@example.com"}],
          "date_ts": 1735276800,
          "snippet": "",
          "is_read": \(isRead ? "true" : "false"),
          "is_starred": false,
          "is_draft": false,
          "has_attachments": false,
          "needs_reply": false
        }
        """
        return try JSONDecoder().decode(MessageSummary.self, from: Data(json.utf8))
    }

    let results = try [
        makeSummary(id: "m1-read", isRead: true),
        makeSummary(id: "m2-unread", isRead: false),
        makeSummary(id: "m3-read", isRead: true),
        makeSummary(id: "m4-unread", isRead: false),
    ]

    // When unreadOnly is false, preserve all search results in original order
    #expect(MessageDateGroup.filterMessages(results, unreadOnly: false).map(\.id) == [
        "m1-read", "m2-unread", "m3-read", "m4-unread",
    ])
    // When unreadOnly is true, keep only unread messages in original order
    #expect(MessageDateGroup.filterMessages(results, unreadOnly: true).map(\.id) == [
        "m2-unread", "m4-unread",
    ])
    #expect(MessageDateGroup.filterMessages([], unreadOnly: true).isEmpty)
}

@Test func tempAliasExpiryStateClassificationWorksCleanly() {
    let now: Int64 = 1_735_276_800
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now - 10, nowTs: now) == .expired)
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now, nowTs: now) == .expired)
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now + 45, nowTs: now) == .expiringSoon(remainingSeconds: 60))
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now + 300, nowTs: now) == .expiringSoon(remainingSeconds: 300))
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now + 599, nowTs: now) == .expiringSoon(remainingSeconds: 599))
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now + 600, nowTs: now) == .active(remainingSeconds: 600))
    #expect(TempAliasExpiryState.evaluate(expiresAtTs: now + 3600, nowTs: now) == .active(remainingSeconds: 3600))
}

@Test func localizationHasNoOrphanedKeys() throws {
    let en = try #require(L10n.allStrings(for: "en"))
    let testsFileURL = URL(fileURLWithPath: #filePath)
    let appleRoot = testsFileURL
        .deletingLastPathComponent() // PlumeAppTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // apple
    let sourcesDir = appleRoot.appendingPathComponent("Sources", isDirectory: true)

    var allSwiftSource = ""
    if let enumerator = FileManager.default.enumerator(
        at: sourcesDir,
        includingPropertiesForKeys: nil
    ) {
        for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
            if let text = try? String(contentsOf: fileURL, encoding: .utf8) {
                allSwiftSource.append(text)
                allSwiftSource.append("\n")
            }
        }
    }
    #expect(!allSwiftSource.isEmpty, "Failed to scan Swift sources under \(sourcesDir.path)")

    let dynamicPrefixes = [
        "appearance.",
        "smart_folder.",
        "folder.special.",
        "color.",
        "protocol.",
        "outbox.status.",
        "preset.",
        "translation.engine.",
        "translation.mode.",
        "settings.notifications.status.",
        "settings.otp.accessibility.",
        "settings.ai.protocol.",
        "settings.ai.reasoning.",
        "settings.ai.cli_preset.",
        "settings.ai.cli_protocol.",
        "settings.ai.backend.",
        "settings.ai.output_language.",
        "density.",
        "date_group.",
        "onboarding.",
        "ai.draft_intent.",
        "compose.polish.style.",
        "triage.category.",
        "triage.badge.",
        "triage.filter.",
        "subscriptions.filter.",
        "rules.match_mode.",
        "rules.field.",
        "rules.op.",
        "rules.action.",
        "security.auth.status.",
        "security.signal.",
        "attachments.category.",
        "briefing.tab.",
        "reader.width.",
        "reader.mark_read.",
        "calendar.recurrence.",
    ]

    // Single-pass O(N) UTF-8 extraction of quoted key-like literals ("foo.bar_baz")
    // including literals nested inside Swift string interpolation ("\(store.l("key"))"),
    // replacing 1,150+ O(N) Unicode grapheme String.contains scans across ~1.2 MB of source.
    var usedLiterals = Set<String>()
    usedLiterals.reserveCapacity(4096)
    let utf8 = Array(allSwiftSource.utf8)
    @inline(__always)
    func isKeyByte(_ b: UInt8) -> Bool {
        (b >= 0x61 && b <= 0x7A) // a-z
            || (b >= 0x41 && b <= 0x5A) // A-Z
            || (b >= 0x30 && b <= 0x39) // 0-9
            || b == 0x2E // .
            || b == 0x5F // _
            || b == 0x2D // -
    }
    var i = 0
    while i < utf8.count {
        if utf8[i] == 0x22 { // '"'
            let start = i + 1
            var j = start
            while j < utf8.count && (j - start) <= 128 && isKeyByte(utf8[j]) {
                j += 1
            }
            if j > start && j < utf8.count && utf8[j] == 0x22 {
                if let literal = String(bytes: utf8[start..<j], encoding: .utf8) {
                    usedLiterals.insert(literal)
                }
                i = j + 1
                continue
            }
        }
        i += 1
    }

    let orphaned = en.keys.sorted().filter { key in
        if dynamicPrefixes.contains(where: { key.hasPrefix($0) }) {
            return false
        }
        return !usedLiterals.contains(key)
    }
    #expect(orphaned.isEmpty, "Orphaned localization keys (\(orphaned.count)): \(orphaned)")
}

@Test func darkModeHtmlAdapterFixesDarkTextAndWhiteBoxesWhilePreservingBrandButtons() {
    let appleLikeHtml = """
    <style>
      .headline { color: #333333; }
      .footer { background-color: #f5f5f7; color: #6e6e73; }
      .brand-link { color: #0070c9; }
    </style>
    <table bgcolor="#ffffff" style="background: #ffffff;">
      <tr>
        <td>
          <h1 style="color: #1d1d1f; font-size: 26px;">已为你的 Apple 账户生成 App 专用密码</h1>
          <p style="color: rgb(51, 51, 51);">你的 Apple 账户已生成密码。</p>
          <a href="https://apple.com" style="background-color: #2da44e; color: #ffffff;">View</a>
        </td>
      </tr>
      <tr bgcolor="#f5f5f7" style="background-color: rgb(245, 245, 247);">
        <td style="color: #555555;">Apple 账户 | 支持 | 隐私政策</td>
      </tr>
    </table>
    """

    let adapted = EmailDarkModeAdapter.adaptHTMLForDarkMode(appleLikeHtml)

    // Near-black/dark-gray neutral text must be lifted for dark-mode legibility
    #expect(!adapted.contains("#1d1d1f"))
    #expect(!adapted.contains("#333333"))
    #expect(!adapted.contains("rgb(51, 51, 51)"))
    #expect(!adapted.contains("#555555"))
    #expect(adapted.contains("#E8EAF0"))

    // Near-white / light-gray neutral backgrounds (both CSS and bgcolor) must be neutralized
    #expect(!adapted.contains("bgcolor=\"#ffffff\""))
    #expect(!adapted.contains("bgcolor=\"#f5f5f7\""))
    #expect(!adapted.contains("background: #ffffff"))
    #expect(!adapted.contains("background-color: #f5f5f7"))
    #expect(!adapted.contains("rgb(245, 245, 247)"))

    // Saturated brand colors (links & green CTA button with white text) must be preserved
    #expect(adapted.contains("#0070c9"))
    #expect(adapted.contains("#2da44e"))
    #expect(adapted.contains("color: #ffffff"))
}

@Test func smartTargetLanguageHandlesDirtyHtmlCommentsAndMixedChineseBrandText() {
    let dirtyGoogleChineseEmail = """
    您与 “X” 共享了一些 Google 账号数据
    掌控您的 Google 账号数据
    fjiabinc@gmail.com
    <!--[if !mso]><!-->
    <table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="background-color:#ffffff;font-family:Roboto,Arial,sans-serif;">
      <tr><td align="center"><a href="https://myaccount.google.com/permissions?utm_source=google-account&utm_medium=email">Manage permissions</a></td></tr>
    </table>
    <!--<![endif]-->
    """

    // Must recognize Chinese despite heavy English HTML/MSO markup and route zh-Hans default -> en
    #expect(EmailTranslationHelper.detectSourceLanguageIdentifier(for: dirtyGoogleChineseEmail) == "zh-Hans")
    #expect(
        EmailTranslationHelper.smartTargetLanguage(
            for: dirtyGoogleChineseEmail,
            preferredDefault: .zhHans
        ) == .en
    )

    // Clean English email still routes to zh-Hans
    let englishEmail = "A week in. One idea worth trying before you close the tab. Hi, a week ago you signed up for Composio."
    #expect(EmailTranslationHelper.detectSourceLanguageIdentifier(for: englishEmail) == "en")
    #expect(
        EmailTranslationHelper.smartTargetLanguage(
            for: englishEmail,
            preferredDefault: .zhHans
        ) == .zhHans
    )
}

@Test func aiHtmlSegmentCodecRoundTripsAndPreservesHtmlLayout() {
    let segments = [
        "CI: All jobs were cancelled",
        "View workflow run",
        "Status",
        "Job",
        "Line 1\nLine 2",
    ]
    let chunks = EmailHtmlTranslator.encodeAiSegmentChunks(
        uniqueTexts: segments,
        maxSegmentsPerChunk: 3,
        maxCharsPerChunk: 500
    )
    #expect(chunks.count == 2)
    #expect(chunks[0].indices == [0, 1, 2])
    #expect(chunks[0].payload.contains("[SEG 0] CI: All jobs were cancelled"))
    #expect(chunks[0].payload.contains("[SEG 1] View workflow run"))
    #expect(chunks[0].payload.contains("[SEG 2] Status"))
    #expect(chunks[1].indices == [3, 4])
    #expect(chunks[1].payload.contains("[SEG 3] Job"))
    #expect(chunks[1].payload.contains("[SEG 4] Line 1\nLine 2"))

    // Decode well-formed and slightly varied AI responses (colon, multiline, leading spaces)
    let aiResponseChunk0 = """
    [SEG 0] CI：所有作业已取消
    [SEG 1]: 查看工作流运行
      [SEG 2] 状态
    """
    let aiResponseChunk1 = """
    [SEG 3] 作业
    [SEG 4] 第一行
    第二行
    """

    var map: [Int: String] = [:]
    for (idx, text) in EmailHtmlTranslator.decodeAiSegmentPayload(aiResponseChunk0, allowedIndices: Set(chunks[0].indices)) {
        map[idx] = text
    }
    for (idx, text) in EmailHtmlTranslator.decodeAiSegmentPayload(aiResponseChunk1, allowedIndices: Set(chunks[1].indices)) {
        map[idx] = text
    }

    #expect(map[0] == "CI：所有作业已取消")
    #expect(map[1] == "查看工作流运行")
    #expect(map[2] == "状态")
    #expect(map[3] == "作业")
    #expect(map[4] == "第一行\n第二行")
}

@Test func emailTranslationResultCodableRoundTripPreservesHtmlAndParagraphs() throws {
    let original = EmailTranslationResult(
        messageId: "acc1:INBOX:99",
        engine: .ai,
        sourceLanguageCode: "en",
        targetLanguage: .zhHans,
        translatedSubject: "部署通知",
        paragraphs: [
            TranslatedParagraph(id: 0, original: "Build succeeded.", translated: "构建成功。"),
        ],
        translatedHtml: "<div>构建成功。</div>",
        bilingualHtml: "<div>Build succeeded.<span class=\"plume-bi-tr-wrap\">构建成功。</span></div>"
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(EmailTranslationResult.self, from: data)
    #expect(decoded == original)
}

@Test func autoTranslateForeignEmailDetectionMatchesOnlyForeignProse() {
    let englishMail = "Hi team, we moved the release review to Thursday afternoon. Please confirm your availability."
    let japaneseMail = "お疲れ様です。明日の会議資料を添付しましたのでご確認ください。"
    let chineseMail = "你好，明天的产品评审会已调整至下午三点，请准时参加。"
    let traditionalChineseMail = "您好，這是您本月的帳單明細，請於本週五前確認。"
    let numericOnly = "123456 https://example.com"

    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: englishMail, nativeTarget: .zhHans) == true)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: japaneseMail, nativeTarget: .zhHans) == true)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: chineseMail, nativeTarget: .zhHans) == false)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: traditionalChineseMail, nativeTarget: .zhHans) == false)

    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: chineseMail, nativeTarget: .en) == true)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: englishMail, nativeTarget: .en) == false)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: numericOnly, nativeTarget: .zhHans) == false)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: "", nativeTarget: .zhHans) == false)
}

@Test func aiTodoSnoozeDateParserHandlesChineseEnglishAndFallbackHints() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    // Monday, 2026-06-15 10:00 UTC
    let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0))!

    func expected(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour, minute: minute))!
    }

    // Today with explicit clock time
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "今天 18:00", now: now, calendar: calendar) == expected(15, 18, 0))
    // Past clock time today rolls to tomorrow
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "今天 08:30", now: now, calendar: calendar) == expected(16, 8, 30))
    // Tomorrow default 09:00 and explicit clock
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "明天", now: now, calendar: calendar) == expected(16, 9, 0))
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "Tomorrow 2:30 PM", now: now, calendar: calendar) == expected(16, 14, 30))
    // Relative hours
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "in 3 hours", now: now, calendar: calendar) == expected(15, 13, 0))
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "2小时后", now: now, calendar: calendar) == expected(15, 12, 0))
    // Weekday (2026-06-15 is Monday -> Thursday is 2026-06-18)
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "本周四 15:00", now: now, calendar: calendar) == expected(18, 15, 0))
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "Friday", now: now, calendar: calendar) == expected(19, 9, 0))
    // ISO date
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "2026-06-22", now: now, calendar: calendar) == expected(22, 9, 0))
    // Fallback when nil / unrecognized: before 17:00 -> now + 2h; after 17:00 -> tomorrow 09:00
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: nil, now: now, calendar: calendar) == expected(15, 12, 0))
    let eveningNow = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 19, minute: 0))!
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "ASAP", now: eveningNow, calendar: calendar) == expected(16, 9, 0))
}

@Test func translationModeCycleAndDraftIntentPresetsWorkCleanly() {
    #expect(TranslationDisplayMode.translated.nextCycledMode == .bilingual)
    #expect(TranslationDisplayMode.bilingual.nextCycledMode == .original)
    #expect(TranslationDisplayMode.original.nextCycledMode == .translated)

    for locale in AppLanguage.supportedLocaleCodes {
        for preset in AiDraftIntentPreset.allCases {
            #expect(!preset.localizedTitle(localeCode: locale).hasPrefix("ai.draft_intent."))
        }
    }
    #expect(AiDraftIntentPreset.confirm.instructionPrompt != nil)
    #expect(AiDraftIntentPreset.reschedule.instructionPrompt != nil)
    #expect(AiDraftIntentPreset.decline.instructionPrompt != nil)
    #expect(AiDraftIntentPreset.auto.instructionPrompt == nil)
}

@Test func plumeApiClientUnixSocketRoundTripsTranslationCacheAndDraftReplyInstruction() async throws {
    let sockPath = "/tmp/plume-client-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
        var cache: [String: String] = [:]
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<3 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String,
                  let params = reqObj["params"] as? [String: Any] else {
                continue
            }
            box.requests.append(reqObj)

            let resultObj: [String: Any]
            switch method {
            case "translation.cache_set":
                if let k = params["key"] as? String, let v = params["content_json"] as? String {
                    box.cache[k] = v
                }
                resultObj = ["ok": true]
            case "translation.cache_get":
                let k = params["key"] as? String ?? ""
                resultObj = ["content_json": box.cache[k] ?? NSNull()]
            case "ai.draft_reply":
                let instr = params["instruction"] as? String ?? ""
                resultObj = [
                    "subject": "Re: Launch Sync",
                    "body": "Drafted with: \(instr)",
                ]
            default:
                resultObj = [:]
            }
            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let cacheKey = "acc:INBOX:7|ai|zh-Hans"
    let payload = #"{"translatedSubject":"测试"}"#

    try await client.setTranslationCache(key: cacheKey, contentJson: payload)
    let fetched = try await client.getTranslationCache(key: cacheKey)
    #expect(fetched == payload)

    let draft = try await client.aiDraftReply(
        messageId: "acc:INBOX:7",
        instruction: "接受邀请并询问议程",
        outputLanguage: "zh-CN"
    )
    #expect(draft.subject == "Re: Launch Sync")
    #expect(draft.body == "Drafted with: 接受邀请并询问议程")

    await serverTask.value
    #expect(box.requests.count == 3)
    let draftParams = box.requests[2]["params"] as? [String: Any]
    #expect(draftParams?["message_id"] as? String == "acc:INBOX:7")
    #expect(draftParams?["instruction"] as? String == "接受邀请并询问议程")
    #expect(draftParams?["output_language"] as? String == "zh-CN")
}

@Test func senderPreferenceResolverFollowsStrictPrecedenceMatrix() throws {
    let englishNewsletter = "This week in Swift: concurrency improvements, package manager updates, and release notes."
    let chineseEmail = "你好，明天的产品评审会已调整至下午三点，请准时参加。"

    // 1. Codable round-trip with snake_case JSON keys
    let rawJson = """
    {
      "sender_addr": "news@swift.org",
      "auto_translate": true,
      "display_mode": "bilingual",
      "engine": "ai",
      "force_light_paper": true,
      "updated_at_ts": 1735276800
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(SenderPreference.self, from: rawJson)
    #expect(decoded.id == "news@swift.org")
    #expect(decoded.senderAddr == "news@swift.org")
    #expect(decoded.autoTranslate == true)
    #expect(decoded.displayMode == "bilingual")
    #expect(decoded.engine == "ai")
    #expect(decoded.forceLightPaper == true)
    #expect(decoded.updatedAtTs == 1_735_276_800)

    // 2. Always translate (sender override = true) overrides globalAutoTranslateForeign = false
    let alwaysPref = SenderPreference(
        senderAddr: "news@swift.org",
        autoTranslate: true,
        displayMode: "bilingual",
        engine: "ai",
        forceLightPaper: true
    )
    let resolvedAlways = SenderPreferenceResolver.resolve(
        senderPreference: alwaysPref,
        globalAutoTranslateForeign: false,
        globalEngine: .system,
        textSample: englishNewsletter,
        nativeTarget: .zhHans
    )
    #expect(resolvedAlways.shouldAutoTranslate == true)
    #expect(resolvedAlways.targetLanguage == .zhHans)
    #expect(resolvedAlways.engine == .ai)
    #expect(resolvedAlways.displayMode == .bilingual)
    #expect(resolvedAlways.forceLightPaper == true)

    // 3. Never translate (sender override = false) overrides globalAutoTranslateForeign = true
    let neverPref = SenderPreference(
        senderAddr: "alerts@github.com",
        autoTranslate: false,
        displayMode: nil,
        engine: nil,
        forceLightPaper: false
    )
    let resolvedNever = SenderPreferenceResolver.resolve(
        senderPreference: neverPref,
        globalAutoTranslateForeign: true,
        globalEngine: .ai,
        textSample: englishNewsletter,
        nativeTarget: .zhHans
    )
    #expect(resolvedNever.shouldAutoTranslate == false)
    #expect(resolvedNever.engine == .ai)
    #expect(resolvedNever.displayMode == .translated)
    #expect(resolvedNever.forceLightPaper == false)

    // 4. Inherit global (senderPreference = nil or autoTranslate = nil): translates foreign, skips native
    let resolvedInheritForeign = SenderPreferenceResolver.resolve(
        senderPreference: nil,
        globalAutoTranslateForeign: true,
        globalEngine: .system,
        textSample: englishNewsletter,
        nativeTarget: .zhHans
    )
    #expect(resolvedInheritForeign.shouldAutoTranslate == true)
    #expect(resolvedInheritForeign.targetLanguage == .zhHans)
    #expect(resolvedInheritForeign.engine == .system)
    #expect(resolvedInheritForeign.displayMode == .translated)
    #expect(resolvedInheritForeign.forceLightPaper == false)

    let resolvedInheritNative = SenderPreferenceResolver.resolve(
        senderPreference: nil,
        globalAutoTranslateForeign: true,
        globalEngine: .system,
        textSample: chineseEmail,
        nativeTarget: .zhHans
    )
    #expect(resolvedInheritNative.shouldAutoTranslate == false)
    #expect(resolvedInheritNative.targetLanguage == .en)

    // 5. Explicit Dark Adaptive override (forceLightPaper = false) vs Light Paper (true) & in-session manual override precedence
    let resolvedManualOverride = SenderPreferenceResolver.resolve(
        senderPreference: alwaysPref,
        globalAutoTranslateForeign: true,
        globalEngine: .system,
        textSample: englishNewsletter,
        nativeTarget: .zhHans,
        sessionManualAutoTranslate: false,
        sessionManualDisplayMode: .original,
        sessionManualEngine: .system,
        sessionManualForceLightPaper: false
    )
    #expect(resolvedManualOverride.shouldAutoTranslate == false)
    #expect(resolvedManualOverride.displayMode == .original)
    #expect(resolvedManualOverride.engine == .system)
    #expect(resolvedManualOverride.forceLightPaper == false)
}

@Test func plumeApiClientUnixSocketRoundTripsSenderPreferencesContract() async throws {
    let sockPath = "/tmp/plume-sprefs-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var methods: [String] = []
        var store: [String: [String: Any]] = [:]
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<5 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.methods.append(method)

            let resultAny: Any
            switch method {
            case "sender_prefs.upsert":
                if var pref = params["preference"] as? [String: Any],
                   let rawAddr = pref["sender_addr"] as? String {
                    let norm = rawAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    pref["sender_addr"] = norm
                    pref["updated_at_ts"] = 1_735_276_900
                    let hasAny = pref["auto_translate"] != nil && !(pref["auto_translate"] is NSNull)
                        || pref["display_mode"] != nil && !(pref["display_mode"] is NSNull)
                        || pref["engine"] != nil && !(pref["engine"] is NSNull)
                        || pref["force_light_paper"] != nil && !(pref["force_light_paper"] is NSNull)
                    if hasAny {
                        box.store[norm] = pref
                        resultAny = ["preference": pref]
                    } else {
                        box.store.removeValue(forKey: norm)
                        resultAny = ["preference": NSNull()]
                    }
                } else {
                    resultAny = ["preference": NSNull()]
                }
            case "sender_prefs.get":
                let norm = (params["sender_addr"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let prefValue: Any = box.store[norm] ?? NSNull()
                resultAny = ["preference": prefValue]
            case "sender_prefs.list":
                resultAny = Array(box.store.values)
            case "sender_prefs.delete":
                let norm = (params["sender_addr"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let existed = box.store.removeValue(forKey: norm) != nil
                resultAny = ["deleted": existed]
            default:
                resultAny = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultAny]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    // 1. Upsert
    let input = SenderPreference(
        senderAddr: "News@Swift.ORG",
        autoTranslate: true,
        displayMode: "bilingual",
        engine: "ai",
        forceLightPaper: true
    )
    let saved = try await client.upsertSenderPreference(input)
    #expect(saved?.senderAddr == "news@swift.org")
    #expect(saved?.autoTranslate == true)
    #expect(saved?.displayMode == "bilingual")
    #expect(saved?.engine == "ai")
    #expect(saved?.forceLightPaper == true)
    #expect(saved?.updatedAtTs == 1_735_276_900)

    // 2. Get
    let fetched = try await client.getSenderPreference(senderAddr: "NEWS@SWIFT.ORG")
    #expect(fetched == saved)

    // 3. List
    let listed = try await client.listSenderPreferences()
    #expect(listed == [saved].compactMap { $0 })

    // 4. Delete
    let deleted = try await client.deleteSenderPreference(senderAddr: "news@swift.org")
    #expect(deleted == true)

    // 5. Get after delete returns nil
    let missing = try await client.getSenderPreference(senderAddr: "news@swift.org")
    #expect(missing == nil)

    await serverTask.value
    #expect(box.methods == [
        "sender_prefs.upsert",
        "sender_prefs.get",
        "sender_prefs.list",
        "sender_prefs.delete",
        "sender_prefs.get",
    ])
}

@Test func senderPreferenceUXLocalizationAndPartialMergeRulesWorkCleanly() {
    // 1. Partial preference (Light Paper only) inherits global auto-translate & engine
    let lightPaperOnly = SenderPreference(
        senderAddr: SenderPreference.normalizedAddress("  Newsletter@Example.COM "),
        autoTranslate: nil,
        displayMode: nil,
        engine: nil,
        forceLightPaper: true
    )
    #expect(lightPaperOnly.senderAddr == "newsletter@example.com")
    #expect(!lightPaperOnly.isEmpty)

    let resolvedPartial = SenderPreferenceResolver.resolve(
        senderPreference: lightPaperOnly,
        globalAutoTranslateForeign: true,
        globalEngine: .ai,
        textSample: "Weekly engineering digest with release notes and benchmarks.",
        nativeTarget: .zhHans
    )
    #expect(resolvedPartial.shouldAutoTranslate == true)
    #expect(resolvedPartial.engine == .ai)
    #expect(resolvedPartial.displayMode == .translated)
    #expect(resolvedPartial.forceLightPaper == true)

    // Clearing forceLightPaper back to nil leaves an empty preference eligible for pruning
    var cleared = lightPaperOnly
    cleared.forceLightPaper = nil
    #expect(cleared.isEmpty)

    // 2. All per-sender UX & Settings localization keys resolve cleanly in both EN and ZH-Hans
    let requiredKeys = [
        "toast.sender_pref_saved",
        "toast.sender_pref_reset",
        "translation.sender_pref.section",
        "translation.sender_pref.remember_current",
        "translation.sender_pref.never_auto",
        "translation.sender_pref.reset",
        "translation.sender_pref.active_hint",
        "settings.sender_prefs.section",
        "settings.sender_prefs.empty_title",
        "settings.sender_prefs.empty_desc",
        "settings.sender_prefs.badge.always_translate",
        "settings.sender_prefs.badge.never_translate",
        "settings.sender_prefs.badge.light_paper",
        "settings.sender_prefs.badge.dark_adaptive",
        "settings.sender_prefs.reset_help",
    ]
    for locale in AppLanguage.supportedLocaleCodes {
        for key in requiredKeys {
            let value = L10n.string(key, localeCode: locale)
            #expect(value != key, "Missing localization for \(key) in \(locale)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        let formatted = L10n.format("settings.sender_prefs.section", localeCode: locale, Int64(3))
        #expect(formatted.contains("3"), "Expected count in formatted header for \(locale): \(formatted)")
    }
}

@Test func decodeAiStreamDaemonEventsCoversDeltaCompletedAndError() throws {
    let deltaJson = """
    {"type":"ai_stream_delta","stream_id":"s-1","message_id":"acc:INBOX:42","kind":"summarize","delta":"Budget approved"}
    """.data(using: .utf8)!
    if case let .aiStreamDelta(streamId, messageId, kind, delta) = DaemonEvent.decode(from: deltaJson) {
        #expect(streamId == "s-1")
        #expect(messageId == "acc:INBOX:42")
        #expect(kind == "summarize")
        #expect(delta == "Budget approved")
    } else {
        Issue.record("Expected aiStreamDelta event")
    }

    let summaryCompletedJson = """
    {"type":"ai_stream_completed","stream_id":"s-1","message_id":"acc:INBOX:42","kind":"summarize","result":{"tldr":"Budget approved","bullet_points":["Hire 2 engineers","Ship in Q3"]}}
    """.data(using: .utf8)!
    if case let .aiStreamCompleted(streamId, messageId, kind, summaryResult, draftResult) = DaemonEvent.decode(from: summaryCompletedJson) {
        #expect(streamId == "s-1")
        #expect(messageId == "acc:INBOX:42")
        #expect(kind == "summarize")
        #expect(summaryResult?.tldr == "Budget approved")
        #expect(summaryResult?.bulletPoints == ["Hire 2 engineers", "Ship in Q3"])
        #expect(draftResult == nil)
    } else {
        Issue.record("Expected aiStreamCompleted event for summarize")
    }

    let draftCompletedJson = """
    {"type":"ai_stream_completed","stream_id":"s-2","message_id":"acc:INBOX:99","kind":"draft_reply","result":{"subject":"Re: Launch Review","body":"Tuesday 10:00 AM works great."}}
    """.data(using: .utf8)!
    if case let .aiStreamCompleted(streamId, messageId, kind, summaryResult, draftResult) = DaemonEvent.decode(from: draftCompletedJson) {
        #expect(streamId == "s-2")
        #expect(messageId == "acc:INBOX:99")
        #expect(kind == "draft_reply")
        #expect(summaryResult == nil)
        #expect(draftResult?.subject == "Re: Launch Review")
        #expect(draftResult?.body == "Tuesday 10:00 AM works great.")
    } else {
        Issue.record("Expected aiStreamCompleted event for draft_reply")
    }

    let canceledErrJson = """
    {"type":"ai_stream_error","stream_id":"s-2","message_id":"acc:INBOX:99","kind":"draft_reply","error":"Stream canceled","canceled":true}
    """.data(using: .utf8)!
    if case let .aiStreamError(streamId, messageId, kind, error, canceled) = DaemonEvent.decode(from: canceledErrJson) {
        #expect(streamId == "s-2")
        #expect(messageId == "acc:INBOX:99")
        #expect(kind == "draft_reply")
        #expect(error == "Stream canceled")
        #expect(canceled == true)
    } else {
        Issue.record("Expected aiStreamError (canceled=true) event")
    }

    let failedErrJson = """
    {"type":"ai_stream_error","stream_id":"s-3","message_id":"acc:INBOX:7","kind":"summarize","error":"Upstream 502","canceled":false}
    """.data(using: .utf8)!
    if case let .aiStreamError(streamId, messageId, kind, error, canceled) = DaemonEvent.decode(from: failedErrJson) {
        #expect(streamId == "s-3")
        #expect(messageId == "acc:INBOX:7")
        #expect(kind == "summarize")
        #expect(error == "Upstream 502")
        #expect(canceled == false)
    } else {
        Issue.record("Expected aiStreamError (canceled=false) event")
    }
}

@Test func aiStreamingSummaryParserHandlesProgressiveEditorialLines() {
    // 1. Partial single-line text (token #1)
    let partial = AiStreamingSummaryParser.parse("Release review moved to Tuesday")
    #expect(partial.tldr == "Release review moved to Tuesday")
    #expect(partial.bulletPoints.isEmpty)

    // 2. Multi-line TL;DR prefix + mixed bullet markers
    let editorial = """
    TL;DR: Q3 budget is approved with two action items.
    - Hire two senior engineers
    * Lock launch checklist before Thursday
    • Confirm announcement copy
    -
    """
    let parsedEditorial = AiStreamingSummaryParser.parse(editorial)
    #expect(parsedEditorial.tldr == "Q3 budget is approved with two action items.")
    #expect(parsedEditorial.bulletPoints == [
        "Hire two senior engineers",
        "Lock launch checklist before Thursday",
        "Confirm announcement copy",
    ])

    // 3. Chinese 摘要： prefix stripping
    let zh = """
    摘要：发件人希望确认周二上午十点的发布评审时间。
    - 核心交付项已完成验收
    - 周四前确认回滚方案
    """
    let parsedZh = AiStreamingSummaryParser.parse(zh)
    #expect(parsedZh.tldr == "发件人希望确认周二上午十点的发布评审时间。")
    #expect(parsedZh.bulletPoints == [
        "核心交付项已完成验收",
        "周四前确认回滚方案",
    ])

    // 4. Empty / whitespace input
    let empty = AiStreamingSummaryParser.parse("   \n\t  ")
    #expect(empty.tldr.isEmpty)
    #expect(empty.bulletPoints.isEmpty)

    // 5. Numbered list prefixes (1. / 2) / 1、) and plain non-empty takeaway lines
    let numbered = """
    Launch readiness check complete.
    1. Deploy staging build tonight
    2) Verify webhook signatures
    3、Notify customer success team
    Follow up with legal tomorrow
    1.
    2)
    """
    let parsedNumbered = AiStreamingSummaryParser.parse(numbered)
    #expect(parsedNumbered.tldr == "Launch readiness check complete.")
    #expect(parsedNumbered.bulletPoints == [
        "Deploy staging build tonight",
        "Verify webhook signatures",
        "Notify customer success team",
        "Follow up with legal tomorrow",
    ])
}

@Test func senderPreferenceEncodeExplicitlyEmitsNullForClearedOptionalFields() throws {
    let pref = SenderPreference(
        senderAddr: "alice@example.com",
        autoTranslate: nil,
        displayMode: nil,
        engine: nil,
        forceLightPaper: true,
        updatedAtTs: 42
    )
    let data = try JSONEncoder().encode(pref)
    let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(obj["sender_addr"] as? String == "alice@example.com")
    #expect(obj["force_light_paper"] as? Bool == true)
    #expect(obj["auto_translate"] is NSNull)
    #expect(obj["display_mode"] is NSNull)
    #expect(obj["engine"] is NSNull)

    // Clearing all 4 fields must explicitly encode all 4 keys as JSON null so daemon auto-prunes
    let cleared = SenderPreference(
        senderAddr: "alice@example.com",
        autoTranslate: nil,
        displayMode: nil,
        engine: nil,
        forceLightPaper: nil
    )
    let clearedData = try JSONEncoder().encode(cleared)
    let clearedObj = try #require(try JSONSerialization.jsonObject(with: clearedData) as? [String: Any])
    #expect(clearedObj["auto_translate"] is NSNull)
    #expect(clearedObj["display_mode"] is NSNull)
    #expect(clearedObj["engine"] is NSNull)
    #expect(clearedObj["force_light_paper"] is NSNull)
}

@Test func plumeApiClientUnixSocketRoundTripsAiStreamingContract() async throws {
    let sockPath = "/tmp/plume-aistream-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<4 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            let resultObj: [String: Any]
            switch method {
            case "ai.summarize_stream":
                let mid = params["message_id"] as? String ?? ""
                let sid = params["stream_id"] as? String ?? "server-sid"
                if mid == "acc:INBOX:cached" {
                    resultObj = [
                        "stream_id": sid,
                        "cached": [
                            "tldr": "Cached summary",
                            "bullet_points": ["Instant load"],
                        ],
                    ]
                } else {
                    resultObj = [
                        "stream_id": sid,
                        "cached": NSNull(),
                    ]
                }
            case "ai.draft_reply_stream":
                let sid = params["stream_id"] as? String ?? "draft-sid"
                resultObj = [
                    "stream_id": sid,
                    "subject": "Re: Launch Sync",
                ]
            case "ai.cancel_stream":
                resultObj = [
                    "canceled": true,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    // 1. Cached summarize stream
    let cachedRes = try await client.aiSummarizeStream(
        messageId: "acc:INBOX:cached",
        outputLanguage: "en",
        streamId: "sid-cached"
    )
    #expect(cachedRes.streamId == "sid-cached")
    #expect(cachedRes.cached == AiSummaryResult(tldr: "Cached summary", bulletPoints: ["Instant load"]))

    // 2. Live summarize stream
    let liveRes = try await client.aiSummarizeStream(
        messageId: "acc:INBOX:live",
        outputLanguage: "zh-CN",
        streamId: "sid-live"
    )
    #expect(liveRes.streamId == "sid-live")
    #expect(liveRes.cached == nil)

    // 3. Draft reply stream
    let draftRes = try await client.aiDraftReplyStream(
        messageId: "acc:INBOX:live",
        instruction: "Confirm Tuesday 10:00",
        outputLanguage: "en",
        streamId: "sid-draft"
    )
    #expect(draftRes.streamId == "sid-draft")
    #expect(draftRes.subject == "Re: Launch Sync")

    // 4. Cancel stream
    let cancelRes = try await client.aiCancelStream(streamId: "sid-draft")
    #expect(cancelRes.canceled == true)

    await serverTask.value
    #expect(box.requests.count == 4)
    #expect(box.requests.map { $0["method"] as? String } == [
        "ai.summarize_stream",
        "ai.summarize_stream",
        "ai.draft_reply_stream",
        "ai.cancel_stream",
    ])
    let draftParams = box.requests[2]["params"] as? [String: Any]
    #expect(draftParams?["message_id"] as? String == "acc:INBOX:live")
    #expect(draftParams?["instruction"] as? String == "Confirm Tuesday 10:00")
    #expect(draftParams?["output_language"] as? String == "en")
    #expect(draftParams?["stream_id"] as? String == "sid-draft")
    let cancelParams = box.requests[3]["params"] as? [String: Any]
    #expect(cancelParams?["stream_id"] as? String == "sid-draft")
}

@Test func reminderTimeFormatterAndSnoozeExpiredSubjectDecodeWorkCleanly() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    // Monday, 2026-06-15 10:00 UTC
    let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0))!
    let todayEvening = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 18, minute: 30))!
    let tomorrowMorning = calendar.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 9, minute: 0))!
    let nextWeek = calendar.date(from: DateComponents(year: 2026, month: 6, day: 22, hour: 14, minute: 15))!

    #expect(ReminderTimeFormatter.compactLabel(until: todayEvening, now: now, localeCode: "zh-Hans", calendar: calendar) == "今天 18:30")
    #expect(ReminderTimeFormatter.compactLabel(until: tomorrowMorning, now: now, localeCode: "zh-Hans", calendar: calendar) == "明天 09:00")
    #expect(ReminderTimeFormatter.compactLabel(until: nextWeek, now: now, localeCode: "zh-Hans", calendar: calendar) == "6月22日 14:15")

    #expect(ReminderTimeFormatter.compactLabel(until: todayEvening, now: now, localeCode: "en", calendar: calendar) == "Today 18:30")
    #expect(ReminderTimeFormatter.compactLabel(until: tomorrowMorning, now: now, localeCode: "en", calendar: calendar) == "Tomorrow 09:00")
    #expect(ReminderTimeFormatter.compactLabel(until: nextWeek, now: now, localeCode: "en", calendar: calendar) == "Jun 22 14:15")

    // SnoozeExpired decodes both legacy (without subject) and enriched (with subject)
    let enrichedJson = #"{"type":"snooze_expired","message_id":"acc:INBOX:1","account_id":"acc","subject":"Q4 Review"}"#.data(using: .utf8)!
    if case let .snoozeExpired(mid, aid, subject) = DaemonEvent.decode(from: enrichedJson) {
        #expect(mid == "acc:INBOX:1")
        #expect(aid == "acc")
        #expect(subject == "Q4 Review")
    } else {
        Issue.record("Expected enriched snoozeExpired event")
    }

    let legacyJson = #"{"type":"snooze_expired","message_id":"acc:INBOX:2","account_id":"acc"}"#.data(using: .utf8)!
    if case let .snoozeExpired(mid, aid, subject) = DaemonEvent.decode(from: legacyJson) {
        #expect(mid == "acc:INBOX:2")
        #expect(aid == "acc")
        #expect(subject == nil)
    } else {
        Issue.record("Expected legacy snoozeExpired event")
    }
}

@Test func plumeApiClientUnixSocketRoundTripsFollowUpAndSnoozeContract() async throws {
    let sockPath = "/tmp/plume-followup-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<2 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String,
                  let params = reqObj["params"] as? [String: Any] else {
                continue
            }
            box.requests.append(reqObj)

            let followUpTs: Any = (method == "followup.set") ? (params["remind_at_ts"] ?? NSNull()) : NSNull()
            let summaryObj: [String: Any] = [
                "id": "acc:Sent:9",
                "account_id": "acc",
                "folder_path": "Sent",
                "uid": 9,
                "thread_id": "t-9",
                "subject": "Proposal",
                "from": ["address": "me@company.com"],
                "to": [["address": "partner@client.com"]],
                "date_ts": 1_735_276_800,
                "snippet": "Hello",
                "is_read": true,
                "is_starred": false,
                "is_draft": false,
                "has_attachments": false,
                "needs_reply": false,
                "follow_up_at_ts": followUpTs,
            ]
            let respObj: [String: Any] = ["id": id, "result": summaryObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let setRes = try await client.setFollowUp(messageId: "acc:Sent:9", remindAtTs: 1_735_536_000)
    #expect(setRes.followUpAtTs == 1_735_536_000)

    let dismissed = try await client.dismissFollowUp(messageId: "acc:Sent:9")
    #expect(dismissed.followUpAtTs == nil)

    await serverTask.value
    #expect(box.requests.map { $0["method"] as? String } == ["followup.set", "followup.dismiss"])
    let setParams = box.requests[0]["params"] as? [String: Any]
    #expect(setParams?["message_id"] as? String == "acc:Sent:9")
    #expect(setParams?["remind_at_ts"] as? Int == 1_735_536_000)
}

@Test func composePolishStreamParserAndEventDecodingWorkCleanly() {
    // Body-only strips markdown fences
    let fenced = ComposePolishStreamParser.parse("```\nPolished body text.\n```", includeSubject: false)
    #expect(fenced.subject == nil)
    #expect(fenced.body == "Polished body text.")

    // Partial prefix while streaming does not flash raw "SUBJ"
    let partial = ComposePolishStreamParser.parse("SUBJ", includeSubject: true)
    #expect(partial.subject == nil)
    #expect(partial.body == "")

    // Subject + separator + body
    let full = ComposePolishStreamParser.parse(
        "SUBJECT: Launch Sync — Tue 10:00 AM\n---\nHi Alex,\n\nPlease confirm Tuesday at 10:00 AM.",
        includeSubject: true
    )
    #expect(full.subject == "Launch Sync — Tue 10:00 AM")
    #expect(full.body == "Hi Alex,\n\nPlease confirm Tuesday at 10:00 AM.")

    // Chinese subject prefix
    let zh = ComposePolishStreamParser.parse(
        "主题：下周评审时间确认\n---\n您好，请确认周二上午 10:00。",
        includeSubject: true
    )
    #expect(zh.subject == "下周评审时间确认")
    #expect(zh.body == "您好，请确认周二上午 10:00。")

    // DaemonEvent.decode handles polish_text completion & error payloads
    let completedJson = """
    {"type":"ai_stream_completed","stream_id":"pol-1","message_id":"compose:polish","kind":"polish_text","result":{"subject":"Polished Subject","body":"Polished Body"}}
    """
    let completedEv = DaemonEvent.decode(from: Data(completedJson.utf8))
    if case let .aiStreamCompleted(streamId, messageId, kind, summaryResult, draftResult) = completedEv {
        #expect(streamId == "pol-1")
        #expect(messageId == "compose:polish")
        #expect(kind == "polish_text")
        #expect(summaryResult == nil)
        #expect(draftResult?.subject == "Polished Subject")
        #expect(draftResult?.body == "Polished Body")
    } else {
        Issue.record("Expected aiStreamCompleted for polish_text, got \(completedEv)")
    }
}

@Test func aiPolishTextStreamClientContractSendsExpectedRpcParams() async throws {
    let short = String(UUID().uuidString.prefix(8))
    let sockPath = "/tmp/plume-pol-\(short).sock"
    unlink(sockPath)
    defer { unlink(sockPath) }
    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = sockPath.utf8CString
    withUnsafeMutablePointer(to: &addr.sun_path) { sunPathPtr in
        sunPathPtr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { dst in
            for i in 0..<pathBytes.count {
                dst[i] = pathBytes[i]
            }
        }
    }
    let bindOk = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindOk == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class RequestBox: @unchecked Sendable {
        var request: [String: Any]? = nil
    }
    let box = RequestBox()

    let serverTask = startDedicatedThread {
        defer { Darwin.close(listenFd) }
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(conn, &chunk, chunk.count)
            if n <= 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if raw.contains(0x0A) { break }
        }
        guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
              let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
              let id = reqObj["id"] as? String else {
            return
        }
        box.request = reqObj
        let respObj: [String: Any] = ["id": id, "result": ["stream_id": "polish-rpc-42"]]
        if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
            respData.append(0x0A)
            _ = respData.withUnsafeBytes { ptr in
                Darwin.write(conn, ptr.baseAddress, respData.count)
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let res = try await client.aiPolishTextStream(
        subject: "Launch Sync",
        body: "Please confirm Tuesday 10:00 AM.",
        style: .professional,
        includeSubject: true,
        streamId: "polish-rpc-42"
    )
    #expect(res.streamId == "polish-rpc-42")

    await serverTask.value
    #expect(box.request?["method"] as? String == "ai.polish_text_stream")
    let params = box.request?["params"] as? [String: Any]
    #expect(params?["subject"] as? String == "Launch Sync")
    #expect(params?["body"] as? String == "Please confirm Tuesday 10:00 AM.")
    #expect(params?["style"] as? String == "professional")
    #expect(params?["include_subject"] as? Bool == true)
    #expect(params?["stream_id"] as? String == "polish-rpc-42")
}

@Test func followUpEmptyCopyMatchesComposeToggle() {
    let zhEmpty = L10n.string("followup.empty.description", localeCode: "zh-Hans")
    let zhToggle = L10n.format("compose.followup_toggle", localeCode: "zh-Hans", Int64(3))
    #expect(zhToggle == "3 天无回复提醒")
    #expect(zhEmpty.contains("无回复提醒"))
    #expect(!zhEmpty.contains("无回复提醒跟进"))

    let enEmpty = L10n.string("followup.empty.description", localeCode: "en")
    let enToggle = L10n.format("compose.followup_toggle", localeCode: "en", Int64(3))
    #expect(enToggle == "Follow-up in 3d")
    #expect(enEmpty.contains("Follow-up"))
    #expect(!enEmpty.contains("Follow-up if no reply"))
}

@Test func triageModelsDecodeLegacyDefaultsAndEncodeSenderCategory() throws {
    // 1. MailCategory & InboxTriageFilter contracts
    #expect(MailCategory.allCases == [.primary, .promotions, .newsletters, .updates])
    #expect(InboxTriageFilter.allCases == [.primary, .vip, .updates, .newsletters, .promotions, .all])
    #expect(InboxTriageFilter.primary.rpcCategoryFilter == "primary")
    #expect(InboxTriageFilter.vip.rpcCategoryFilter == "vip")
    #expect(InboxTriageFilter.updates.rpcCategoryFilter == "updates")
    #expect(InboxTriageFilter.newsletters.rpcCategoryFilter == "newsletters")
    #expect(InboxTriageFilter.promotions.rpcCategoryFilter == "promotions")
    #expect(InboxTriageFilter.all.rpcCategoryFilter == nil)
    #expect(InboxTriageFilter.from(raw: "vip") == .vip)
    #expect(InboxTriageFilter.from(raw: "focused") == .primary)
    #expect(InboxTriageFilter.from(raw: "noise") == .promotions)

    let parsedOpts = PlumeLaunchOptions.parse(arguments: ["--inbox-tab", "vip"], environment: [:])
    #expect(parsedOpts.inboxTab == .vip)

    let vipSearch = SearchQueryParser.parse("is:vip invoice")
    #expect(vipSearch.isVip == true)
    #expect(vipSearch.toQueryString() == "is:vip invoice")
    #expect(SearchQueryParser.extractChips(from: vipSearch).map(\.kind) == [.vip])

    // 2. MessageSummary legacy JSON (no category / category_source) defaults cleanly
    let legacySummaryJson = """
    {
      "id": "acc:INBOX:1",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 1,
      "thread_id": "t1",
      "subject": "Hello",
      "from": {"name": "Bob", "address": "bob@example.com"},
      "to": [],
      "date_ts": 1735276800,
      "snippet": "Hi",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false
    }
    """.data(using: .utf8)!
    let legacySummary = try JSONDecoder().decode(MessageSummary.self, from: legacySummaryJson)
    #expect(legacySummary.category == .primary)
    #expect(legacySummary.categorySource == nil)

    // Enriched MessageSummary decodes category and category_source
    let promoSummaryJson = """
    {
      "id": "acc:INBOX:2",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 2,
      "thread_id": "t2",
      "subject": "50% Off Flash Sale",
      "from": {"name": "Shop", "address": "deals@shop.example"},
      "to": [],
      "date_ts": 1735276800,
      "snippet": "Limited time offer",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "category": "promotions",
      "category_source": "ai"
    }
    """.data(using: .utf8)!
    let promoSummary = try JSONDecoder().decode(MessageSummary.self, from: promoSummaryJson)
    #expect(promoSummary.category == .promotions)
    #expect(promoSummary.categorySource == "ai")

    // 3. SmartFolderCounts legacy JSON defaults inbox_promotions & inbox_newsletters to 0
    let legacyCountsJson = """
    {
      "unified_inbox": 10,
      "needs_reply": 2,
      "follow_up": 1,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 3,
      "scheduled": 0,
      "drafts": 1,
      "temp_mail": 0
    }
    """.data(using: .utf8)!
    let legacyCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: legacyCountsJson)
    #expect(legacyCounts.inboxPromotions == 0)
    #expect(legacyCounts.inboxNewsletters == 0)
    #expect(legacyCounts.inboxNoiseCount == 0)

    let enrichedCountsJson = """
    {
      "unified_inbox": 10,
      "needs_reply": 2,
      "follow_up": 1,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 3,
      "scheduled": 0,
      "drafts": 1,
      "temp_mail": 0,
      "inbox_promotions": 4,
      "inbox_newsletters": 3
    }
    """.data(using: .utf8)!
    let enrichedCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: enrichedCountsJson)
    #expect(enrichedCounts.inboxPromotions == 4)
    #expect(enrichedCounts.inboxNewsletters == 3)
    #expect(enrichedCounts.inboxNoiseCount == 7)

    // 4. SenderPreference.defaultCategory explicit-null encoding and isEmpty
    let withCategory = SenderPreference(
        senderAddr: "deals@shop.example",
        defaultCategory: .promotions
    )
    #expect(!withCategory.isEmpty)
    let encodedWithCat = try JSONEncoder().encode(withCategory)
    let objWithCat = try #require(try JSONSerialization.jsonObject(with: encodedWithCat) as? [String: Any])
    #expect(objWithCat["default_category"] as? String == "promotions")
    let decodedWithCat = try JSONDecoder().decode(SenderPreference.self, from: encodedWithCat)
    #expect(decodedWithCat.defaultCategory == .promotions)

    let clearedCat = SenderPreference(senderAddr: "deals@shop.example")
    #expect(clearedCat.isEmpty)
    let encodedCleared = try JSONEncoder().encode(clearedCat)
    let objCleared = try #require(try JSONSerialization.jsonObject(with: encodedCleared) as? [String: Any])
    #expect(objCleared["default_category"] is NSNull)

    // 5. AiClassifyMessageResult decodes cleanly
    let classifyJson = """
    {
      "message": {
        "id": "acc:INBOX:2",
        "account_id": "acc",
        "folder_path": "INBOX",
        "uid": 2,
        "thread_id": "t2",
        "subject": "50% Off Flash Sale",
        "from": {"name": "Shop", "address": "deals@shop.example"},
        "to": [],
        "date_ts": 1735276800,
        "snippet": "Limited time offer",
        "is_read": false,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false,
        "category": "promotions",
        "category_source": "ai"
      },
      "category": "promotions",
      "reason": "Promotional discount campaign"
    }
    """.data(using: .utf8)!
    let classifyRes = try JSONDecoder().decode(AiClassifyMessageResult.self, from: classifyJson)
    #expect(classifyRes.category == .promotions)
    #expect(classifyRes.reason == "Promotional discount campaign")
    #expect(classifyRes.message.id == "acc:INBOX:2")
    #expect(classifyRes.message.category == .promotions)
}

@Test func triageDetailAndSettingsLocalizationContract() {
    let requiredKeys = [
        "triage.source.rule",
        "triage.source.ai",
        "triage.source.sender_pref",
        "triage.source.manual",
        "triage.banner.classified_by",
        "triage.banner.rescue_button",
        "triage.action.ai_reclassify",
        "triage.action.ai_classifying",
        "triage.menu.help",
        "triage.menu.section_move",
        "settings.sender_prefs.badge.route_category",
    ]

    for locale in AppLanguage.supportedLocaleCodes {
        for key in requiredKeys {
            let resolved = L10n.string(key, localeCode: locale)
            #expect(resolved != key, "Missing localization key \(key) for \(locale)")
            #expect(!resolved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        let promoTitle = MailCategory.promotions.localizedTitle(localeCode: locale)
        let ruleSource = L10n.string("triage.source.rule", localeCode: locale)
        let bannerText = L10n.format("triage.banner.classified_by", localeCode: locale, promoTitle, ruleSource)
        #expect(bannerText.contains(promoTitle))
        #expect(bannerText.contains(ruleSource))

        for category in MailCategory.allCases {
            let catTitle = category.localizedTitle(localeCode: locale)
            let badgeText = L10n.format("settings.sender_prefs.badge.route_category", localeCode: locale, catTitle)
            #expect(badgeText.contains(catTitle))
        }
    }

    // SenderPreference with only defaultCategory is active and clears cleanly on reset
    var pref = SenderPreference(senderAddr: "promo@brand.example", defaultCategory: .promotions)
    #expect(!pref.isEmpty)
    #expect(pref.defaultCategory == .promotions)
    pref.defaultCategory = nil
    #expect(pref.isEmpty)
}

@Test func plumeApiClientUnixSocketRoundTripsTriageContract() async throws {
    let sockPath = "/tmp/plume-triage-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<3 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            func makeSummary(category: String, source: String) -> [String: Any] {
                [
                    "id": "acc:INBOX:2",
                    "account_id": "acc",
                    "folder_path": "INBOX",
                    "uid": 2,
                    "thread_id": "t-2",
                    "subject": "Weekly Digest",
                    "from": ["name": "Digest", "address": "news@digest.example"],
                    "to": [["address": "me@example.com"]],
                    "date_ts": 1_735_276_800,
                    "snippet": "Top stories this week",
                    "is_read": false,
                    "is_starred": false,
                    "is_draft": false,
                    "has_attachments": false,
                    "needs_reply": false,
                    "category": category,
                    "category_source": source,
                ]
            }

            let resultObj: Any
            switch method {
            case "messages.list":
                resultObj = [makeSummary(category: "primary", source: "rule")]
            case "messages.set_category":
                let cat = params["category"] as? String ?? "primary"
                resultObj = makeSummary(category: cat, source: "manual")
            case "ai.classify_message":
                resultObj = [
                    "message": makeSummary(category: "newsletters", source: "ai"),
                    "category": "newsletters",
                    "reason": "Subscribed weekly digest",
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    let listed = try await client.listMessages(
        smartFolder: .unifiedInbox,
        unreadOnly: false,
        categoryFilter: "focused",
        limit: 50
    )
    #expect(listed.count == 1)
    #expect(listed[0].category == .primary)

    let updated = try await client.setMessageCategory(
        messageId: "acc:INBOX:2",
        category: .primary,
        applyToSender: true
    )
    #expect(updated.category == .primary)
    #expect(updated.categorySource == "manual")

    let classified = try await client.aiClassifyMessage(
        messageId: "acc:INBOX:2",
        outputLanguage: "zh-CN"
    )
    #expect(classified.category == .newsletters)
    #expect(classified.reason == "Subscribed weekly digest")
    #expect(classified.message.category == .newsletters)
    #expect(classified.message.categorySource == "ai")

    await serverTask.value
    #expect(box.requests.map { $0["method"] as? String } == [
        "messages.list",
        "messages.set_category",
        "ai.classify_message",
    ])
    let listParams = box.requests[0]["params"] as? [String: Any]
    #expect(listParams?["category_filter"] as? String == "focused")
    let setParams = box.requests[1]["params"] as? [String: Any]
    #expect(setParams?["message_id"] as? String == "acc:INBOX:2")
    #expect(setParams?["category"] as? String == "primary")
    #expect(setParams?["apply_to_sender"] as? Bool == true)
    let aiParams = box.requests[2]["params"] as? [String: Any]
    #expect(aiParams?["message_id"] as? String == "acc:INBOX:2")
    #expect(aiParams?["output_language"] as? String == "zh-CN")
}

@Test func noiseArchiveTargetsOnlyAllowsNoiseInCleanUnifiedInboxState() throws {
    func makeSummary(id: String, category: String) throws -> MessageSummary {
        let json = """
        {
          "id": "\(id)",
          "account_id": "acc",
          "folder_path": "INBOX",
          "uid": 1,
          "thread_id": "t-\(id)",
          "subject": "Subject \(id)",
          "from": {"name": "Sender", "address": "sender@example.com"},
          "to": [{"address": "me@example.com"}],
          "date_ts": 1735276800,
          "snippet": "",
          "is_read": false,
          "is_starred": false,
          "is_draft": false,
          "has_attachments": false,
          "needs_reply": false,
          "category": "\(category)"
        }
        """
        return try JSONDecoder().decode(MessageSummary.self, from: Data(json.utf8))
    }

    let mixed = try [
        makeSummary(id: "m-primary", category: "primary"),
        makeSummary(id: "m-promo", category: "promotions"),
        makeSummary(id: "m-update", category: "updates"),
        makeSummary(id: "m-news", category: "newsletters"),
    ]
    let focusedOnly = try [
        makeSummary(id: "m-primary", category: "primary"),
        makeSummary(id: "m-update", category: "updates"),
    ]

    // Clean Unified Inbox + Promotions filter: returns ONLY promotions (never newsletters)
    let allowed = InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: false,
        searchText: "   "
    )
    #expect(allowed.map(\.id) == ["m-promo"])

    // Updates & Newsletters expose unread targets for Mark All Read
    let unreadUpdates = InboxTriageFilter.markAllReadTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .updates,
        isLoading: false,
        searchText: ""
    )
    #expect(unreadUpdates.map(\.id) == ["m-update"])

    // Guard blocks when not in Unified Inbox
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: false,
        activeFilter: .promotions,
        isLoading: false,
        searchText: ""
    ).isEmpty)

    // Guard blocks when filter is .primary, .newsletters, or .all
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .primary,
        isLoading: false,
        searchText: ""
    ).isEmpty)
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .newsletters,
        isLoading: false,
        searchText: ""
    ).isEmpty)
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .all,
        isLoading: false,
        searchText: ""
    ).isEmpty)

    // Guard blocks while messages are still loading
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: true,
        searchText: ""
    ).isEmpty)

    // Guard blocks when a search query is active
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: false,
        searchText: "invoice"
    ).isEmpty)

    // Guard returns empty when no promotional items are present
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: focusedOnly,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: false,
        searchText: ""
    ).isEmpty)
}

@Test func subscriptionModelsLaunchOptionsAndLegacyDecoding() throws {
    // 1. SmartFolder.subscriptions & --view subscriptions launch parsing
    #expect(SmartFolder.subscriptions.rawValue == "subscriptions")
    #expect(!SmartFolder.subscriptions.systemImage.isEmpty)
    let launchOpts = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--view", "subscriptions", "--demo"],
        environment: [:]
    )
    #expect(launchOpts.smartFolder == .subscriptions)
    #expect(launchOpts.demoMode == true)

    // 2. SmartFolderCounts.subscriptions legacy default & explicit decode
    let legacyCountsJson = """
    {
      "unified_inbox": 4,
      "needs_reply": 1,
      "follow_up": 0,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 0,
      "scheduled": 0,
      "drafts": 0,
      "temp_mail": 0
    }
    """.data(using: .utf8)!
    let legacyCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: legacyCountsJson)
    #expect(legacyCounts.subscriptions == 0)

    let withSubsCountsJson = """
    {
      "unified_inbox": 4,
      "needs_reply": 1,
      "follow_up": 0,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 0,
      "scheduled": 0,
      "drafts": 0,
      "temp_mail": 0,
      "subscriptions": 7
    }
    """.data(using: .utf8)!
    let withSubsCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: withSubsCountsJson)
    #expect(withSubsCounts.subscriptions == 7)

    // 3. MessageSummary unsubscribe fields legacy default & explicit decode
    let legacySummaryJson = """
    {
      "id": "acc:INBOX:10",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 10,
      "thread_id": "t10",
      "subject": "Hello",
      "from": {"name": "Alice", "address": "alice@example.com"},
      "to": [],
      "date_ts": 1735276800,
      "snippet": "Hi",
      "is_read": true,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false
    }
    """.data(using: .utf8)!
    let legacySummary = try JSONDecoder().decode(MessageSummary.self, from: legacySummaryJson)
    #expect(legacySummary.unsubscribeUrl == nil)
    #expect(legacySummary.unsubscribeMailto == nil)
    #expect(legacySummary.unsubscribeOneClick == false)
    #expect(legacySummary.hasUnsubscribeAction == false)

    let unsubSummaryJson = """
    {
      "id": "acc:INBOX:11",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 11,
      "thread_id": "t11",
      "subject": "Weekly Tech Digest",
      "from": {"name": "Tech Digest", "address": "digest@tech.example"},
      "to": [],
      "date_ts": 1735276900,
      "snippet": "Issue #42",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "category": "newsletters",
      "unsubscribe_url": "https://tech.example/unsub?token=abc",
      "unsubscribe_mailto": "mailto:unsub@tech.example",
      "unsubscribe_one_click": true
    }
    """.data(using: .utf8)!
    let unsubSummary = try JSONDecoder().decode(MessageSummary.self, from: unsubSummaryJson)
    #expect(unsubSummary.unsubscribeUrl == "https://tech.example/unsub?token=abc")
    #expect(unsubSummary.unsubscribeMailto == "mailto:unsub@tech.example")
    #expect(unsubSummary.unsubscribeOneClick == true)
    #expect(unsubSummary.hasUnsubscribeAction == true)

    // 4. SenderPreference.unsubscribedAtTs explicit-null encoding and isEmpty
    let unsubPref = SenderPreference(
        senderAddr: "digest@tech.example",
        unsubscribedAtTs: 1_735_300_000
    )
    #expect(!unsubPref.isEmpty)
    let encodedUnsubPref = try JSONEncoder().encode(unsubPref)
    let objUnsubPref = try #require(try JSONSerialization.jsonObject(with: encodedUnsubPref) as? [String: Any])
    #expect((objUnsubPref["unsubscribed_at_ts"] as? NSNumber)?.int64Value == 1_735_300_000)
    let decodedUnsubPref = try JSONDecoder().decode(SenderPreference.self, from: encodedUnsubPref)
    #expect(decodedUnsubPref.unsubscribedAtTs == 1_735_300_000)

    let clearedPref = SenderPreference(senderAddr: "digest@tech.example")
    #expect(clearedPref.isEmpty)
    let encodedCleared = try JSONEncoder().encode(clearedPref)
    let objCleared = try #require(try JSONSerialization.jsonObject(with: encodedCleared) as? [String: Any])
    #expect(objCleared["unsubscribed_at_ts"] is NSNull)

    // 5. SubscriptionSenderSummary, SubscriptionUnsubscribeResult, SubscriptionArchiveSenderResult, AiDigestSubscriptionsResult
    let senderJson = """
    {
      "sender_addr": "digest@tech.example",
      "sender_name": "Tech Digest",
      "account_id": "acc",
      "category": "newsletters",
      "total_count": 12,
      "recent_30d_count": 4,
      "unread_count": 4,
      "read_rate_pct": 0,
      "is_inactive": true,
      "latest_message_id": "acc:INBOX:11",
      "latest_subject": "Weekly Tech Digest",
      "latest_date_ts": 1735276900,
      "unsubscribe_url": "https://tech.example/unsub?token=abc",
      "unsubscribe_mailto": null,
      "unsubscribe_one_click": true,
      "unsubscribed_at_ts": null
    }
    """.data(using: .utf8)!
    let senderSummary = try JSONDecoder().decode(SubscriptionSenderSummary.self, from: senderJson)
    #expect(senderSummary.id == "digest@tech.example")
    #expect(senderSummary.senderName == "Tech Digest")
    #expect(senderSummary.recent30dCount == 4)
    #expect(senderSummary.readRatePct == 0)
    #expect(senderSummary.isInactive == true)
    #expect(senderSummary.unsubscribeOneClick == true)
    #expect(senderSummary.isUnsubscribed == false)

    let unsubResultJson = """
    {
      "status": "unsubscribed_one_click",
      "sender_addr": "digest@tech.example",
      "target_url": "https://tech.example/unsub?token=abc",
      "target_mailto": null,
      "archived_count": 4,
      "unsubscribed_at_ts": 1735300000
    }
    """.data(using: .utf8)!
    let unsubResult = try JSONDecoder().decode(SubscriptionUnsubscribeResult.self, from: unsubResultJson)
    #expect(unsubResult.status == "unsubscribed_one_click")
    #expect(unsubResult.archivedCount == 4)
    #expect(unsubResult.unsubscribedAtTs == 1_735_300_000)

    let archiveResultJson = """
    {
      "sender_addr": "digest@tech.example",
      "archived_count": 9
    }
    """.data(using: .utf8)!
    let archiveResult = try JSONDecoder().decode(SubscriptionArchiveSenderResult.self, from: archiveResultJson)
    #expect(archiveResult.senderAddr == "digest@tech.example")
    #expect(archiveResult.archivedCount == 9)

    let digestJson = """
    {
      "headline": "2 newsletters worth skimming today",
      "items": [
        {
          "message_id": "acc:INBOX:11",
          "sender_name": "Tech Digest",
          "subject": "Weekly Tech Digest",
          "takeaway": "Swift 6.1 and Rust async updates."
        }
      ],
      "generated_at_ts": 1735300100
    }
    """.data(using: .utf8)!
    let digest = try JSONDecoder().decode(AiDigestSubscriptionsResult.self, from: digestJson)
    #expect(digest.headline == "2 newsletters worth skimming today")
    #expect(digest.items.count == 1)
    #expect(digest.items[0].messageId == "acc:INBOX:11")
    #expect(digest.generatedAtTs == 1_735_300_100)

    // 6. SubscriptionFilter localization
    for locale in AppLanguage.supportedLocaleCodes {
        for filter in SubscriptionFilter.allCases {
            let title = filter.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("subscriptions.filter."), "Unresolved filter \(filter) for \(locale)")
            #expect(!title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

@Test func plumeApiClientUnixSocketRoundTripsSubscriptionsContract() async throws {
    let sockPath = "/tmp/plume-subs-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<4 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            let resultObj: Any
            switch method {
            case "subscriptions.list":
                resultObj = [
                    [
                        "sender_addr": "digest@tech.example",
                        "sender_name": "Tech Digest",
                        "account_id": "acc",
                        "category": "newsletters",
                        "total_count": 8,
                        "recent_30d_count": 4,
                        "unread_count": 4,
                        "read_rate_pct": 0,
                        "is_inactive": true,
                        "latest_message_id": "acc:INBOX:11",
                        "latest_subject": "Weekly Tech Digest",
                        "latest_date_ts": 1_735_276_900,
                        "unsubscribe_url": "https://tech.example/unsub",
                        "unsubscribe_mailto": NSNull(),
                        "unsubscribe_one_click": true,
                        "unsubscribed_at_ts": NSNull(),
                    ]
                ]
            case "subscriptions.unsubscribe":
                let sender = params["sender_addr"] as? String ?? ""
                let archive = params["archive_existing"] as? Bool ?? false
                resultObj = [
                    "status": "unsubscribed_one_click",
                    "sender_addr": sender,
                    "target_url": "https://tech.example/unsub",
                    "target_mailto": NSNull(),
                    "archived_count": archive ? 4 : 0,
                    "unsubscribed_at_ts": 1_735_300_000,
                ]
            case "subscriptions.archive_sender":
                let sender = params["sender_addr"] as? String ?? ""
                resultObj = [
                    "sender_addr": sender,
                    "archived_count": 6,
                ]
            case "ai.digest_subscriptions":
                resultObj = [
                    "headline": "Top newsletter highlights",
                    "items": [
                        [
                            "message_id": "acc:INBOX:11",
                            "sender_name": "Tech Digest",
                            "subject": "Weekly Tech Digest",
                            "takeaway": "Key platform updates.",
                        ]
                    ],
                    "generated_at_ts": 1_735_300_123,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    let subs = try await client.listSubscriptions()
    #expect(subs.count == 1)
    #expect(subs[0].senderAddr == "digest@tech.example")
    #expect(subs[0].unsubscribeOneClick == true)

    let unsub = try await client.unsubscribeSender(
        senderAddr: "digest@tech.example",
        messageId: "acc:INBOX:11",
        archiveExisting: true
    )
    #expect(unsub.status == "unsubscribed_one_click")
    #expect(unsub.archivedCount == 4)

    let archived = try await client.archiveSubscriptionSender(senderAddr: "digest@tech.example")
    #expect(archived.senderAddr == "digest@tech.example")
    #expect(archived.archivedCount == 6)

    let digest = try await client.aiDigestSubscriptions(outputLanguage: "zh-CN")
    #expect(digest.headline == "Top newsletter highlights")
    #expect(digest.items.count == 1)
    #expect(digest.items[0].messageId == "acc:INBOX:11")

    await serverTask.value
    #expect(box.requests.map { $0["method"] as? String } == [
        "subscriptions.list",
        "subscriptions.unsubscribe",
        "subscriptions.archive_sender",
        "ai.digest_subscriptions",
    ])
    let unsubParams = box.requests[1]["params"] as? [String: Any]
    #expect(unsubParams?["sender_addr"] as? String == "digest@tech.example")
    #expect(unsubParams?["message_id"] as? String == "acc:INBOX:11")
    #expect(unsubParams?["archive_existing"] as? Bool == true)
    let archiveParams = box.requests[2]["params"] as? [String: Any]
    #expect(archiveParams?["sender_addr"] as? String == "digest@tech.example")
    let digestParams = box.requests[3]["params"] as? [String: Any]
    #expect(digestParams?["output_language"] as? String == "zh-CN")
}

@Test func detailBannerAndSettingsUnsubscribeLocalizationAndSenderPreferenceState() {
    // 1. Localization keys reused across Reading Pane quick unsubscribe & Settings Remembered Senders badge
    #expect(L10n.string("subscriptions.action.unsubscribe", localeCode: "en") == "Unsubscribe")
    #expect(L10n.string("subscriptions.action.unsubscribe", localeCode: "zh-Hans") == "退订")
    #expect(L10n.string("subscriptions.badge.unsubscribed", localeCode: "en") == "Unsubscribed")
    #expect(L10n.string("subscriptions.badge.unsubscribed", localeCode: "zh-Hans") == "已退订")

    // 2. SenderPreference.unsubscribedAtTs active vs cleared isEmpty transitions
    var pref = SenderPreference(senderAddr: "News@Example.COM")
    #expect(pref.isEmpty == true)
    #expect(SenderPreference.normalizedAddress("  News@Example.COM \n") == "news@example.com")

    pref.unsubscribedAtTs = 1_735_300_500
    #expect(pref.isEmpty == false)

    pref.unsubscribedAtTs = nil
    #expect(pref.isEmpty == true)

    // Preserves non-empty state when another rule remains active alongside cleared unsubscribedAtTs
    pref.defaultCategory = .promotions
    pref.unsubscribedAtTs = 1_735_300_500
    #expect(pref.isEmpty == false)
    pref.unsubscribedAtTs = nil
    #expect(pref.isEmpty == false)
    pref.defaultCategory = nil
    #expect(pref.isEmpty == true)
}

@Test func subscriptionUnsubscribeResultValidationRejectsUnsafeUrlsAndMailto() {
    let mkUrl = { (raw: String?) in
        SubscriptionUnsubscribeResult(
            status: "open_url",
            senderAddr: "news@example.com",
            targetUrl: raw,
            targetMailto: nil,
            archivedCount: 0,
            unsubscribedAtTs: 1_735_300_000
        )
    }

    // Rejected schemes, credentials, and local hosts
    for bad in [
        "file:///etc/passwd",
        "javascript:alert(1)",
        "http://example.com/unsub",
        "https://user:pass@example.com/unsub",
        "https://user@example.com/unsub",
        "https://localhost/unsub",
        "https://sub.localhost/unsub",
        "https://printer.local/unsub",
        "https:///missing-host",
        "",
    ] {
        #expect(mkUrl(bad).validatedHttpsOpenUrl() == nil, "expected \(bad) to be rejected")
    }
    #expect(mkUrl(nil).validatedHttpsOpenUrl() == nil)

    // Accepted valid HTTPS URL
    let goodUrl = mkUrl("https://news.example.com/unsub?token=abc").validatedHttpsOpenUrl()
    #expect(goodUrl?.absoluteString == "https://news.example.com/unsub?token=abc")

    let mkMailto = { (raw: String?) in
        SubscriptionUnsubscribeResult(
            status: "open_mailto",
            senderAddr: "news@example.com",
            targetUrl: nil,
            targetMailto: raw,
            archivedCount: 0,
            unsubscribedAtTs: 1_735_300_000
        )
    }

    // Rejected multi-recipient, CRLF, whitespace, and malformed mailto
    for badMailto in [
        "mailto:a@b.com,c@d.com",
        "mailto:a@b.com;c@d.com",
        "mailto:unsub@news.example.com\r\nBcc:evil@attacker.test",
        "mailto:unsub@news.example.com?subject=ok\r\nBcc:evil@attacker.test",
        "mailto:has space@news.example.com",
        "mailto:not-an-email",
        "mailto:",
        "",
    ] {
        #expect(mkMailto(badMailto).validatedMailtoRecipient() == nil, "expected \(badMailto) to be rejected")
    }
    #expect(mkMailto(nil).validatedMailtoRecipient() == nil)

    // Accepted valid and percent-encoded single mailto
    #expect(
        mkMailto("mailto:unsub@news.example.com?subject=unsubscribe").validatedMailtoRecipient()
            == "unsub@news.example.com"
    )
    #expect(
        mkMailto("mailto:unsub%40news.example.com?subject=bye").validatedMailtoRecipient()
            == "unsub@news.example.com"
    )
}

private func bindUnixSocketForTest(at sockPath: String) throws -> Int32 {
    unlink(sockPath)
    let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    if bindRes != 0 {
        let err = errno
        Darwin.close(fd)
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
    }
    return fd
}

private struct DedicatedThreadHandle: Sendable {
    private let stream: AsyncStream<Void>
    init(stream: AsyncStream<Void>) {
        self.stream = stream
    }
    var value: Void {
        get async {
            for await _ in stream {}
        }
    }
}

private func startDedicatedThread(_ work: @escaping @Sendable () -> Void) -> DedicatedThreadHandle {
    let (stream, cont) = AsyncStream<Void>.makeStream()
    Thread.detachNewThread {
        defer { cont.finish() }
        work()
    }
    return DedicatedThreadHandle(stream: stream)
}

private func serveSingleStatusRpc(listenFd: Int32, timeoutMs: Int32 = 15_000) {
    let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)
    var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
    while true {
        let remainingMs = Int32(max(1, Int((deadline.timeIntervalSinceNow * 1000.0).rounded(.up))))
        let pollRes = Darwin.poll(&pfd, 1, remainingMs)
        if pollRes < 0 {
            if errno == EINTR {
                if deadline.timeIntervalSinceNow <= 0 { return }
                continue
            }
            return
        }
        if pollRes == 0 { return }
        break
    }
    let conn = Darwin.accept(listenFd, nil, nil)
    guard conn >= 0 else { return }
    defer { Darwin.close(conn) }

    var raw = Data()
    var chunk = [UInt8](repeating: 0, count: 4096)
    while true {
        let n = Darwin.read(conn, &chunk, chunk.count)
        if n <= 0 { break }
        raw.append(contentsOf: chunk[0..<n])
        if raw.contains(0x0A) { break }
    }
    guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
          let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
          let id = reqObj["id"] as? String else {
        return
    }
    let respObj: [String: Any] = [
        "id": id,
        "result": [
            "version": "0.1.0",
            "pid": 12345,
            "uptime_secs": 1,
            "demo_mode": false,
            "account_count": 0,
            "total_unread": 0,
            "smart_counts": [
                "unified_inbox": 0,
                "needs_reply": 0,
                "follow_up": 0,
                "snoozed": 0,
                "verification_codes": 0,
                "starred": 0,
                "scheduled": 0,
                "drafts": 0,
                "temp_mail": 0,
                "subscriptions": 0,
                "inbox_promotions": 0,
                "inbox_newsletters": 0,
            ],
        ],
    ]
    if var data = try? JSONSerialization.data(withJSONObject: respObj) {
        data.append(0x0A)
        _ = data.withUnsafeBytes { buf in
            Darwin.write(conn, buf.baseAddress, buf.count)
        }
    }
}

@Test func localDaemonSocketPrepareRemovesStaleDeadSocketAndReturnsFalse() async throws {
    let sockPath = "/tmp/plume-stale-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    // Create a real dead Unix socket file on disk (bound, then closed -> ECONNREFUSED / errno 61).
    let deadFd = try bindUnixSocketForTest(at: sockPath)
    Darwin.close(deadFd)
    #expect(FileManager.default.fileExists(atPath: sockPath))

    let alreadyRunning = await LocalDaemonSocketHelper.prepareSocketForLaunch(socketPath: sockPath)
    #expect(alreadyRunning == false)
    #expect(FileManager.default.fileExists(atPath: sockPath) == false)
}

@Test func localDaemonSocketPrepareKeepsLiveSocketAndReturnsTrue() async throws {
    let sockPath = "/tmp/plume-live-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = try bindUnixSocketForTest(at: sockPath)
    defer { Darwin.close(listenFd) }
    #expect(Darwin.listen(listenFd, 4) == 0)

    let serverTask = startDedicatedThread {
        serveSingleStatusRpc(listenFd: listenFd)
    }

    let alreadyRunning = await LocalDaemonSocketHelper.prepareSocketForLaunch(socketPath: sockPath)
    await serverTask.value

    #expect(alreadyRunning == true)
    #expect(FileManager.default.fileExists(atPath: sockPath) == true)
}

@Test func localDaemonSocketWaitDoesNotReturnEarlyOnStaleSocketAndSucceedsOnceReady() async throws {
    let sockPath = "/tmp/plume-wait-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    // Pre-populate a stale dead socket file (simulates DaemonLauncher racing a stale socket on disk).
    let deadFd = try bindUnixSocketForTest(at: sockPath)
    Darwin.close(deadFd)
    #expect(FileManager.default.fileExists(atPath: sockPath))

    let startedAt = Date()
    let serverTask = startDedicatedThread {
        Thread.sleep(forTimeInterval: 0.08)
        guard let listenFd = try? bindUnixSocketForTest(at: sockPath) else { return }
        defer { Darwin.close(listenFd) }
        guard Darwin.listen(listenFd, 4) == 0 else { return }
        serveSingleStatusRpc(listenFd: listenFd, timeoutMs: 15_000)
    }

    let ready = await LocalDaemonSocketHelper.waitUntilDaemonReady(
        socketPath: sockPath,
        timeoutSeconds: 15.0,
        pollIntervalMilliseconds: 15
    )
    let elapsed = Date().timeIntervalSince(startedAt)
    await serverTask.value

    #expect(ready == true)
    #expect(elapsed >= 0.05, "waitUntilDaemonReady must wait for live status RPC instead of returning early on stale fileExists")
}

@Test func localDaemonSocketWaitExitsPromptlyWhenProcessTerminates() async throws {
    let sockPath = "/tmp/plume-exit-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let startedAt = Date()
    let ready = await LocalDaemonSocketHelper.waitUntilDaemonReady(
        socketPath: sockPath,
        timeoutSeconds: 5.0,
        pollIntervalMilliseconds: 50,
        isProcessRunning: { false }
    )
    let elapsed = Date().timeIntervalSince(startedAt)

    #expect(ready == false)
    #expect(elapsed < 1.0, "waitUntilDaemonReady should abort early if the daemon process exited")
}

@Test func accountSignatureAndComposeAttachmentModelsWorkCleanly() throws {
    // 1. AccountInfo legacy JSON (without signature) and explicit signature round-trip
    let legacyInfoJson = """
    {
      "id": "work",
      "display_name": "Work Gmail",
      "email": {"name": "Alice", "address": "alice@work.example"},
      "color": "blue",
      "protocol": "gmail_api",
      "enabled": true,
      "proxy": null,
      "state": "connected",
      "unread_count": 3,
      "last_sync_ts": 1735276800,
      "last_error": null
    }
    """.data(using: .utf8)!
    let legacyInfo = try JSONDecoder().decode(AccountInfo.self, from: legacyInfoJson)
    #expect(legacyInfo.id == "work")
    #expect(legacyInfo.signature == nil)

    let signedInfoJson = """
    {
      "id": "work",
      "display_name": "Work Gmail",
      "email": {"name": "Alice", "address": "alice@work.example"},
      "color": "blue",
      "protocol": "gmail_api",
      "enabled": true,
      "proxy": null,
      "signature": "Best regards,\\nAlice Chen",
      "state": "connected",
      "unread_count": 3,
      "last_sync_ts": 1735276800,
      "last_error": null
    }
    """.data(using: .utf8)!
    let signedInfo = try JSONDecoder().decode(AccountInfo.self, from: signedInfoJson)
    #expect(signedInfo.signature == "Best regards,\nAlice Chen")
    let reencodedInfo = try JSONDecoder().decode(AccountInfo.self, from: try JSONEncoder().encode(signedInfo))
    #expect(reencodedInfo == signedInfo)

    // 2. AccountConfig legacy JSON (without signature) and explicit signature round-trip
    let legacyConfigJson = """
    {
      "id": "personal",
      "display_name": "Personal",
      "email": {"address": "alice@personal.example"},
      "color": "green",
      "protocol": "imap_smtp",
      "enabled": true,
      "sync_on_start": true
    }
    """.data(using: .utf8)!
    let legacyConfig = try JSONDecoder().decode(AccountConfig.self, from: legacyConfigJson)
    #expect(legacyConfig.id == "personal")
    #expect(legacyConfig.signature == nil)

    let signedConfig = AccountConfig(
        id: "personal",
        displayName: "Personal",
        email: EmailAddress(name: "Alice", address: "alice@personal.example"),
        color: .green,
        protocolType: .imapSmtp,
        signature: "Sent from Plume"
    )
    let encodedConfigData = try JSONEncoder().encode(signedConfig)
    let decodedConfig = try JSONDecoder().decode(AccountConfig.self, from: encodedConfigData)
    #expect(decodedConfig.signature == "Sent from Plume")

    // 3. OutboxAttachmentRef & UploadAttachmentResult snake_case wire contract
    let ref = OutboxAttachmentRef(
        uploadId: "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
        filename: "Q4-Report.pdf",
        contentType: "application/pdf",
        path: "/tmp/uploads/a1b2c3d4-e5f6-7890-abcd-ef1234567890"
    )
    let refData = try JSONEncoder().encode(ref)
    let refObj = try #require(try JSONSerialization.jsonObject(with: refData) as? [String: Any])
    #expect(refObj["upload_id"] as? String == ref.uploadId)
    #expect(refObj["filename"] as? String == "Q4-Report.pdf")
    #expect(refObj["content_type"] as? String == "application/pdf")
    #expect(refObj["path"] as? String == ref.path)
    #expect(try JSONDecoder().decode(OutboxAttachmentRef.self, from: refData) == ref)

    let uploadResJson = """
    {
      "upload_id": "up-123",
      "filename": "notes.md",
      "content_type": "text/markdown",
      "size_bytes": 2048,
      "path": "/var/plume/uploads/up-123"
    }
    """.data(using: .utf8)!
    let uploadRes = try JSONDecoder().decode(UploadAttachmentResult.self, from: uploadResJson)
    #expect(uploadRes.uploadId == "up-123")
    #expect(uploadRes.filename == "notes.md")
    #expect(uploadRes.contentType == "text/markdown")
    #expect(uploadRes.sizeBytes == 2048)
    #expect(uploadRes.path == "/var/plume/uploads/up-123")
    #expect(uploadRes.outboxRef == OutboxAttachmentRef(
        uploadId: "up-123",
        filename: "notes.md",
        contentType: "text/markdown",
        path: "/var/plume/uploads/up-123"
    ))

    // 4. ComposeAttachmentLimits, MIME inference, SF Symbol, and size formatting
    #expect(ComposeAttachmentLimits.maxTotalBytes == 25 * 1024 * 1024)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingBytes: 20 * 1024 * 1024, addingBytes: 5 * 1024 * 1024) == false)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingBytes: 20 * 1024 * 1024, addingBytes: 5 * 1024 * 1024 + 1) == true)

    let expectedMimes: [(String, String)] = [
        ("report.PDF", "application/pdf"),
        ("shot.png", "image/png"),
        ("photo.jpg", "image/jpeg"),
        ("photo.jpeg", "image/jpeg"),
        ("anim.gif", "image/gif"),
        ("banner.webp", "image/webp"),
        ("readme.txt", "text/plain"),
        ("notes.md", "text/markdown"),
        ("data.csv", "text/csv"),
        ("payload.json", "application/json"),
        ("bundle.zip", "application/zip"),
        ("legacy.doc", "application/msword"),
        ("spec.docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"),
        ("sheet.xls", "application/vnd.ms-excel"),
        ("sheet.xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
        ("deck.ppt", "application/vnd.ms-powerpoint"),
        ("deck.pptx", "application/vnd.openxmlformats-officedocument.presentationml.presentation"),
        ("archive.unknownext", "application/octet-stream"),
        ("noextension", "application/octet-stream"),
    ]
    for (name, mime) in expectedMimes {
        #expect(ComposeAttachment.inferContentType(forFilename: name) == mime, "MIME mismatch for \(name)")
    }

    #expect(ComposeAttachment.sfSymbolName(forFilename: "deck.pdf", contentType: "application/pdf") == "doc.richtext")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "shot.png", contentType: "image/png") == "photo")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "bundle.zip", contentType: "application/zip") == "doc.zipper")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "budget.xlsx", contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet") == "tablecells")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "notes.txt", contentType: "text/plain") == "doc.text")

    #expect(ComposeAttachment.formattedByteSize(0) == "0 B")
    #expect(ComposeAttachment.formattedByteSize(512) == "512 B")
    #expect(ComposeAttachment.formattedByteSize(1024) == "1 KB")
    #expect(ComposeAttachment.formattedByteSize(1536) == "1.5 KB")
    #expect(ComposeAttachment.formattedByteSize(2 * 1024 * 1024) == "2 MB")
    #expect(ComposeAttachment.formattedByteSize(2_621_440) == "2.5 MB")

    // ComposeAttachment readiness for send
    let uploading = ComposeAttachment(filename: "a.pdf", contentType: "application/pdf", sizeBytes: 100, isUploading: true)
    #expect(uploading.outboxRef == nil)
    let errored = ComposeAttachment(uploadId: "up-1", filename: "a.pdf", contentType: "application/pdf", sizeBytes: 100, isUploading: false, error: "failed")
    #expect(errored.outboxRef == nil)
    let ready = ComposeAttachment(uploadId: "up-1", filename: "a.pdf", contentType: "application/pdf", sizeBytes: 100, path: "/uploads/up-1", isUploading: false, error: nil)
    #expect(ready.outboxRef == OutboxAttachmentRef(uploadId: "up-1", filename: "a.pdf", contentType: "application/pdf", path: "/uploads/up-1"))
}

@Test func composeSignatureHelperInsertSwapAndPolishSplitWorkCleanly() {
    #expect(ComposeSignatureHelper.delimiter == "\n\n-- \n")

    // Normalization
    #expect(ComposeSignatureHelper.normalize(nil) == nil)
    #expect(ComposeSignatureHelper.normalize("   \n\t\r\n  ") == nil)
    #expect(ComposeSignatureHelper.normalize("\n\nBest,\r\nAlice Chen\n\n") == "Best,\nAlice Chen")

    let sigA = "Best,\nAlice (Work)"
    let sigB = "Cheers,\nAlice"

    // 1. Initial insert: empty body, drafted body, quoted reply, whitespace-only, idempotency
    let emptyWithSig = ComposeSignatureHelper.applyInitialSignature(body: "", signature: sigA)
    #expect(emptyWithSig == "\n\n-- \nBest,\nAlice (Work)")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: emptyWithSig, signature: sigA) == emptyWithSig)

    #expect(ComposeSignatureHelper.applyInitialSignature(body: "", signature: "  \n ") == "")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: "Hello", signature: nil) == "Hello")

    let draftWithSig = ComposeSignatureHelper.applyInitialSignature(body: "Hi Bob,\nLet's meet.\n", signature: sigA)
    #expect(draftWithSig == "Hi Bob,\nLet's meet.\n\n-- \nBest,\nAlice (Work)")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: draftWithSig, signature: sigA) == draftWithSig)

    let quotedReply = "\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?"
    let replyWithSig = ComposeSignatureHelper.applyInitialSignature(body: quotedReply, signature: sigA)
    #expect(replyWithSig == "\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?\n\n-- \nBest,\nAlice (Work)")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: replyWithSig, signature: sigA) == replyWithSig)

    // 2. Swap A -> B, A -> nil, nil -> B, A -> A, and whitespace/CRLF normalization
    let swappedAB = ComposeSignatureHelper.swapSignature(in: draftWithSig, from: sigA, to: sigB)
    #expect(swappedAB == "Hi Bob,\nLet's meet.\n\n-- \nCheers,\nAlice")

    let swappedEmptyAB = ComposeSignatureHelper.swapSignature(in: emptyWithSig, from: sigA, to: sigB)
    #expect(swappedEmptyAB == "\n\n-- \nCheers,\nAlice")

    let swappedANil = ComposeSignatureHelper.swapSignature(in: draftWithSig, from: sigA, to: nil)
    #expect(swappedANil == "Hi Bob,\nLet's meet.")

    let swappedEmptyANil = ComposeSignatureHelper.swapSignature(in: emptyWithSig, from: sigA, to: "   \n")
    #expect(swappedEmptyANil == "")

    let swappedNilB = ComposeSignatureHelper.swapSignature(in: "Hi Bob,", from: nil, to: sigB)
    #expect(swappedNilB == "Hi Bob,\n\n-- \nCheers,\nAlice")

    let swappedEmptyNilB = ComposeSignatureHelper.swapSignature(in: "", from: nil, to: sigB)
    #expect(swappedEmptyNilB == "\n\n-- \nCheers,\nAlice")

    // Idempotent swap: no duplicate delimiter
    #expect(ComposeSignatureHelper.swapSignature(in: draftWithSig, from: sigA, to: sigA) == draftWithSig)
    #expect(ComposeSignatureHelper.swapSignature(in: swappedNilB, from: nil, to: sigB) == swappedNilB)

    // Tolerates single-newline before `-- ` if user backspaced one blank line
    let tightBody = "Hi Bob,\n-- \nBest,\nAlice (Work)"
    #expect(ComposeSignatureHelper.swapSignature(in: tightBody, from: sigA, to: sigB) == "Hi Bob,\n\n-- \nCheers,\nAlice")

    // Preserves user reply typed above quoted text when swapping accounts
    let editedReply = "Yes, 3pm works!\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?\n\n-- \nBest,\nAlice (Work)"
    #expect(
        ComposeSignatureHelper.swapSignature(in: editedReply, from: sigA, to: sigB)
            == "Yes, 3pm works!\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?\n\n-- \nCheers,\nAlice"
    )

    // Manual deletion & custom edit resilience (never corrupts user body or duplicates `-- `)
    let manuallyDeleted = "Hi Bob,\nSee you at 3pm."
    #expect(ComposeSignatureHelper.swapSignature(in: manuallyDeleted, from: sigA, to: sigB) == manuallyDeleted)
    #expect(ComposeSignatureHelper.swapSignature(in: manuallyDeleted, from: sigA, to: nil) == manuallyDeleted)

    let manuallyEditedSig = "Hi Bob,\n\n-- \nCustom one-off signoff"
    #expect(ComposeSignatureHelper.swapSignature(in: manuallyEditedSig, from: sigA, to: sigB) == manuallyEditedSig)

    // 3. AI Polish splitBodyAndSignature + rejoin round-trip
    let split1 = ComposeSignatureHelper.splitBodyAndSignature(draftWithSig, signature: sigA)
    #expect(split1.editableBody == "Hi Bob,\nLet's meet.")
    #expect(split1.trailingSignatureBlock == "\n\n-- \nBest,\nAlice (Work)")
    #expect(split1.editableBody + split1.trailingSignatureBlock == draftWithSig)

    let polishedRejoined = ComposeSignatureHelper.rejoin(
        editableBody: "Hi Bob,\n\nCould we meet briefly tomorrow?\n",
        trailingSignatureBlock: split1.trailingSignatureBlock
    )
    #expect(polishedRejoined == "Hi Bob,\n\nCould we meet briefly tomorrow?\n\n-- \nBest,\nAlice (Work)")

    let splitEmpty = ComposeSignatureHelper.splitBodyAndSignature(emptyWithSig, signature: sigA)
    #expect(splitEmpty.editableBody == "")
    #expect(splitEmpty.trailingSignatureBlock == "\n\n-- \nBest,\nAlice (Work)")

    let splitNoSig = ComposeSignatureHelper.splitBodyAndSignature("Plain body\n\n---\nSection 2", signature: nil)
    #expect(splitNoSig.editableBody == "Plain body\n\n---\nSection 2")
    #expect(splitNoSig.trailingSignatureBlock == "")

    let splitManualRfc = ComposeSignatureHelper.splitBodyAndSignature("Plain body\n\n-- \nManual Sig", signature: nil)
    #expect(splitManualRfc.editableBody == "Plain body")
    #expect(splitManualRfc.trailingSignatureBlock == "\n\n-- \nManual Sig")
}

@Test func plumeApiClientUnixSocketRoundTripsComposeAttachmentsAndBccContract() async throws {
    let sockPath = "/tmp/plume-compose-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = try bindUnixSocketForTest(at: sockPath)
    defer { Darwin.close(listenFd) }
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<4 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            let resultObj: Any
            switch method {
            case "attachments.upload":
                let filename = params["filename"] as? String ?? "attachment.bin"
                let contentType = params["content_type"] as? String ?? "application/octet-stream"
                let b64 = params["data_base64"] as? String ?? ""
                let size = Data(base64Encoded: b64)?.count ?? 0
                resultObj = [
                    "upload_id": "up-abc-123",
                    "filename": filename,
                    "content_type": contentType,
                    "size_bytes": size,
                    "path": "/tmp/uploads/up-abc-123",
                ]
            case "attachments.delete":
                resultObj = ["deleted": true]
            case "drafts.save":
                resultObj = [
                    "uid": 77,
                    "message_id": "work:Drafts:77",
                ]
            case "send.enqueue":
                resultObj = [
                    "id": "outbox-1",
                    "idempotency_key": params["idempotency_key"] as? String ?? "k",
                    "account_id": params["account_id"] as? String ?? "work",
                    "subject": params["subject"] as? String ?? "",
                    "to": params["to"] ?? [],
                    "status": "undo_window",
                    "undo_until_ts": 1_735_300_010,
                    "send_at_ts": NSNull(),
                    "attempts": 0,
                    "last_error": NSNull(),
                    "created_at_ts": 1_735_300_000,
                    "updated_at_ts": 1_735_300_000,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let payloadBytes = Data("PDF-HELLO-WORLD".utf8)

    let uploaded = try await client.uploadAttachment(
        filename: "report.pdf",
        contentType: "application/pdf",
        data: payloadBytes
    )
    #expect(uploaded.uploadId == "up-abc-123")
    #expect(uploaded.filename == "report.pdf")
    #expect(uploaded.contentType == "application/pdf")
    #expect(uploaded.sizeBytes == payloadBytes.count)
    #expect(uploaded.path == "/tmp/uploads/up-abc-123")

    let deleted = try await client.deleteAttachment(uploadId: uploaded.uploadId)
    #expect(deleted == true)

    let draftRes = try await client.saveDraft(
        accountId: "work",
        replaceUid: 55,
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        cc: [EmailAddress(address: "cc@example.com")],
        bcc: [EmailAddress(name: "Secret", address: "bcc@example.com")],
        subject: "Q4 Update",
        textBody: "Draft body"
    )
    #expect(draftRes.uid == 77)
    #expect(draftRes.messageId == "work:Drafts:77")

    let outbox = try await client.enqueueSend(
        accountId: "work",
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        cc: [EmailAddress(address: "cc@example.com")],
        bcc: [EmailAddress(name: "Secret", address: "bcc@example.com")],
        subject: "Q4 Update",
        textBody: "Final body",
        inReplyTo: "<m1@example.com>",
        attachments: [uploaded.outboxRef],
        undoWindowSecs: 10
    )
    #expect(outbox.id == "outbox-1")
    #expect(outbox.status == .undoWindow)

    await serverTask.value

    #expect(box.requests.map { $0["method"] as? String } == [
        "attachments.upload",
        "attachments.delete",
        "drafts.save",
        "send.enqueue",
    ])

    let uploadParams = box.requests[0]["params"] as? [String: Any]
    #expect(uploadParams?["filename"] as? String == "report.pdf")
    #expect(uploadParams?["content_type"] as? String == "application/pdf")
    #expect(uploadParams?["data_base64"] as? String == payloadBytes.base64EncodedString())

    let deleteParams = box.requests[1]["params"] as? [String: Any]
    #expect(deleteParams?["upload_id"] as? String == "up-abc-123")

    let draftParams = box.requests[2]["params"] as? [String: Any]
    let draftBcc = draftParams?["bcc"] as? [[String: Any]]
    #expect(draftBcc?.count == 1)
    #expect(draftBcc?.first?["address"] as? String == "bcc@example.com")
    let draftCc = draftParams?["cc"] as? [[String: Any]]
    #expect(draftCc?.first?["address"] as? String == "cc@example.com")

    let sendParams = box.requests[3]["params"] as? [String: Any]
    let sendBcc = sendParams?["bcc"] as? [[String: Any]]
    #expect(sendBcc?.count == 1)
    #expect(sendBcc?.first?["address"] as? String == "bcc@example.com")
    let sendAttachments = sendParams?["attachments"] as? [[String: Any]]
    #expect(sendAttachments?.count == 1)
    #expect(sendAttachments?.first?["upload_id"] as? String == "up-abc-123")
    #expect(sendAttachments?.first?["filename"] as? String == "report.pdf")
    #expect(sendAttachments?.first?["content_type"] as? String == "application/pdf")
    #expect(sendAttachments?.first?["path"] as? String == "/tmp/uploads/up-abc-123")
}

@Test func plumeApiClientRejectsOversizedAttachmentBeforeTransport() async {
    let client = PlumeAPIClient(config: .localSocket(path: "/tmp/plume-nonexistent-\(UUID().uuidString).sock"))
    let oversized = Data(count: ComposeAttachmentLimits.maxTotalBytes + 1)

    do {
        _ = try await client.uploadAttachment(
            filename: "huge.bin",
            contentType: "application/octet-stream",
            data: oversized
        )
        Issue.record("Expected attachmentTooLarge error")
    } catch let error as PlumeClientError {
        if case .attachmentTooLarge(let maxBytes) = error {
            #expect(maxBytes == ComposeAttachmentLimits.maxTotalBytes)
            #expect((error.errorDescription ?? "").contains("25 MB"))
        } else {
            Issue.record("Expected attachmentTooLarge, got \(error)")
        }
    } catch {
        Issue.record("Unexpected error type: \(error)")
    }
}

@Test func plumeApiClientRemoteHttpUploadsAttachmentBinary() async throws {
    let listenFd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var reuse: Int32 = 1
    _ = setsockopt(listenFd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    var boundAddr = sockaddr_in()
    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameRes = withUnsafeMutablePointer(to: &boundAddr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.getsockname(listenFd, sa, &addrLen)
        }
    }
    #expect(nameRes == 0)
    let port = UInt16(bigEndian: boundAddr.sin_port)

    final class HttpCapture: @unchecked Sendable {
        var requestHead: String = ""
        var bodyBytes: Data = Data()
    }
    let capture = HttpCapture()

    let serverTask = startDedicatedThread {
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        let sep = Data("\r\n\r\n".utf8)
        var contentLength = 0
        var headerEndOffset: Int?

        while true {
            let n = Darwin.read(conn, &chunk, chunk.count)
            if n <= 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if headerEndOffset == nil, let range = raw.range(of: sep) {
                headerEndOffset = range.upperBound
                let headStr = String(decoding: raw[..<range.lowerBound], as: UTF8.self)
                capture.requestHead = headStr
                for line in headStr.components(separatedBy: "\r\n") {
                    if line.lowercased().hasPrefix("content-length:") {
                        let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                        contentLength = Int(val) ?? 0
                    }
                }
            }
            if let start = headerEndOffset, raw.count - start >= contentLength {
                capture.bodyBytes = Data(raw[start..<(start + contentLength)])
                break
            }
        }

        let respBody = Data("""
        {"upload_id":"http-up-9","filename":"notes.txt","content_type":"text/plain","size_bytes":\(capture.bodyBytes.count),"path":"/srv/uploads/http-up-9"}
        """.utf8)
        let respHead = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(respBody.count)\r\nConnection: close\r\n\r\n"
        var fullResp = Data(respHead.utf8)
        fullResp.append(respBody)
        _ = fullResp.withUnsafeBytes { ptr in
            Darwin.write(conn, ptr.baseAddress, fullResp.count)
        }
    }

    let baseURL = try #require(URL(string: "http://127.0.0.1:\(port)"))
    let client = PlumeAPIClient(config: .remoteHTTP(baseURL: baseURL, token: "secret-tok"))
    let body = Data("hello remote binary".utf8)

    let res = try await client.uploadAttachment(
        filename: "notes.txt",
        contentType: "text/plain",
        data: body
    )
    await serverTask.value

    #expect(res.uploadId == "http-up-9")
    #expect(res.filename == "notes.txt")
    #expect(res.contentType == "text/plain")
    #expect(res.sizeBytes == body.count)
    #expect(capture.requestHead.hasPrefix("POST /api/attachments/upload?"))
    #expect(capture.requestHead.contains("filename=notes.txt"))
    #expect(capture.requestHead.lowercased().contains("authorization: bearer secret-tok"))
    #expect(capture.bodyBytes == body)
}

@Test func composeRecipientValidationAndAttachmentQuotaHelpersWorkCleanly() {
    // 1. Valid To + Cc + Bcc
    let full = ComposeRecipientValidation.validate(
        to: "Alice <alice@example.com>, bob@example.com",
        cc: "carol@example.com",
        bcc: "Audit <audit@example.com>"
    )
    #expect(full.isValid == true)
    #expect(full.to.map(\.address) == ["alice@example.com", "bob@example.com"])
    #expect(full.cc.map(\.address) == ["carol@example.com"])
    #expect(full.bcc.map(\.address) == ["audit@example.com"])

    // 2. Bcc-only send is allowed when Bcc is valid
    let bccOnly = ComposeRecipientValidation.validate(
        to: "",
        cc: "",
        bcc: "secret@example.com"
    )
    #expect(bccOnly.isValid == true)
    #expect(bccOnly.to.isEmpty)
    #expect(bccOnly.bcc.map(\.address) == ["secret@example.com"])

    // 3. Invalid Bcc fails validation even when To is valid
    let invalidBcc = ComposeRecipientValidation.validate(
        to: "alice@example.com",
        cc: "",
        bcc: "not-an-email"
    )
    #expect(invalidBcc.isValid == false)

    // 4. Empty To and empty Bcc fails validation even when Cc is present
    let ccOnly = ComposeRecipientValidation.validate(
        to: "",
        cc: "carol@example.com",
        bcc: ""
    )
    #expect(ccOnly.isValid == false)

    // 5. Cumulative attachment quota ignores failed attachments
    let attOk = ComposeAttachment(
        uploadId: "u1",
        filename: "deck.pdf",
        sizeBytes: 15 * 1024 * 1024,
        isUploading: false
    )
    let attFailed = ComposeAttachment(
        filename: "broken.zip",
        sizeBytes: 20 * 1024 * 1024,
        isUploading: false,
        error: "upload failed"
    )
    let attUploading = ComposeAttachment(
        filename: "img.png",
        sizeBytes: 5 * 1024 * 1024,
        isUploading: true
    )
    let list = [attOk, attFailed, attUploading]
    #expect(ComposeAttachmentLimits.totalBytes(of: list) == 20 * 1024 * 1024)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingAttachments: list, addingBytes: 5 * 1024 * 1024) == false)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingAttachments: list, addingBytes: 5 * 1024 * 1024 + 1) == true)

    // 6. Deterministic clipboard image filename
    let fixedDate = Date(timeIntervalSince1970: 1_767_000_000) // 2025-12-29 09:20:00 UTC
    #expect(ComposeAttachment.clipboardImageFilename(date: fixedDate) == "screenshot-20251229-092000.png")
}

@Test func composeSignatureHelperHandlesTrailingHorizontalWhitespace() {
    let sigSpaces = "Best,\nAlice "
    let sigTabs = "Best,  \t\nAlice \t"

    #expect(ComposeSignatureHelper.normalize(sigSpaces) == "Best,\nAlice")
    #expect(ComposeSignatureHelper.normalize(sigTabs) == "Best,\nAlice")

    // Idempotent initial insert (must not duplicate `-- ` on re-apply)
    let first = ComposeSignatureHelper.applyInitialSignature(body: "Hi Bob,", signature: sigSpaces)
    #expect(first == "Hi Bob,\n\n-- \nBest,\nAlice")
    let second = ComposeSignatureHelper.applyInitialSignature(body: first, signature: sigSpaces)
    #expect(second == first)

    // Clean replacement and clean removal via swapSignature
    let replaced = ComposeSignatureHelper.swapSignature(in: first, from: sigSpaces, to: "Cheers,\nBob ")
    #expect(replaced == "Hi Bob,\n\n-- \nCheers,\nBob")

    let removed = ComposeSignatureHelper.swapSignature(in: first, from: sigTabs, to: nil)
    #expect(removed == "Hi Bob,")
}

@Test func composePolishApplyDoesNotResurrectSignatureAfterAccountSwitch() {
    let workSig = "Work Sig"
    let personalSig = "Personal Sig"

    // 1. Account A ("Work Sig") starts polish
    let initialBody = ComposeSignatureHelper.applyInitialSignature(body: "Original draft", signature: workSig)
    #expect(initialBody == "Original draft\n\n-- \nWork Sig")
    let split = ComposeSignatureHelper.splitBodyAndSignature(initialBody, signature: workSig)
    #expect(split.editableBody == "Original draft")
    #expect(split.trailingSignatureBlock == "\n\n-- \nWork Sig")

    // 2. Staying on Account A -> applying polish preserves "Work Sig"
    let appliedSameAccount = ComposeSignatureHelper.applyPolishedBody(
        "Polished draft",
        toCurrentBody: initialBody,
        activeSignature: workSig
    )
    #expect(appliedSameAccount == "Polished draft\n\n-- \nWork Sig")

    // 3. Switching Account A ("Work Sig") -> Account B (nil) while polish is open -> applying polish
    //    must NOT resurrect "Work Sig"
    let bodyAfterSwitchToNil = ComposeSignatureHelper.swapSignature(
        in: initialBody,
        from: workSig,
        to: nil
    )
    #expect(bodyAfterSwitchToNil == "Original draft")
    let appliedAfterSwitchToNil = ComposeSignatureHelper.applyPolishedBody(
        "Polished draft",
        toCurrentBody: bodyAfterSwitchToNil,
        activeSignature: nil
    )
    #expect(appliedAfterSwitchToNil == "Polished draft")
    #expect(!appliedAfterSwitchToNil.contains("Work Sig"))

    // 4. Switching Account A ("Work Sig") -> Account C ("Personal Sig") -> applying polish
    //    preserves "Personal Sig" and does not resurrect "Work Sig"
    let bodyAfterSwitchToPersonal = ComposeSignatureHelper.swapSignature(
        in: initialBody,
        from: workSig,
        to: personalSig
    )
    let appliedAfterSwitchToPersonal = ComposeSignatureHelper.applyPolishedBody(
        "Polished draft",
        toCurrentBody: bodyAfterSwitchToPersonal,
        activeSignature: personalSig
    )
    #expect(appliedAfterSwitchToPersonal == "Polished draft\n\n-- \nPersonal Sig")
}

@Test func plumeApiClientRemoteHttpEncodesPlusSignsInUploadQuery() async throws {
    let listenFd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var reuse: Int32 = 1
    _ = setsockopt(listenFd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    var boundAddr = sockaddr_in()
    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameRes = withUnsafeMutablePointer(to: &boundAddr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.getsockname(listenFd, sa, &addrLen)
        }
    }
    #expect(nameRes == 0)
    let port = UInt16(bigEndian: boundAddr.sin_port)

    final class HttpCapture: @unchecked Sendable {
        var requestLine: String = ""
    }
    let capture = HttpCapture()

    let serverTask = startDedicatedThread {
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        let sep = Data("\r\n\r\n".utf8)
        var contentLength = 0
        var headerEndOffset: Int?

        while true {
            let n = Darwin.read(conn, &chunk, chunk.count)
            if n <= 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if headerEndOffset == nil, let range = raw.range(of: sep) {
                headerEndOffset = range.upperBound
                let headStr = String(decoding: raw[..<range.lowerBound], as: UTF8.self)
                capture.requestLine = headStr.components(separatedBy: "\r\n").first ?? ""
                for line in headStr.components(separatedBy: "\r\n") {
                    if line.lowercased().hasPrefix("content-length:") {
                        let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                        contentLength = Int(val) ?? 0
                    }
                }
            }
            if let start = headerEndOffset, raw.count - start >= contentLength {
                break
            }
        }

        let respBody = Data("""
        {"upload_id":"http-plus-1","filename":"C++_Notes.pdf","content_type":"image/svg+xml","size_bytes":4,"path":"/srv/uploads/http-plus-1"}
        """.utf8)
        let respHead = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(respBody.count)\r\nConnection: close\r\n\r\n"
        var fullResp = Data(respHead.utf8)
        fullResp.append(respBody)
        _ = fullResp.withUnsafeBytes { ptr in
            Darwin.write(conn, ptr.baseAddress, fullResp.count)
        }
    }

    let baseURL = try #require(URL(string: "http://127.0.0.1:\(port)"))
    let client = PlumeAPIClient(config: .remoteHTTP(baseURL: baseURL, token: "tok"))

    _ = try await client.uploadAttachment(
        filename: "C++_Notes.pdf",
        contentType: "image/svg+xml",
        data: Data("svg!".utf8)
    )
    await serverTask.value

    // Extract raw query from "POST /api/attachments/upload?<query> HTTP/1.1"
    let parts = capture.requestLine.split(separator: " ")
    let target = parts.count >= 2 ? String(parts[1]) : ""
    let query = target.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
    #expect(!query.contains("+"), "raw query must percent-encode '+' as %2B: \(query)")
    #expect(query.contains("C%2B%2B_Notes.pdf"), "filename '+' must be %2B: \(query)")
    #expect(query.contains("svg%2Bxml"), "content_type '+' must be %2B: \(query)")

    // Verify application/x-www-form-urlencoded decoding (as performed by Axum Query / serde_urlencoded)
    var decodedParams: [String: String] = [:]
    for pair in query.split(separator: "&") {
        let kv = pair.split(separator: "=", maxSplits: 1)
        if kv.count == 2 {
            let k = String(kv[0]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            let v = String(kv[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            decodedParams[k] = v
        }
    }
    #expect(decodedParams["filename"] == "C++_Notes.pdf")
    #expect(decodedParams["content_type"] == "image/svg+xml")
}

@Test func mailRuleModelsCodableWireRoundTripAndLaunchOptions() throws {
    let rawJson = """
    {
      "id": "rule-stripe-1",
      "name": "Star Stripe Invoices",
      "enabled": true,
      "account_id": "work",
      "match_mode": "all",
      "conditions": [
        { "field": "from_domain", "op": "equals", "value": "stripe.com" },
        { "field": "subject", "op": "contains", "value": "Invoice" },
        { "field": "has_attachment", "op": "is", "value": "true" }
      ],
      "actions": [
        { "kind": "star", "value": null },
        { "kind": "set_category", "value": "primary" },
        { "kind": "mark_needs_reply", "value": "true" }
      ],
      "stop_processing": true,
      "priority": 10,
      "hit_count": 7,
      "last_hit_ts": 1735276800,
      "created_at_ts": 1735000000,
      "updated_at_ts": 1735276800
    }
    """.data(using: .utf8)!

    let decoded = try JSONDecoder().decode(MailRule.self, from: rawJson)
    #expect(decoded.id == "rule-stripe-1")
    #expect(decoded.name == "Star Stripe Invoices")
    #expect(decoded.enabled == true)
    #expect(decoded.accountId == "work")
    #expect(decoded.matchMode == .all)
    #expect(decoded.conditions.count == 3)
    #expect(decoded.conditions[0].field == .fromDomain)
    #expect(decoded.conditions[0].op == .equals)
    #expect(decoded.conditions[0].value == "stripe.com")
    #expect(decoded.actions.count == 3)
    #expect(decoded.actions[0].kind == .star)
    #expect(decoded.actions[1].kind == .setCategory)
    #expect(decoded.actions[1].value == "primary")
    #expect(decoded.stopProcessing == true)
    #expect(decoded.priority == 10)
    #expect(decoded.hitCount == 7)
    #expect(decoded.lastHitTs == 1_735_276_800)

    // Re-encode and verify client UUIDs are not serialized into wire JSON
    let encodedData = try JSONEncoder().encode(decoded)
    let encodedObj = try #require(try JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
    let encodedConds = try #require(encodedObj["conditions"] as? [[String: Any]])
    let encodedActs = try #require(encodedObj["actions"] as? [[String: Any]])
    #expect(encodedConds[0]["id"] == nil)
    #expect(encodedConds[0]["field"] as? String == "from_domain")
    #expect(encodedActs[0]["id"] == nil)
    #expect(encodedActs[1]["kind"] as? String == "set_category")

    let roundTripped = try JSONDecoder().decode(MailRule.self, from: encodedData)
    #expect(roundTripped == decoded)

    // RuleRunResult decodes cleanly with minimal fields using safe defaults
    let minimalRunJson = #"{"matched_count": 2}"#.data(using: .utf8)!
    let minimalRun = try JSONDecoder().decode(RuleRunResult.self, from: minimalRunJson)
    #expect(minimalRun.matchedCount == 2)
    #expect(minimalRun.affectedMessageIds.isEmpty)
    #expect(minimalRun.affectedAccountIds.isEmpty)
    #expect(minimalRun.affectedMessages.isEmpty)

    // Full AiParseRuleResult decode
    let aiParseJson = """
    {
      "rule": {
        "id": "draft-1",
        "name": "Archive CI",
        "enabled": true,
        "account_id": null,
        "match_mode": "any",
        "conditions": [
          { "field": "subject", "op": "not_contains", "value": "urgent" }
        ],
        "actions": [
          { "kind": "archive" },
          { "kind": "mark_read" }
        ]
      },
      "explanation": "Archives non-urgent messages and marks them read.",
      "preview": {
        "matched_count": 1,
        "samples": []
      }
    }
    """.data(using: .utf8)!
    let parsed = try JSONDecoder().decode(AiParseRuleResult.self, from: aiParseJson)
    #expect(parsed.rule.matchMode == .any)
    #expect(parsed.rule.stopProcessing == false)
    #expect(parsed.rule.hitCount == 0)
    #expect(parsed.explanation.contains("Archives"))
    #expect(parsed.preview.matchedCount == 1)

    // Launch options --open-settings rules & env var
    let optsArg = PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--open-settings", "rules"], environment: [:])
    #expect(optsArg.openSettingsTab == "rules")
    let optsEnv = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_OPEN_SETTINGS": "RULES"])
    #expect(optsEnv.openSettingsTab == "rules")
}

@Test func mailRuleHelperDraftsValidationSummariesAndTemplates() {
    // 1. Custom domain -> targets from_domain
    let stripeDraft = MailRuleHelper.draftForSender(
        address: "billing@mail.stripe.com",
        name: "Stripe Billing",
        accountId: "work",
        localeCode: "en"
    )
    #expect(stripeDraft.accountId == "work")
    #expect(stripeDraft.conditions.count == 1)
    #expect(stripeDraft.conditions[0].field == .fromDomain)
    #expect(stripeDraft.conditions[0].op == .equals)
    #expect(stripeDraft.conditions[0].value == "mail.stripe.com")
    #expect(MailRuleHelper.clientValidationError(for: stripeDraft, localeCode: "en") == nil)

    // 2. Freemail domain -> targets exact from address instead of whole domain
    for freemail in [
        "alice@gmail.com",
        "bob@qq.com",
        "carol@icloud.com",
        "dave@outlook.com",
        "erin@hotmail.com",
        "frank@yahoo.com",
        "grace@163.com",
        "heidi@126.com",
    ] {
        let draft = MailRuleHelper.draftForSender(
            address: freemail,
            name: nil,
            accountId: nil,
            localeCode: "zh-Hans"
        )
        #expect(draft.conditions.count == 1)
        #expect(draft.conditions[0].field == .from, "Expected .from for freemail \(freemail)")
        #expect(draft.conditions[0].op == .equals)
        #expect(draft.conditions[0].value == freemail)
        #expect(MailRuleHelper.clientValidationError(for: draft, localeCode: "zh-Hans") == nil)
    }

    // 3. Validation mirrors Rust rules
    var invalid = stripeDraft
    invalid.name = "   "
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.name = String(repeating: "a", count: 121)
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.conditions = []
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = []
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.conditions = [RuleCondition(field: .fromDomain, op: .equals, value: "bad domain")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = [RuleAction(kind: .moveToFolder, value: "../Trash")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = [RuleAction(kind: .setCategory, value: "invalid")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = [RuleAction(kind: .markNeedsReply, value: "maybe")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    // 4. Summaries & starter templates
    let enCond = MailRuleHelper.conditionSummary(for: stripeDraft, localeCode: "en")
    let zhCond = MailRuleHelper.conditionSummary(for: stripeDraft, localeCode: "zh-Hans")
    #expect(enCond.contains("mail.stripe.com"))
    #expect(zhCond.contains("mail.stripe.com"))

    let enAct = MailRuleHelper.actionSummary(for: stripeDraft, localeCode: "en")
    let zhAct = MailRuleHelper.actionSummary(for: stripeDraft, localeCode: "zh-Hans")
    #expect(!enAct.isEmpty)
    #expect(!zhAct.isEmpty)

    for locale in ["en", "zh-Hans"] {
        let templates = MailRuleHelper.starterTemplates(localeCode: locale)
        #expect(templates.count == 2)
        for tpl in templates {
            #expect(MailRuleHelper.clientValidationError(for: tpl, localeCode: locale) == nil)
        }
    }
}

@Test func mailRuleHelperNormalizesLooseAiInputsForEditor() {
    let loose = MailRule(
        id: "ai-draft-1",
        name: "  Clean promo & newsletters  ",
        enabled: true,
        accountId: nil,
        matchMode: .all,
        conditions: [
            RuleCondition(field: .hasAttachment, op: .equals, value: " TRUE "),
            RuleCondition(field: .hasUnsubscribe, op: .equals, value: "False"),
            RuleCondition(field: .category, op: .equals, value: " promo "),
            RuleCondition(field: .category, op: .isOp, value: "Newsletter"),
            RuleCondition(field: .fromDomain, op: .isOp, value: " @Mail.Stripe.COM. "),
            RuleCondition(field: .subject, op: .isOp, value: "  Invoice  "),
        ],
        actions: [
            RuleAction(kind: .markRead, value: "ignored"),
            RuleAction(kind: .star, value: "true"),
            RuleAction(kind: .archive, value: "Archive"),
            RuleAction(kind: .setCategory, value: " promo "),
            RuleAction(kind: .markNeedsReply, value: " TRUE "),
            RuleAction(kind: .moveToFolder, value: "  Finance/Receipts  "),
        ],
        stopProcessing: false,
        priority: 10
    )

    // Before normalization, loose category values ("promo") fail strict Swift validation
    #expect(MailRuleHelper.clientValidationError(for: loose, localeCode: "en") != nil)

    let normalized = MailRuleHelper.normalizedForEditor(loose)
    #expect(normalized.name == "Clean promo & newsletters")
    #expect(normalized.conditions[0].op == .isOp)
    #expect(normalized.conditions[0].value == "true")
    #expect(normalized.conditions[1].op == .isOp)
    #expect(normalized.conditions[1].value == "false")
    #expect(normalized.conditions[2].op == .isOp)
    #expect(normalized.conditions[2].value == "promotions")
    #expect(normalized.conditions[3].op == .isOp)
    #expect(normalized.conditions[3].value == "newsletters")
    #expect(normalized.conditions[4].op == .equals)
    #expect(normalized.conditions[4].value == "mail.stripe.com")
    #expect(normalized.conditions[5].op == .equals)
    #expect(normalized.conditions[5].value == "Invoice")

    #expect(normalized.actions[0].value == nil)
    #expect(normalized.actions[1].value == nil)
    #expect(normalized.actions[2].value == nil)
    #expect(normalized.actions[3].value == "promotions")
    #expect(normalized.actions[4].value == "true")
    #expect(normalized.actions[5].value == "Finance/Receipts")

    #expect(MailRuleHelper.clientValidationError(for: normalized, localeCode: "en") == nil)
}

@Test func plumeApiClientUnixSocketRoundTripsMailRulesContract() async throws {
    let sockPath = "/tmp/plume-rules-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class CaptureBox: @unchecked Sendable {
        let lock = NSLock()
        var requests: [(method: String, params: [String: Any])] = []
        var completion: (() -> Void)?
        var finished = false

        func record(method: String, params: [String: Any]) {
            lock.lock()
            requests.append((method, params))
            lock.unlock()
        }

        func snapshotRequests() -> [(method: String, params: [String: Any])] {
            lock.lock()
            defer { lock.unlock() }
            return requests
        }

        func markFinished() {
            lock.lock()
            finished = true
            let cb = completion
            completion = nil
            lock.unlock()
            cb?()
        }

        func waitFinished() async {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                lock.lock()
                if finished {
                    lock.unlock()
                    cont.resume()
                    return
                }
                completion = { cont.resume() }
                lock.unlock()
            }
        }
    }
    let box = CaptureBox()

    DispatchQueue.global(qos: .userInitiated).async {
        defer { box.markFinished() }
        let sampleRuleDict: [String: Any] = [
            "id": "rule-stripe-1",
            "name": "Star Stripe Invoices",
            "enabled": true,
            "account_id": "work",
            "match_mode": "all",
            "conditions": [
                ["field": "from_domain", "op": "equals", "value": "stripe.com"],
            ],
            "actions": [
                ["kind": "star", "value": NSNull()],
            ],
            "stop_processing": true,
            "priority": 10,
            "hit_count": 3,
            "last_hit_ts": 1_735_276_800,
            "created_at_ts": 1_735_000_000,
            "updated_at_ts": 1_735_276_800,
        ]
        let sampleMessageDict: [String: Any] = [
            "id": "work:INBOX:42",
            "account_id": "work",
            "folder_path": "INBOX",
            "uid": 42,
            "thread_id": "t-42",
            "subject": "Your Stripe Invoice",
            "from": ["name": "Stripe", "address": "billing@stripe.com"],
            "to": [["name": "Alice", "address": "alice@work.io"]],
            "date_ts": 1_735_276_800,
            "snippet": "Amount due $49",
            "is_read": false,
            "is_starred": false,
            "is_draft": false,
            "has_attachments": true,
            "needs_reply": false,
        ]

        for _ in 0..<6 {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            let ready = Darwin.poll(&pfd, 1, 30_000)
            guard ready > 0 else { break }

            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                var rpfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
                guard Darwin.poll(&rpfd, 1, 10_000) > 0 else { break }
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.record(method: method, params: params)

            let resultObj: Any
            switch method {
            case "rules.list":
                resultObj = [sampleRuleDict]
            case "rules.upsert":
                resultObj = sampleRuleDict
            case "rules.delete":
                resultObj = ["deleted": true]
            case "rules.preview":
                resultObj = [
                    "matched_count": 1,
                    "samples": [sampleMessageDict],
                ]
            case "rules.run":
                resultObj = [
                    "matched_count": 1,
                    "affected_message_ids": ["work:INBOX:42"],
                    "affected_account_ids": ["work"],
                    "affected_messages": [
                        [
                            "message_id": "work:INBOX:42",
                            "account_id": "work",
                            "original_folder": "INBOX",
                            "uid": 42,
                            "marked_read": false,
                            "starred": true,
                            "moved_to_folder": NSNull(),
                            "category_changed": "primary",
                        ]
                    ],
                ]
            case "ai.parse_rule":
                resultObj = [
                    "rule": sampleRuleDict,
                    "explanation": "Stars invoices from stripe.com.",
                    "preview": [
                        "matched_count": 1,
                        "samples": [sampleMessageDict],
                    ],
                ]
            default:
                resultObj = NSNull()
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let draft = MailRule(
        id: "rule-stripe-1",
        name: "Star Stripe Invoices",
        enabled: true,
        accountId: "work",
        matchMode: .all,
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [RuleAction(kind: .star)],
        stopProcessing: true,
        priority: 10
    )

    let listed = try await client.listMailRules()
    let saved = try await client.upsertMailRule(draft)
    let preview = try await client.previewMailRule(draft, limit: 6)
    let runRes = try await client.runMailRule(id: "rule-stripe-1")
    let aiParsed = try await client.aiParseMailRule(prompt: "Star Stripe invoices", accountId: "work", targetLanguage: "en")
    let deleted = try await client.deleteMailRule(id: "rule-stripe-1")
    await box.waitFinished()

    #expect(listed.count == 1)
    #expect(listed[0].id == "rule-stripe-1")
    #expect(listed[0].hitCount == 3)
    #expect(saved.name == "Star Stripe Invoices")
    #expect(preview.matchedCount == 1)
    #expect(preview.samples.first?.id == "work:INBOX:42")
    #expect(runRes.matchedCount == 1)
    #expect(runRes.affectedMessageIds == ["work:INBOX:42"])
    #expect(runRes.affectedMessages.first?.starred == true)
    #expect(runRes.affectedMessages.first?.categoryChanged == .primary)
    #expect(aiParsed.rule.id == "rule-stripe-1")
    #expect(aiParsed.explanation == "Stars invoices from stripe.com.")
    #expect(aiParsed.preview.matchedCount == 1)
    #expect(deleted == true)

    let methods = box.requests.map(\.method)
    #expect(methods == ["rules.list", "rules.upsert", "rules.preview", "rules.run", "ai.parse_rule", "rules.delete"])
    #expect(box.requests[2].params["limit"] as? Int == 6)
    #expect(box.requests[3].params["rule_id"] as? String == "rule-stripe-1")
    #expect(box.requests[4].params["prompt"] as? String == "Star Stripe invoices")
    #expect(box.requests[4].params["account_id"] as? String == "work")
    #expect(box.requests[4].params["target_language"] as? String == "en")
    #expect(box.requests[5].params["rule_id"] as? String == "rule-stripe-1")
}

@Test func searchQueryParserParityAndChipMutations() throws {
    // 1. Full operator + quoted phrase + free-text parsing (parity with Rust plume-core::search)
    let raw = #"from:github TO:alice@example.com has:attachment is:unread is:starred category:primary after:2026-03-01 before:2026-03-31 account:demo-gmail "SQLite WAL" invoice"#
    let parsed = SearchQueryParser.parse(raw)
    #expect(parsed.from == ["github"])
    #expect(parsed.to == ["alice@example.com"])
    #expect(parsed.hasAttachment == true)
    #expect(parsed.isRead == false)
    #expect(parsed.isStarred == true)
    #expect(parsed.category == .primary)
    #expect(parsed.afterDate == "2026-03-01")
    #expect(parsed.afterTs == 1_772_323_200)
    #expect(parsed.beforeDate == "2026-03-31")
    #expect(parsed.beforeTs == 1_775_001_599)
    #expect(parsed.account == "demo-gmail")
    #expect(parsed.textTerms == ["SQLite WAL", "invoice"])
    #expect(!parsed.isEmpty)
    #expect(parsed.hasStructuredFilters)

    // 2. Quoted values with spaces & aliases (including ZH category aliases)
    let quoted = SearchQueryParser.parse(#"from:"Cloud Weekly" account:"Personal Gmail" has:attachments is:read category:推广 after:2024/02/29"#)
    #expect(quoted.from == ["Cloud Weekly"])
    #expect(quoted.account == "Personal Gmail")
    #expect(quoted.hasAttachment == true)
    #expect(quoted.isRead == true)
    #expect(quoted.category == .promotions)
    #expect(quoted.afterDate == "2024-02-29")
    #expect(quoted.afterTs == 1_709_164_800)

    // 3. Invalid dates, URLs, and unrecognized colons preserved as text_terms
    let fallback = SearchQueryParser.parse("Re: invoice https://example.com/a:b after:2023-02-29 before:2026-13-01 is:unknown from:")
    #expect(!fallback.hasStructuredFilters)
    #expect(fallback.textTerms == [
        "Re:",
        "invoice",
        "https://example.com/a:b",
        "after:2023-02-29",
        "before:2026-13-01",
        "is:unknown",
        "from:",
    ])

    // 4. Canonical serialization round-trip idempotence
    let messy = #"invoice account:"Personal Gmail" from:"Cloud Weekly" from:stripe is:unread is:starred has:attachment category:promotions after:2026/01/05 before:2026-01-12 "SQLite WAL" 发票"#
    let p1 = SearchQueryParser.parse(messy)
    let serialized = p1.toQueryString()
    #expect(serialized == #"from:"Cloud Weekly" from:stripe has:attachment is:unread is:starred category:promotions after:2026-01-05 before:2026-01-12 account:"Personal Gmail" invoice "SQLite WAL" 发票"#)
    let p2 = SearchQueryParser.parse(serialized)
    #expect(p2 == p1)
    #expect(p2.toQueryString() == serialized)

    // 5. Chip extraction, add, update, and remove
    let chips = SearchQueryParser.extractChips(from: #"from:github from:"Cloud Weekly" has:attachment is:unread category:promotions after:2026-12-23 invoice"#)
    #expect(chips.count == 6)
    #expect(chips[0].kind == .from && chips[0].value == "github")
    #expect(chips[1].kind == .from && chips[1].value == "Cloud Weekly")
    #expect(chips[2].kind == .hasAttachment)
    #expect(chips[3].kind == .readState && chips[3].value == "unread")
    #expect(chips[4].kind == .category && chips[4].value == "promotions")
    #expect(chips[5].kind == .after && chips[5].value == "2026-12-23")

    // Remove second from chip -> keeps first from + all other chips + text term
    let afterRemove = SearchQueryParser.removingChip(chips[1], from: #"from:github from:"Cloud Weekly" has:attachment is:unread category:promotions after:2026-12-23 invoice"#)
    #expect(afterRemove == "from:github has:attachment is:unread category:promotions after:2026-12-23 invoice")

    // Update category chip from promotions -> primary
    let afterUpdate = SearchQueryParser.updatingChip(chips[4], newValue: "primary", in: afterRemove)
    #expect(afterUpdate == "from:github has:attachment is:unread category:primary after:2026-12-23 invoice")

    // Update readState chip unread -> read
    let readChip = SearchQueryParser.extractChips(from: afterUpdate).first { $0.kind == .readState }!
    let afterReadToggle = SearchQueryParser.updatingChip(readChip, newValue: "read", in: afterUpdate)
    #expect(afterReadToggle == "from:github has:attachment is:read category:primary after:2026-12-23 invoice")

    // Add starred chip
    let withStar = SearchQueryParser.applyingChip(SearchFilterChip(kind: .starred, value: "true"), to: afterReadToggle)
    #expect(withStar == "from:github has:attachment is:read is:starred category:primary after:2026-12-23 invoice")

    // 6. AiParseSearchResult Codable decoding
    let aiJson = """
    {
      "structured_query": "from:github has:attachment is:unread after:2026-12-23",
      "parsed": {
        "from": ["github"],
        "to": [],
        "has_attachment": true,
        "is_read": false,
        "is_starred": null,
        "category": null,
        "after_date": "2026-12-23",
        "after_ts": 1766448000,
        "before_date": null,
        "before_ts": null,
        "account": null,
        "text_terms": []
      },
      "explanation": "Matched unread GitHub emails with attachments since 2026-12-23."
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(AiParseSearchResult.self, from: aiJson)
    #expect(decoded.structuredQuery == "from:github has:attachment is:unread after:2026-12-23")
    #expect(decoded.parsed.from == ["github"])
    #expect(decoded.parsed.hasAttachment == true)
    #expect(decoded.parsed.isRead == false)
    #expect(decoded.parsed.afterDate == "2026-12-23")
    #expect(decoded.parsed.afterTs == 1_766_448_000)
    #expect(decoded.explanation.contains("GitHub"))

    // 7. Launch options --search & PLUME_SEARCH
    let cliSearch = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--demo", "--search", "from:github has:attachment is:unread"],
        environment: [:]
    )
    #expect(cliSearch.initialSearchQuery == "from:github has:attachment is:unread")

    let envSearch = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: ["PLUME_SEARCH": "category:promotions is:starred"]
    )
    #expect(envSearch.initialSearchQuery == "category:promotions is:starred")

    // 8. Localized chip labels resolve cleanly in EN & ZH
    let allSampleChips: [SearchFilterChip] = [
        SearchFilterChip(kind: .from, value: "github"),
        SearchFilterChip(kind: .to, value: "alice@example.com"),
        SearchFilterChip(kind: .hasAttachment, value: "true"),
        SearchFilterChip(kind: .readState, value: "unread"),
        SearchFilterChip(kind: .readState, value: "read"),
        SearchFilterChip(kind: .starred, value: "true"),
        SearchFilterChip(kind: .category, value: "primary"),
        SearchFilterChip(kind: .after, value: "2026-12-23"),
        SearchFilterChip(kind: .before, value: "2026-12-30"),
        SearchFilterChip(kind: .account, value: "demo-gmail"),
    ]
    for locale in AppLanguage.supportedLocaleCodes {
        for chip in allSampleChips {
            let label = chip.localizedLabel(localeCode: locale, accountDisplayName: "Personal Gmail")
            #expect(!label.hasPrefix("search.chip."), "Unresolved chip label for \(chip.kind) in \(locale): \(label)")
            #expect(!label.isEmpty)
        }
    }
}

@Test func plumeApiClientUnixSocketRoundTripsAiParseSearchContract() async throws {
    let sockPath = "/tmp/plume-search-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class CaptureBox: @unchecked Sendable {
        let lock = NSLock()
        var method: String?
        var params: [String: Any] = [:]
        var completion: (() -> Void)?
        var finished = false

        func record(method: String, params: [String: Any]) {
            lock.lock()
            self.method = method
            self.params = params
            lock.unlock()
        }

        func markFinished() {
            lock.lock()
            finished = true
            let cb = completion
            completion = nil
            lock.unlock()
            cb?()
        }

        func waitFinished() async {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                lock.lock()
                if finished {
                    lock.unlock()
                    cont.resume()
                    return
                }
                completion = { cont.resume() }
                lock.unlock()
            }
        }
    }
    let box = CaptureBox()

    DispatchQueue.global(qos: .userInitiated).async {
        defer { box.markFinished() }
        var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
        guard Darwin.poll(&pfd, 1, 30_000) > 0 else { return }

        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            var rpfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&rpfd, 1, 10_000) > 0 else { break }
            let n = Darwin.read(conn, &chunk, chunk.count)
            if n <= 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if raw.contains(0x0A) { break }
        }
        guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
              let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
              let id = reqObj["id"] as? String,
              let method = reqObj["method"] as? String else {
            return
        }
        let params = reqObj["params"] as? [String: Any] ?? [:]
        box.record(method: method, params: params)

        let resultObj: [String: Any] = [
            "structured_query": "from:github has:attachment is:unread after:2026-12-23",
            "parsed": [
                "from": ["github"],
                "to": [],
                "has_attachment": true,
                "is_read": false,
                "is_starred": NSNull(),
                "category": NSNull(),
                "after_date": "2026-12-23",
                "after_ts": 1_766_448_000,
                "before_date": NSNull(),
                "before_ts": NSNull(),
                "account": NSNull(),
                "text_terms": [],
            ],
            "explanation": "解析为：GitHub 发来、含附件、未读、2026-12-23 之后的邮件",
        ]
        let respObj: [String: Any] = ["id": id, "result": resultObj]
        if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
            respData.append(0x0A)
            _ = respData.withUnsafeBytes { ptr in
                Darwin.write(conn, ptr.baseAddress, respData.count)
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let result = try await client.aiParseSearch(
        query: "上周 GitHub 发来的带附件未读邮件",
        locale: "zh-Hans",
        todayDate: "2026-12-30"
    )
    await box.waitFinished()

    #expect(box.method == "ai.parse_search")
    #expect(box.params["query"] as? String == "上周 GitHub 发来的带附件未读邮件")
    #expect(box.params["locale"] as? String == "zh-Hans")
    #expect(box.params["today_date"] as? String == "2026-12-30")
    #expect(result.structuredQuery == "from:github has:attachment is:unread after:2026-12-23")
    #expect(result.parsed.from == ["github"])
    #expect(result.parsed.hasAttachment == true)
    #expect(result.parsed.isRead == false)
    #expect(result.parsed.afterDate == "2026-12-23")
    #expect(result.explanation.contains("GitHub"))
}

@Test func searchCategoryAliasParityOperatorQuotingAndChipIdUniqueness() {
    // 1. Unified category alias table (exact parity with Rust plume-core & plume-ai)
    let expectedAliases: [(MailCategory, [String])] = [
        (.primary, ["primary", "MAIN", "important", "主要", "重要"]),
        (.promotions, ["promotions", "promotion", "promo", "ads", "ad", "推广", "促销", "广告"]),
        (.newsletters, ["newsletters", "newsletter", "subscriptions", "subscription", "订阅", "通讯", "简报"]),
        (.updates, ["updates", "update", "notifications", "notification", "更新", "通知", "动态"]),
    ]
    for (expected, aliases) in expectedAliases {
        for raw in aliases {
            let parsed = SearchQueryParser.parse("category:\(raw)")
            #expect(parsed.category == expected, "Expected \(expected) for alias \(raw)")
        }
    }

    // 2. Operator-like textTerms are quoted by toQueryString() so parse(toQueryString(q)) == q
    let q = StructuredSearchQuery(textTerms: [
        "from:github",
        "TO:alice@example.com",
        "has:attachment",
        "IS:unread",
        "category:primary",
        "after:2026-03-01",
        "before:2026-03-31",
        "account:work",
        "from:",
        "foo:bar",
        "plain",
    ])
    let serialized = q.toQueryString()
    #expect(
        serialized
            == #""from:github" "TO:alice@example.com" "has:attachment" "IS:unread" "category:primary" "after:2026-03-01" "before:2026-03-31" "account:work" from: foo:bar plain"#
    )
    let reparsed = SearchQueryParser.parse(serialized)
    #expect(reparsed == q)
    #expect(reparsed.toQueryString() == serialized)

    // 3. SearchFilterChip.id includes value for .from and .to so edits produce fresh identities
    let fromChipA = SearchFilterChip(kind: .from, value: "github", occurrenceIndex: 0)
    let fromChipB = SearchFilterChip(kind: .from, value: "stripe", occurrenceIndex: 0)
    let toChip = SearchFilterChip(kind: .to, value: "bob@example.com", occurrenceIndex: 1)
    #expect(fromChipA.id == "from:0:github")
    #expect(fromChipB.id == "from:0:stripe")
    #expect(fromChipA.id != fromChipB.id)
    #expect(toChip.id == "to:1:bob@example.com")
}

@Test func securityModelsDecodeFullReportAndLegacyMessageDetail() throws {
    let fullReportJson = """
    {
      "auth": { "spf": "fail", "dkim": "fail", "dmarc": "fail" },
      "reply_to": "verify-collect@free-mail.example",
      "risk_level": "high",
      "signals": [
        { "kind": "dmarc_fail", "severity": "high", "detail": "DMARC authentication failed" },
        { "kind": "display_name_spoof", "severity": "high", "detail": "Sender display name impersonates PayPal" }
      ],
      "mismatched_links": [
        {
          "display_text": "https://www.paypal.com/security/verify",
          "href": "https://evil-verify.example/auth",
          "display_host": "www.paypal.com",
          "target_host": "evil-verify.example"
        }
      ],
      "blocked_tracker_count": 2,
      "tracker_hosts": ["track.evil-verify.example"]
    }
    """.data(using: .utf8)!

    let report = try JSONDecoder().decode(MessageSecurityReport.self, from: fullReportJson)
    #expect(report.auth.spf == .fail)
    #expect(report.auth.dkim == .fail)
    #expect(report.auth.dmarc == .fail)
    #expect(report.auth.hasAnyResult == true)
    #expect(report.replyTo == "verify-collect@free-mail.example")
    #expect(report.riskLevel == .high)
    #expect(report.signals.count == 2)
    #expect(report.signals[0].kind == .dmarcFail)
    #expect(report.signals[1].kind == .displayNameSpoof)
    #expect(report.mismatchedLinks.count == 1)
    #expect(report.mismatchedLinks[0].displayHost == "www.paypal.com")
    #expect(report.mismatchedLinks[0].targetHost == "evil-verify.example")
    #expect(report.blockedTrackerCount == 2)
    #expect(report.trackerHosts == ["track.evil-verify.example"])

    // Legacy MessageDetail JSON without "security" field must decode cleanly to .empty
    let legacyDetailJson = """
    {
      "summary": {
        "id": "gmail:INBOX:200",
        "account_id": "gmail",
        "folder_path": "INBOX",
        "uid": 200,
        "thread_id": "t200",
        "subject": "Weekly sync",
        "from": { "name": "Alice", "address": "alice@company.com" },
        "to": [{ "address": "me@company.com" }],
        "date_ts": 1735276800,
        "snippet": "See you at 2pm",
        "is_read": true,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false
      },
      "cc": [],
      "references": [],
      "text_body": "See you at 2pm",
      "blocked_remote_count": 0,
      "remote_allowed": false,
      "sender_trusted": false,
      "attachments": []
    }
    """.data(using: .utf8)!

    let legacyDetail = try JSONDecoder().decode(MessageDetail.self, from: legacyDetailJson)
    #expect(legacyDetail.security == .empty)
    #expect(legacyDetail.security.riskLevel == .none)
    #expect(legacyDetail.security.auth.hasAnyResult == false)
    #expect(legacyDetail.security.blockedTrackerCount == 0)

    // Modern MessageDetail JSON with "security" embedded
    let modernDetailJson = """
    {
      "summary": {
        "id": "gmail:INBOX:109",
        "account_id": "gmail",
        "folder_path": "INBOX",
        "uid": 109,
        "thread_id": "t109",
        "subject": "Urgent: Verify your PayPal account",
        "from": { "name": "PayPal Security", "address": "alert@xn--paypl-9za.example" },
        "to": [{ "address": "me@gmail.com" }],
        "date_ts": 1735276800,
        "snippet": "Verify now",
        "is_read": false,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false
      },
      "cc": [],
      "references": [],
      "text_body": "Verify now",
      "blocked_remote_count": 2,
      "remote_allowed": false,
      "sender_trusted": false,
      "attachments": [],
      "security": {
        "auth": { "spf": "fail", "dkim": "none", "dmarc": "fail" },
        "reply_to": "collect@free-mail.example",
        "risk_level": "high",
        "signals": [
          { "kind": "dmarc_fail", "severity": "high", "detail": "DMARC failed" },
          { "kind": "punycode_or_homograph", "severity": "high", "detail": "Punycode sender" }
        ],
        "mismatched_links": [
          {
            "display_text": "https://www.paypal.com/security/verify",
            "href": "https://evil-verify.example/auth",
            "display_host": "www.paypal.com",
            "target_host": "evil-verify.example"
          }
        ],
        "blocked_tracker_count": 2,
        "tracker_hosts": ["track.evil-verify.example"]
      }
    }
    """.data(using: .utf8)!

    let modernDetail = try JSONDecoder().decode(MessageDetail.self, from: modernDetailJson)
    #expect(modernDetail.security.riskLevel == .high)
    #expect(modernDetail.security.auth.spf == .fail)
    #expect(modernDetail.security.auth.dkim == .none)
    #expect(modernDetail.security.blockedTrackerCount == 2)
    #expect(modernDetail.security.mismatchedLinks.count == 1)
}

@Test func suspiciousLinkInterceptorDetectsMismatchesAndPunycode() throws {
    let mismatched = [
        MismatchedLink(
            displayText: "https://www.paypal.com/security/verify",
            href: "https://evil-verify.example/auth?token=123",
            displayHost: "www.paypal.com",
            targetHost: "evil-verify.example"
        )
    ]

    // 1. Exact href match triggers mismatchedLink warning
    let exactUrl = try #require(URL(string: "https://evil-verify.example/auth?token=123"))
    let exactWarning = SuspiciousLinkInterceptor.evaluate(url: exactUrl, mismatchedLinks: mismatched)
    #expect(exactWarning != nil)
    if case .mismatchedLink(let displayText, let displayHost) = exactWarning?.reason {
        #expect(displayText == "https://www.paypal.com/security/verify")
        #expect(displayHost == "www.paypal.com")
    } else {
        Issue.record("Expected mismatchedLink warning, got \(String(describing: exactWarning))")
    }
    #expect(exactWarning?.targetHost == "evil-verify.example")

    // 2. Query/trailing-slash normalized match still triggers mismatchedLink warning
    let normalizedUrl = try #require(URL(string: "https://EVIL-VERIFY.EXAMPLE/auth/?token=123"))
    let normalizedWarning = SuspiciousLinkInterceptor.evaluate(url: normalizedUrl, mismatchedLinks: mismatched)
    #expect(normalizedWarning?.targetHost == "evil-verify.example")
    if case .mismatchedLink = normalizedWarning?.reason {
        // expected
    } else {
        Issue.record("Expected normalized mismatchedLink warning")
    }

    // 3. Punycode host triggers punycodeHost warning even with empty mismatchedLinks
    let punycodeUrl = try #require(URL(string: "https://login.xn--pple-43d.com/verify"))
    let punycodeWarning = SuspiciousLinkInterceptor.evaluate(url: punycodeUrl, mismatchedLinks: [])
    #expect(punycodeWarning != nil)
    #expect(punycodeWarning?.reason == .punycodeHost)
    #expect(punycodeWarning?.targetHost == "login.xn--pple-43d.com")

    // 4. Safe HTTPS and mailto links pass through without interception
    let safeUrl = try #require(URL(string: "https://github.com/plume-mail/plume"))
    #expect(SuspiciousLinkInterceptor.evaluate(url: safeUrl, mismatchedLinks: mismatched) == nil)
    let mailtoUrl = try #require(URL(string: "mailto:support@xn--pple-43d.com"))
    #expect(SuspiciousLinkInterceptor.evaluate(url: mailtoUrl, mismatchedLinks: mismatched) == nil)
}

@Test func suspiciousLinkInterceptorCatchesUserinfoUnicodeHomographsAndUnparseableHrefFallback() throws {
    // 1. URL userinfo spoofing MUST be intercepted even with empty mismatchedLinks
    let userinfoUrl = try #require(URL(string: "https://www.paypal.com@evil.com/login"))
    let userinfoWarning = SuspiciousLinkInterceptor.evaluate(url: userinfoUrl, mismatchedLinks: [])
    #expect(userinfoWarning != nil)
    #expect(userinfoWarning?.targetHost == "evil.com")
    if case .mismatchedLink(_, let displayHost) = userinfoWarning?.reason {
        #expect(displayHost == "www.paypal.com")
    } else {
        Issue.record("Expected mismatchedLink warning for URL userinfo spoof, got \(String(describing: userinfoWarning))")
    }

    let passwordOnlyUrl = try #require(URL(string: "https://:secret@evil.com/login"))
    let passwordWarning = SuspiciousLinkInterceptor.evaluate(url: passwordOnlyUrl, mismatchedLinks: [])
    #expect(passwordWarning != nil)
    #expect(passwordWarning?.targetHost == "evil.com")

    // 2. Raw Unicode whole-script Cyrillic homograph host ("аррӏе.com") MUST be intercepted
    let cyrillicHost = "\u{0430}\u{0440}\u{0440}\u{04CF}\u{0435}.com"
    var cyrillicComponents = URLComponents()
    cyrillicComponents.scheme = "https"
    cyrillicComponents.host = cyrillicHost
    cyrillicComponents.path = "/login"
    let unicodeHomographUrl = try #require(cyrillicComponents.url)
    let homographWarning = SuspiciousLinkInterceptor.evaluate(url: unicodeHomographUrl, mismatchedLinks: [])
    #expect(homographWarning != nil)
    #expect(homographWarning?.reason == .punycodeHost)

    // 3. Fallback to targetHost comparison when URL(string: link.href) returns nil
    let badHref = "https://evil-fallback.example:abc/auth"
    #expect(URL(string: badHref) == nil)
    let unparseableMismatch = [
        MismatchedLink(
            displayText: "https://www.paypal.com/verify",
            href: badHref,
            displayHost: "www.paypal.com",
            targetHost: "evil-fallback.example"
        )
    ]
    let clickedUrl = try #require(URL(string: "https://evil-fallback.example/auth"))
    let fallbackWarning = SuspiciousLinkInterceptor.evaluate(url: clickedUrl, mismatchedLinks: unparseableMismatch)
    #expect(fallbackWarning != nil)
    if case .mismatchedLink(_, let displayHost) = fallbackWarning?.reason {
        #expect(displayHost == "www.paypal.com")
    } else {
        Issue.record("Expected fallback mismatchedLink warning, got \(String(describing: fallbackWarning))")
    }
}

@Test func emailWebViewNavigationPolicyFailsClosedOnUnsafeSchemesAndInterceptsSuspiciousLinks() throws {
    let mismatched = [
        MismatchedLink(
            displayText: "https://www.paypal.com/verify",
            href: "https://evil.example/auth",
            displayHost: "www.paypal.com",
            targetHost: "evil.example"
        )
    ]

    // 1. Initial loadHTMLString (`about:blank` / `about:blank#anchor`) is allowed when not linkActivated
    let aboutBlank = try #require(URL(string: "about:blank"))
    let aboutAnchor = try #require(URL(string: "about:blank#section1"))
    #expect(EmailWebViewNavigationPolicy.decide(url: aboutBlank, isLinkActivated: false, mismatchedLinks: mismatched) == .allowInWebView)
    #expect(EmailWebViewNavigationPolicy.decide(url: aboutAnchor, isLinkActivated: false, mismatchedLinks: mismatched) == .allowInWebView)

    // 2. Non-about schemes outside linkActivated MUST fail closed (.cancel)
    for unsafeUrlStr in [
        "data:text/html,<h1>Phish</h1>",
        "javascript:alert(1)",
        "file:///etc/passwd",
        "ftp://evil.example/file",
        "https://evil.example/redirect",
    ] {
        let u = try #require(URL(string: unsafeUrlStr))
        #expect(
            EmailWebViewNavigationPolicy.decide(url: u, isLinkActivated: false, mismatchedLinks: mismatched) == .cancel,
            "non-link navigation to \(unsafeUrlStr) must cancel"
        )
    }
    #expect(EmailWebViewNavigationPolicy.decide(url: nil, isLinkActivated: false, mismatchedLinks: mismatched) == .cancel)

    // 3. Link clicks on data:, cid:, javascript:, file:, ftp:, about: MUST fail closed (.cancel)
    for unsafeClick in [
        "data:text/html,<h1>Phish</h1>",
        "cid:part1",
        "javascript:alert(1)",
        "file:///etc/passwd",
        "ftp://evil.example/file",
        "about:blank",
    ] {
        let u = try #require(URL(string: unsafeClick))
        #expect(
            EmailWebViewNavigationPolicy.decide(url: u, isLinkActivated: true, mismatchedLinks: mismatched) == .cancel,
            "linkActivated to \(unsafeClick) must cancel"
        )
    }

    // 4. Suspicious link click MUST return .interceptSuspicious (never .openExternal or .allowInWebView)
    let phishUrl = try #require(URL(string: "https://www.paypal.com@evil.example/login"))
    let phishDecision = EmailWebViewNavigationPolicy.decide(url: phishUrl, isLinkActivated: true, mismatchedLinks: mismatched)
    if case .interceptSuspicious(let warning) = phishDecision {
        #expect(warning.targetHost == "evil.example")
    } else {
        Issue.record("Expected .interceptSuspicious, got \(phishDecision)")
    }

    // 5. Safe http/https/mailto link clicks return .openExternal
    let safeHttps = try #require(URL(string: "https://github.com/plume-mail/plume"))
    let safeMailto = try #require(URL(string: "mailto:support@example.com"))
    #expect(EmailWebViewNavigationPolicy.decide(url: safeHttps, isLinkActivated: true, mismatchedLinks: mismatched) == .openExternal(safeHttps))
    #expect(EmailWebViewNavigationPolicy.decide(url: safeMailto, isLinkActivated: true, mismatchedLinks: mismatched) == .openExternal(safeMailto))
}

@Test func launchOptionsParsesSelectMessageFlagAndEnv() {
    let fromCli = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--demo", "--select-message", "gmail:INBOX:109"],
        environment: [:]
    )
    #expect(fromCli.selectMessageId == "gmail:INBOX:109")

    let fromEnv = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: ["PLUME_SELECT_MESSAGE": "gmail:INBOX:109"]
    )
    #expect(fromEnv.selectMessageId == "gmail:INBOX:109")

    let emptyVal = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--select-message", "   "],
        environment: [:]
    )
    #expect(emptyVal.selectMessageId == nil)
}

@Test func attachmentHubModelsDecodeContractAndLegacyCountsAndLaunchOptions() throws {
    // 1. AttachmentCategory raw values, RPC filter, icons, and EN/ZH localization
    #expect(AttachmentCategory.all.rawValue == "all")
    #expect(AttachmentCategory.pdfInvoice.rawValue == "pdf_invoice")
    #expect(AttachmentCategory.images.rawValue == "images")
    #expect(AttachmentCategory.documents.rawValue == "documents")
    #expect(AttachmentCategory.archives.rawValue == "archives")
    #expect(AttachmentCategory.other.rawValue == "other")

    #expect(AttachmentCategory.all.rpcCategoryFilter == nil)
    #expect(AttachmentCategory.pdfInvoice.rpcCategoryFilter == "pdf_invoice")
    #expect(AttachmentCategory.images.rpcCategoryFilter == "images")

    for cat in AttachmentCategory.allCases {
        #expect(!cat.systemImage.isEmpty)
        for locale in AppLanguage.supportedLocaleCodes {
            let label = cat.localizedTitle(localeCode: locale)
            #expect(!label.hasPrefix("attachments.category."), "Missing localization for \(cat.rawValue) in \(locale)")
            #expect(!label.isEmpty)
        }
    }

    // 2. IndexedAttachmentItem decoding from locked RPC JSON contract
    let itemJson = """
    {
      "message_id": "gmail:INBOX:110",
      "account_id": "gmail",
      "part_id": "stripe-receipt-pdf",
      "filename": "Stripe-Receipt-2026-12.pdf",
      "content_type": "application/pdf",
      "size_bytes": 12480,
      "category": "pdf_invoice",
      "is_inline": false,
      "sender_name": "Stripe Billing",
      "sender_addr": "billing@stripe.com",
      "subject": "Your Stripe receipt for December 2026",
      "message_date_ts": 1798550000
    }
    """
    let item = try JSONDecoder().decode(IndexedAttachmentItem.self, from: Data(itemJson.utf8))
    #expect(item.id == "gmail:INBOX:110::stripe-receipt-pdf")
    #expect(item.messageId == "gmail:INBOX:110")
    #expect(item.accountId == "gmail")
    #expect(item.partId == "stripe-receipt-pdf")
    #expect(item.filename == "Stripe-Receipt-2026-12.pdf")
    #expect(item.contentType == "application/pdf")
    #expect(item.sizeBytes == 12480)
    #expect(item.category == .pdfInvoice)
    #expect(item.isInline == false)
    #expect(item.senderName == "Stripe Billing")
    #expect(item.senderAddr == "billing@stripe.com")
    #expect(item.displaySender == "Stripe Billing")
    #expect(item.subject == "Your Stripe receipt for December 2026")
    #expect(item.messageDateTs == 1_798_550_000)
    #expect(!item.formattedSize.isEmpty)

    // 3. Path traversal sanitization helper for QuickLook temp cache
    #expect(AttachmentCachePathSanitizer.safeFilename("../../etc/passwd", fallbackPartId: "p1") == "passwd")
    #expect(AttachmentCachePathSanitizer.safeFilename("..", fallbackPartId: "p1") == "attachment-p1")
    #expect(AttachmentCachePathSanitizer.safeFilename("   ", fallbackPartId: "p/2") == "attachment-p_2")
    #expect(!AttachmentCachePathSanitizer.safeDirectorySegment("gmail:INBOX/../110").contains(".."))
    #expect(!AttachmentCachePathSanitizer.safeDirectorySegment("gmail:INBOX/../110").contains("/"))

    // 4. SmartFolder.attachments
    #expect(SmartFolder.attachments.rawValue == "attachments")
    #expect(SmartFolder.attachments.systemImage == "paperclip")
    for locale in AppLanguage.supportedLocaleCodes {
        let title = SmartFolder.attachments.localizedTitle(localeCode: locale)
        #expect(!title.hasPrefix("smart_folder."))
        #expect(!title.isEmpty)
    }

    // 5. SmartFolderCounts decoding with and without legacy-omitted `attachments`
    let countsWithAttachmentsJson = """
    {
      "unified_inbox": 3, "needs_reply": 1, "follow_up": 0, "snoozed": 0,
      "verification_codes": 2, "starred": 1, "scheduled": 0, "drafts": 0,
      "temp_mail": 1, "subscriptions": 4, "attachments": 7
    }
    """
    let countsWith = try JSONDecoder().decode(SmartFolderCounts.self, from: Data(countsWithAttachmentsJson.utf8))
    #expect(countsWith.attachments == 7)

    let legacyCountsJson = """
    {
      "unified_inbox": 3, "needs_reply": 1, "follow_up": 0, "snoozed": 0,
      "verification_codes": 2, "starred": 1, "scheduled": 0, "drafts": 0,
      "temp_mail": 1
    }
    """
    let legacyCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: Data(legacyCountsJson.utf8))
    #expect(legacyCounts.attachments == 0)

    // 6. Launch options: --view attachments / attachment / receipts
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--view", "attachments"], environment: [:]).smartFolder == .attachments)
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--view", "attachment"], environment: [:]).smartFolder == .attachments)
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--view", "receipts"], environment: [:]).smartFolder == .attachments)
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_VIEW": "receipts"]).smartFolder == .attachments)
}

@Test func plumeApiClientUnixSocketRoundTripsAttachmentsListContract() async throws {
    let sockPath = "/tmp/plume-att-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class CaptureBox: @unchecked Sendable {
        let lock = NSLock()
        var requests: [(method: String, params: [String: Any])] = []
        var completion: (() -> Void)?
        var finished = false

        func record(method: String, params: [String: Any]) {
            lock.lock()
            requests.append((method, params))
            lock.unlock()
        }

        func snapshotRequests() -> [(method: String, params: [String: Any])] {
            lock.lock()
            defer { lock.unlock() }
            return requests
        }

        func markFinished() {
            lock.lock()
            finished = true
            let cb = completion
            completion = nil
            lock.unlock()
            cb?()
        }

        func waitFinished() async {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                lock.lock()
                if finished {
                    lock.unlock()
                    cont.resume()
                    return
                }
                completion = { cont.resume() }
                lock.unlock()
            }
        }
    }
    let box = CaptureBox()

    DispatchQueue.global(qos: .userInitiated).async {
        defer { box.markFinished() }
        for _ in 0..<2 {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&pfd, 1, 30_000) > 0 else { return }

            let conn = Darwin.accept(listenFd, nil, nil)
            guard conn >= 0 else { return }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                var rpfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
                guard Darwin.poll(&rpfd, 1, 10_000) > 0 else { break }
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                return
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.record(method: method, params: params)

            let resultObj: [[String: Any]] = [
                [
                    "message_id": "gmail:INBOX:110",
                    "account_id": "gmail",
                    "part_id": "stripe-receipt-pdf",
                    "filename": "Stripe-Receipt-2026-12.pdf",
                    "content_type": "application/pdf",
                    "size_bytes": 12480,
                    "category": "pdf_invoice",
                    "is_inline": false,
                    "sender_name": "Stripe Billing",
                    "sender_addr": "billing@stripe.com",
                    "subject": "Your Stripe receipt for December 2026",
                    "message_date_ts": 1_798_550_000,
                ]
            ]
            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
                var line = respData
                line.append(0x0A)
                line.withUnsafeBytes { buf in
                    if let base = buf.baseAddress {
                        _ = Darwin.write(conn, base, buf.count)
                    }
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let filtered = try await client.listAttachments(
        category: .pdfInvoice,
        accountId: "gmail",
        query: "stripe",
        limit: 25,
        offset: 5
    )
    let all = try await client.listAttachments(category: .all)
    await box.waitFinished()

    #expect(filtered.count == 1)
    #expect(filtered[0].filename == "Stripe-Receipt-2026-12.pdf")
    #expect(filtered[0].category == .pdfInvoice)
    #expect(all.count == 1)

    let reqs = box.snapshotRequests()

    #expect(reqs.count == 2)
    #expect(reqs[0].method == "attachments.list")
    #expect(reqs[0].params["category"] as? String == "pdf_invoice")
    #expect(reqs[0].params["account_id"] as? String == "gmail")
    #expect(reqs[0].params["query"] as? String == "stripe")
    #expect(reqs[0].params["limit"] as? Int == 25)
    #expect(reqs[0].params["offset"] as? Int == 5)

    #expect(reqs[1].method == "attachments.list")
    #expect(reqs[1].params["category"] == nil || reqs[1].params["category"] is NSNull)
}

@Test func attachmentCachePathSanitizerPreventsCollisionsAndUnsafeFilenames() {
    // 1. >80-char message IDs sharing identical 80+ char prefix MUST produce distinct segments
    let sharedPrefix = String(repeating: "a", count: 85)
    let segA = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "\(sharedPrefix)-one", partId: "1.2")
    let segB = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "\(sharedPrefix)-two", partId: "1.2")
    #expect(segA != segB)
    #expect(segA == AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "\(sharedPrefix)-one", partId: "1.2"))
    #expect(!segA.contains("/") && !segA.contains(".."))

    // 2. Punctuation variants MUST NOT collide
    let puncA = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "gmail:INBOX:10", partId: "1.2")
    let puncB = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "gmail/INBOX/10", partId: "1.2")
    let puncC = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "gmail_INBOX_10", partId: "1.2")
    #expect(Set([puncA, puncB, puncC]).count == 3)

    // 3. Leading dot stripping prevents hidden dotfiles
    #expect(AttachmentCachePathSanitizer.safeFilename(".env", fallbackPartId: "p1") == "env")
    #expect(AttachmentCachePathSanitizer.safeFilename("..hidden", fallbackPartId: "p1") == "hidden")
    #expect(AttachmentCachePathSanitizer.safeFilename("...", fallbackPartId: "p1") == "attachment-p1")
    #expect(AttachmentCachePathSanitizer.safeFilename(". .secret.txt", fallbackPartId: "p1") == "secret.txt")

    // 4. Colon and ASCII control scalars (0x00...0x1F, 0x7F) are sanitized
    let unsafeChars = AttachmentCachePathSanitizer.safeFilename("foo:bar\u{0001}baz\u{001F}qux\u{007F}.pdf", fallbackPartId: "p1")
    #expect(!unsafeChars.contains(":"))
    #expect(unsafeChars.unicodeScalars.allSatisfy { !($0.value <= 0x1F || $0.value == 0x7F) })
    #expect(unsafeChars.hasSuffix(".pdf"))

    // 5. UTF-8 byte length bounded to <= 200 bytes while preserving extension (ASCII & CJK)
    let longAscii = String(repeating: "x", count: 300) + ".pdf"
    let safeLongAscii = AttachmentCachePathSanitizer.safeFilename(longAscii, fallbackPartId: "p1")
    #expect(safeLongAscii.utf8.count <= 200)
    #expect(safeLongAscii.hasSuffix(".pdf"))

    let longCjk = String(repeating: "发", count: 120) + ".xlsx" // 360+ UTF-8 bytes
    let safeLongCjk = AttachmentCachePathSanitizer.safeFilename(longCjk, fallbackPartId: "p1")
    #expect(safeLongCjk.utf8.count <= 200)
    #expect(safeLongCjk.hasSuffix(".xlsx"))
}

@Test func messageSidebarRouterRoutesSnoozedAndCustomFolderEmails() throws {
    let foldersJson = """
    [
      {"account_id":"gmail","path":"INBOX","display_name":"Inbox","special_use":"inbox","unread_count":0,"total_count":10},
      {"account_id":"gmail","path":"Work/Invoices","display_name":"Invoices","special_use":"custom","unread_count":0,"total_count":5},
      {"account_id":"gmail","path":"[Gmail]/All Mail","display_name":"All Mail","special_use":"all","unread_count":0,"total_count":20},
      {"account_id":"gmail","path":"[Gmail]/Sent Mail","display_name":"Sent","special_use":"sent","unread_count":0,"total_count":8}
    ]
    """
    let folders = try JSONDecoder().decode([FolderInfo].self, from: Data(foldersJson.utf8))

    func makeSummary(
        folderPath: String,
        isDraft: Bool = false,
        snoozeUntilTs: Int64? = nil
    ) -> MessageSummary {
        MessageSummary(
            id: "gmail:\(folderPath):1",
            accountId: "gmail",
            folderPath: folderPath,
            uid: 1,
            threadId: "t1",
            subject: "Test",
            from: EmailAddress(name: "Alice", address: "alice@example.com"),
            to: [],
            dateTs: 1_798_550_000,
            snippet: "snippet",
            isRead: true,
            isStarred: false,
            isDraft: isDraft,
            hasAttachments: true,
            needsReply: false,
            snoozeUntilTs: snoozeUntilTs
        )
    }

    // 1. Snoozed email in INBOX MUST route to .smart(.snoozed) instead of unifiedInbox
    #expect(
        MessageSidebarRouter.destination(for: makeSummary(folderPath: "INBOX", snoozeUntilTs: 1_800_000_000), folders: folders)
            == .smart(.snoozed)
    )

    // 2. Custom folder with FolderInfo metadata routes to .folder using displayName
    #expect(
        MessageSidebarRouter.destination(for: makeSummary(folderPath: "Work/Invoices"), folders: folders)
            == .folder(accountId: "gmail", path: "Work/Invoices", displayName: "Invoices")
    )

    // 3. Custom folder without FolderInfo metadata falls back to folderPath as displayName
    #expect(
        MessageSidebarRouter.destination(for: makeSummary(folderPath: "Projects/2026"), folders: folders)
            == .folder(accountId: "gmail", path: "Projects/2026", displayName: "Projects/2026")
    )

    // 4. Drafts, Archive, Sent, and Inbox route cleanly
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "Drafts", isDraft: true), folders: folders) == .smart(.drafts))
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "[Gmail]/All Mail"), folders: folders) == .smart(.archive))
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "[Gmail]/Sent Mail"), folders: folders) == .smart(.sent))
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "INBOX"), folders: folders) == .smart(.unifiedInbox))
    #expect(MessageSidebarRouter.destination(for: nil, folders: folders) == .smart(.unifiedInbox))
}

@Test func briefingModelsDecodeWithOptionalDefaultsAndNotConfiguredDetection() throws {
    let briefingJson = """
    {
      "headline": "今日收件箱简报：1 封需优先回复，1 封账单通知。",
      "generated_at_ts": 1798560000,
      "window_hours": 48,
      "analyzed_count": 12,
      "sections": [
        {
          "kind": "urgent_replies",
          "title": "优先回复",
          "items": [
            {
              "message_id": "work:INBOX:201",
              "sender_name": "林知遥",
              "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
              "summary": "需要今天下午 4 点前确认撤销发送窗口与信任发件人按钮方案。",
              "urgency": "high",
              "date_ts": 1798559100
            },
            {
              "message_id": "work:INBOX:202",
              "sender_name": "Alex Chen",
              "subject": "Release checklist",
              "summary": "Please review before Friday.",
              "date_ts": 1798558000
            }
          ]
        },
        {
          "kind": "bills_and_deliveries",
          "title": "账单与物流",
          "items": []
        },
        {
          "kind": "follow_ups",
          "title": "跟进与提醒",
          "items": []
        },
        {
          "kind": "highlights",
          "title": "其他要点",
          "items": []
        }
      ]
    }
    """

    let briefing = try JSONDecoder().decode(AiDailyBriefingResult.self, from: Data(briefingJson.utf8))
    #expect(briefing.headline == "今日收件箱简报：1 封需优先回复，1 封账单通知。")
    #expect(briefing.generatedAtTs == 1_798_560_000)
    #expect(briefing.windowHours == 48)
    #expect(briefing.analyzedCount == 12)
    #expect(briefing.sections.count == 4)
    #expect(briefing.sections[0].kind == .urgentReplies)
    #expect(briefing.sections[0].items.count == 2)
    #expect(briefing.sections[0].items[0].messageId == "work:INBOX:201")
    #expect(briefing.sections[0].items[0].urgency == .high)
    #expect(briefing.sections[0].items[1].urgency == .normal)
    #expect(briefing.sections[1].kind == .billsAndDeliveries)
    #expect(briefing.sections[2].kind == .followUps)
    #expect(briefing.sections[3].kind == .highlights)

    let askJson = """
    {
      "answer": "林知遥在评审邮件中附带了视觉定稿 PDF。",
      "citations": [
        {
          "message_id": "work:INBOX:201",
          "sender_name": "林知遥",
          "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
          "snippet": "附件包含最新视觉定稿 PDF 与交互说明。",
          "date_ts": 1798559100
        }
      ],
      "retrieved_count": 3
    }
    """
    let askResult = try JSONDecoder().decode(AiAskInboxResult.self, from: Data(askJson.utf8))
    #expect(askResult.answer.contains("视觉定稿 PDF"))
    #expect(askResult.retrievedCount == 3)
    #expect(askResult.citations.count == 1)
    #expect(askResult.citations[0].messageId == "work:INBOX:201")
    #expect(askResult.citations[0].senderName == "林知遥")

    #expect(BriefingDrawerMode.briefing.rawValue == "briefing")
    #expect(BriefingDrawerMode.ask.rawValue == "ask")

    #expect(AiBriefingHelper.isNotConfiguredError("AI_NOT_CONFIGURED: please configure AI provider"))
    #expect(AiBriefingHelper.isNotConfiguredError("Please configure an AI provider in Settings -> AI"))
    #expect(AiBriefingHelper.isNotConfiguredError("Settings → AI is required"))
    #expect(!AiBriefingHelper.isNotConfiguredError("Connection timed out"))

    // Retry fallback resolution (Non-Blocker 2)
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: "  Explicit query  ",
            currentInput: "Current",
            lastQuestion: "Last"
        ) == "Explicit query"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: nil,
            currentInput: "  Current query ",
            lastQuestion: "Last"
        ) == "Current query"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: nil,
            currentInput: "   ",
            lastQuestion: "  Retry last question  "
        ) == "Retry last question"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: "  ",
            currentInput: "",
            lastQuestion: "Retry after blank explicit"
        ) == "Retry after blank explicit"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: nil,
            currentInput: "  ",
            lastQuestion: "\n"
        ) == nil
    )
}

@Test func launchOptionsParseBriefingFlagsAndEnvironment() {
    let cli = PlumeLaunchOptions.parse(
        arguments: [
            "PlumeApp",
            "--demo",
            "--open-briefing",
            "--briefing-tab", "ask",
            "--demo-ask", "林知遥发了什么附件？",
        ],
        environment: [:]
    )
    #expect(cli.openBriefing == true)
    #expect(cli.briefingTab == "ask")
    #expect(cli.demoAskQuestion == "林知遥发了什么附件？")

    let env = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: [
            "PLUME_OPEN_BRIEFING": "1",
            "PLUME_BRIEFING_TAB": "BRIEFING",
            "PLUME_DEMO_ASK": "Which bills arrived recently?",
        ]
    )
    #expect(env.openBriefing == true)
    #expect(env.briefingTab == "briefing")
    #expect(env.demoAskQuestion == "Which bills arrived recently?")

    let invalidTab = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--briefing-tab", "unknown"],
        environment: [:]
    )
    #expect(invalidTab.openBriefing == false)
    #expect(invalidTab.briefingTab == nil)
    #expect(invalidTab.demoAskQuestion == nil)
}

@Test func plumeApiClientUnixSocketRoundTripsDailyBriefingAndAskInboxContract() async throws {
    let sockPath = "/tmp/plume-briefing-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class CaptureBox: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [(method: String, params: [String: Any])] = []
        private var finished = false
        private var completion: (() -> Void)?

        func record(method: String, params: [String: Any]) {
            lock.lock()
            requests.append((method: method, params: params))
            lock.unlock()
        }

        func snapshotRequests() -> [(method: String, params: [String: Any])] {
            lock.lock()
            defer { lock.unlock() }
            return requests
        }

        func markFinished() {
            lock.lock()
            finished = true
            let cb = completion
            completion = nil
            lock.unlock()
            cb?()
        }

        func waitFinished() async {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                lock.lock()
                if finished {
                    lock.unlock()
                    cont.resume()
                    return
                }
                completion = { cont.resume() }
                lock.unlock()
            }
        }
    }
    let box = CaptureBox()

    DispatchQueue.global(qos: .userInitiated).async {
        defer { box.markFinished() }
        for _ in 0..<2 {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&pfd, 1, 30_000) > 0 else { return }

            let conn = Darwin.accept(listenFd, nil, nil)
            guard conn >= 0 else { return }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                var rpfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
                guard Darwin.poll(&rpfd, 1, 10_000) > 0 else { break }
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                return
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.record(method: method, params: params)

            let resultObj: [String: Any]
            switch method {
            case "ai.daily_briefing":
                resultObj = [
                    "headline": "今日收件箱简报：1 封待回复。",
                    "generated_at_ts": 1_798_560_000,
                    "window_hours": params["window_hours"] as? Int ?? 48,
                    "analyzed_count": 12,
                    "sections": [
                        [
                            "kind": "urgent_replies",
                            "title": "优先回复",
                            "items": [
                                [
                                    "message_id": "work:INBOX:201",
                                    "sender_name": "林知遥",
                                    "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
                                    "summary": "需要今天下午 4 点前确认方案。",
                                    "urgency": "high",
                                    "date_ts": 1_798_559_100,
                                ]
                            ],
                        ]
                    ],
                ]
            case "ai.ask_inbox":
                resultObj = [
                    "answer": "林知遥发来了视觉定稿 PDF。",
                    "citations": [
                        [
                            "message_id": "work:INBOX:201",
                            "sender_name": "林知遥",
                            "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
                            "snippet": "附件包含最新视觉定稿 PDF。",
                            "date_ts": 1_798_559_100,
                        ]
                    ],
                    "retrieved_count": 3,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
                var line = respData
                line.append(0x0A)
                line.withUnsafeBytes { buf in
                    if let base = buf.baseAddress {
                        _ = Darwin.write(conn, base, buf.count)
                    }
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let briefing = try await client.aiDailyBriefing(locale: "zh-Hans", windowHours: 72, forceRefresh: true)
    let answer = try await client.aiAskInbox(question: "林知遥发了什么附件？", accountId: "work", locale: "zh-Hans")
    await box.waitFinished()

    #expect(briefing.headline == "今日收件箱简报：1 封待回复。")
    #expect(briefing.windowHours == 72)
    #expect(briefing.analyzedCount == 12)
    #expect(briefing.sections.count == 1)
    #expect(briefing.sections[0].items[0].messageId == "work:INBOX:201")

    #expect(answer.answer == "林知遥发来了视觉定稿 PDF。")
    #expect(answer.retrievedCount == 3)
    #expect(answer.citations.count == 1)
    #expect(answer.citations[0].messageId == "work:INBOX:201")

    let reqs = box.snapshotRequests()
    #expect(reqs.count == 2)
    #expect(reqs[0].method == "ai.daily_briefing")
    #expect(reqs[0].params["locale"] as? String == "zh-Hans")
    #expect(reqs[0].params["window_hours"] as? Int == 72)
    #expect(reqs[0].params["force_refresh"] as? Bool == true)

    #expect(reqs[1].method == "ai.ask_inbox")
    #expect(reqs[1].params["question"] as? String == "林知遥发了什么附件？")
    #expect(reqs[1].params["account_id"] as? String == "work")
    #expect(reqs[1].params["locale"] as? String == "zh-Hans")
}

@Test func darkReader2LiftsDarkNavyNeutralizesLightGradientsAndDetectsBakedPaper() {
    // 1. Dark navy / slate brand text (#0F2342, #1E293B, navy) is lifted for dark contrast
    let commercialHtml = """
    <div style="color: #0F2342; background: linear-gradient(90deg, #FFFFFF, #F2F6FF);">
      <p style="color: navy;">如果您有任何疑问</p>
      <div style="background-color: #F4F7FF; color: #1E293B;">400-859-9576</div>
    </div>
    """
    let adapted = EmailDarkModeAdapter.adaptHTMLForDarkMode(commercialHtml)
    #expect(!adapted.contains("#0F2342"))
    #expect(!adapted.contains("#1E293B"))
    #expect(!adapted.lowercased().contains("color: navy"))
    #expect(!adapted.contains("linear-gradient(90deg, #FFFFFF, #F2F6FF)"))
    #expect(adapted.contains("rgba(255, 255, 255, 0.055)"))

    // 2. Baked background-image container triggers Auto Light Paper; simple OTP HTML does not
    let photonStyleHtml = """
    <div style="background-image: url('https://cdn.photonpay.com/footer-card.png'); color: #0F2342;">
      欢迎点击官方客服
    </div>
    """
    #expect(EmailDarkModeAdapter.recommendsLightPaper(html: photonStyleHtml))

    let simpleOtpHtml = """
    <div style="font-family: -apple-system, sans-serif;">
      <h2>Verify your device</h2>
      <p>Verification code: 482910</p>
    </div>
    """
    #expect(!EmailDarkModeAdapter.recommendsLightPaper(html: simpleOtpHtml))
}

@Test func pinnedMessagesGroupBeforeTodayAndParseSearchOperator() {
    let now = Date(timeIntervalSince1970: 1_767_000_000)
    let regularToday = MessageSummary(
        id: "m-today",
        accountId: "gmail",
        folderPath: "INBOX",
        uid: 1,
        threadId: "t1",
        subject: "Recent",
        from: EmailAddress(name: "A", address: "a@example.com"),
        to: [],
        dateTs: Int64(now.timeIntervalSince1970) - 60,
        snippet: "",
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        isPinned: false
    )
    let pinnedOlder = MessageSummary(
        id: "m-pinned",
        accountId: "work",
        folderPath: "INBOX",
        uid: 2,
        threadId: "t2",
        subject: "Pinned Spec",
        from: EmailAddress(name: "Lin", address: "lin@example.com"),
        to: [],
        dateTs: Int64(now.timeIntervalSince1970) - 86_400 * 3,
        snippet: "",
        isRead: true,
        isStarred: true,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        isVip: true,
        isPinned: true
    )

    let sections = MessageDateGroup.groupMessages([regularToday, pinnedOlder], now: now)
    #expect(sections.map(\.group) == [.pinned, .today])
    #expect(sections[0].items.map(\.id) == ["m-pinned"])
    #expect(sections[1].items.map(\.id) == ["m-today"])

    let parsed = SearchQueryParser.parse("is:pinned is:vip spec")
    #expect(parsed.isPinned == true)
    #expect(parsed.isVip == true)
    #expect(parsed.toQueryString() == "is:vip is:pinned spec")
    #expect(SearchQueryParser.extractChips(from: parsed).map(\.kind) == [.vip, .pinned])
}
