import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

func bindUnixSocketForTest(at sockPath: String) throws -> Int32 {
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

struct DedicatedThreadHandle: Sendable {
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

func startDedicatedThread(_ work: @escaping @Sendable () -> Void) -> DedicatedThreadHandle {
    let (stream, cont) = AsyncStream<Void>.makeStream()
    Thread.detachNewThread {
        defer { cont.finish() }
        work()
    }
    return DedicatedThreadHandle(stream: stream)
}

func serveSingleStatusRpc(listenFd: Int32, timeoutMs: Int32 = 15_000) {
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
