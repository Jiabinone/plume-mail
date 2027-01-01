import CryptoKit
import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func webhookRuleDefaultsAndCooldownClamping() throws {
    let rule = WebhookRule(
        id: "rule-1",
        name: "VIP Alerts",
        channel: .slack,
        endpointUrl: "https://hooks.slack.com/services/T00/B00/XXXX"
    )
    #expect(rule.enabled == true)
    #expect(rule.allowInsecureLocalHttp == false)
    #expect(rule.includeSnippet == false)
    #expect(rule.maskOtpCode == true)
    #expect(rule.cooldownSeconds == 10)
    #expect(rule.events == [.vipMessage, .otpDetected])

    let rawJson = Data(
        """
        {
          "id": "rule-clamped",
          "name": "Clamped",
          "channel": "generic_json",
          "endpointUrl": "https://example.com/hook",
          "cooldownSeconds": 99999
        }
        """.utf8
    )
    let decoded = try JSONDecoder().decode(WebhookRule.self, from: rawJson)
    #expect(decoded.cooldownSeconds == 3600)
    #expect(decoded.includeSnippet == false)
    #expect(decoded.maskOtpCode == true)
    #expect(decoded.allowInsecureLocalHttp == false)
}

@Test func webhookUrlValidationEnforcesSsrfGuardrails() {
    // Public HTTPS is allowed
    if case .valid(let url) = WebhookNotifierEngine.validateEndpointUrl(
        "  https://hooks.slack.com/services/T00/B00/SECRET  ",
        allowInsecureLocalHttp: false
    ) {
        #expect(url.host == "hooks.slack.com")
    } else {
        Issue.record("Expected valid HTTPS URL")
    }

    // Localhost & RFC1918 HTTP rejected by default unless opt-in is enabled
    let localUrls = [
        "http://localhost:8080/hook",
        "http://127.0.0.1:3000/webhook",
        "http://[::1]:8080/hook",
        "http://192.168.1.42:8080/notify",
        "http://10.0.0.8/hook",
        "http://172.16.5.10/hook",
        "http://172.31.255.1/hook",
        "http://my-nas.local:9000/push",
    ]
    for raw in localUrls {
        if case .valid = WebhookNotifierEngine.validateEndpointUrl(raw, allowInsecureLocalHttp: false) {
            Issue.record("Expected local HTTP without opt-in to be rejected: \(raw)")
        }
        if case .invalid(let reason) = WebhookNotifierEngine.validateEndpointUrl(raw, allowInsecureLocalHttp: true) {
            Issue.record("Expected local HTTP with opt-in to succeed (\(reason)): \(raw)")
        }
    }

    // Public plaintext HTTP is ALWAYS rejected, even when allowInsecureLocalHttp is true
    let forbiddenUrls = [
        "",
        "   ",
        "http://example.com/webhook",
        "http://172.15.0.1/hook",
        "http://172.32.0.1/hook",
        "file:///etc/passwd",
        "ftp://example.com/file",
        "javascript:alert(1)",
        "https://user:pass@hooks.slack.com/services/T/B/S",
        "https://token@example.com/hook",
        "http://169.254.169.254/latest/meta-data/",
        "https://169.254.169.254/latest/meta-data/",
        "http://metadata.google.internal/computeMetadata/v1/",
        "https://metadata.google.internal/computeMetadata/v1/",
        "http://metadata.google.internal./computeMetadata/v1/",
        "https://metadata.goog/computeMetadata/v1/",
        "https://metadata.goog./computeMetadata/v1/",
        "http://metadata.azure.internal./metadata/instance",
        "http://169.254.10.20/internal",
        "http://[::ffff:169.254.169.254]/latest/meta-data/",
        "https://[::ffff:a9fe:a9fe]/latest/meta-data/",
        "http://[0:0:0:0:0:ffff:169.254.169.254]/latest/meta-data/",
        "http://[::ffff:0.0.0.0]/hook",
        "http://[::ffff:0:0]/hook",
        "http://[fe80::1]/hook",
        "http://[febf::1]/hook",
        "http://[::]/hook",
        "https:///missing-host",
    ]
    for raw in forbiddenUrls {
        if case .valid = WebhookNotifierEngine.validateEndpointUrl(raw, allowInsecureLocalHttp: true) {
            Issue.record("Expected forbidden URL to be rejected: \(raw)")
        }
    }
}

@Test func webhookMaskedEndpointHostStripsSecretsAndPaths() {
    #expect(
        WebhookNotifierEngine.maskedEndpointHost(
            for: "https://api.day.app/MySecretBarkDeviceKey123/Alert?sound=bell"
        ) == "api.day.app"
    )
    #expect(
        WebhookNotifierEngine.maskedEndpointHost(
            for: "https://hooks.slack.com/services/T123/B456/SecretTokenXYZ"
        ) == "hooks.slack.com"
    )
    #expect(
        WebhookNotifierEngine.maskedEndpointHost(
            for: "http://192.168.1.50:8080/webhook?token=abc"
        ) == "192.168.1.50:8080"
    )
    #expect(WebhookNotifierEngine.maskedEndpointHost(for: "not a url") == "invalid-endpoint")
}

@Test func webhookRuleMatchingFiltersVipAndCooldown() {
    let vipRule = WebhookRule(
        id: "r-vip",
        name: "VIP",
        channel: .bark,
        endpointUrl: "https://api.day.app/demo-key/",
        events: [.vipMessage],
        accountIds: ["acc-work"],
        categories: [.primary],
        senderDomainFilter: "stripe.com, acme.io",
        subjectKeywordFilter: "P0, incident",
        cooldownSeconds: 30
    )
    let newRule = WebhookRule(
        id: "r-new",
        name: "All New",
        channel: .slack,
        endpointUrl: "https://hooks.slack.com/services/T/B/S",
        events: [.newMessage],
        cooldownSeconds: 10
    )
    let disabledRule = WebhookRule(
        id: "r-off",
        name: "Disabled",
        enabled: false,
        channel: .ntfy,
        endpointUrl: "https://ntfy.sh/plume",
        events: [.newMessage, .vipMessage]
    )

    let vipEvent = WebhookEventPayload(
        kind: .vipMessage,
        messageId: "msg-1",
        accountId: "acc-work",
        senderName: "Elena Vance",
        senderAddress: "elena@acme.io",
        subject: "[P0] Production latency spike",
        snippet: "Secret body snippet",
        category: .primary,
        isVip: true,
        timestamp: 1_700_000_100
    )

    // VIP event matches both .vipMessage and .newMessage rules; disabled rule excluded
    let matched = WebhookNotifierEngine.matchingRules(
        rules: [vipRule, newRule, disabledRule],
        event: vipEvent,
        lastSentByRuleId: [:],
        nowTs: 1_700_000_100
    )
    #expect(matched.map(\.id) == ["r-vip", "r-new"])

    // Cooldown suppresses r-vip at +15s (< 30s) while allowing r-new (>= 10s)
    let afterCooldownPartial = WebhookNotifierEngine.matchingRules(
        rules: [vipRule, newRule],
        event: vipEvent,
        lastSentByRuleId: ["r-vip": 1_700_000_100, "r-new": 1_700_000_100],
        nowTs: 1_700_000_115
    )
    #expect(afterCooldownPartial.map(\.id) == ["r-new"])

    // Wrong account or category or missing keyword excludes r-vip
    var wrongAccountEvent = vipEvent
    wrongAccountEvent.accountId = "acc-personal"
    #expect(
        WebhookNotifierEngine.matchingRules(
            rules: [vipRule],
            event: wrongAccountEvent,
            lastSentByRuleId: [:],
            nowTs: 1_700_000_200
        ).isEmpty
    )

    var wrongKeywordEvent = vipEvent
    wrongKeywordEvent.subject = "Weekly newsletter"
    #expect(
        WebhookNotifierEngine.matchingRules(
            rules: [vipRule],
            event: wrongKeywordEvent,
            lastSentByRuleId: [:],
            nowTs: 1_700_000_200
        ).isEmpty
    )
}

@Test func webhookBuildRequestChannelsHmacAndPrivacyRedaction() throws {
    let otpEvent = WebhookEventPayload(
        kind: .otpDetected,
        messageId: "msg-otp-1",
        accountId: "acc-1",
        senderName: "GitHub",
        senderAddress: "noreply@github.com",
        subject: "Your GitHub verification code",
        snippet: "Use 482910 within 10 minutes. Top secret text.",
        category: .primary,
        isVip: false,
        otpCode: "482910",
        otpService: "GitHub",
        timestamp: 1_700_000_500
    )

    // 1. Generic JSON with HMAC-SHA256, snippet omitted, OTP redacted
    let secret = "super-secret-signing-key"
    let jsonRule = WebhookRule(
        id: "r-json",
        name: "HMAC JSON",
        channel: .genericJson,
        endpointUrl: "https://automation.example.com/hook?token=secret",
        signingSecret: secret,
        events: [.otpDetected],
        includeSnippet: false,
        maskOtpCode: true
    )
    let jsonReq = try #require(
        WebhookNotifierEngine.buildRequest(rule: jsonRule, event: otpEvent, nowTs: 1_700_000_505)
    )
    #expect(jsonReq.maskedEndpointHost == "automation.example.com")
    #expect(jsonReq.headers["X-Plume-Timestamp"] == "1700000505")
    #expect(jsonReq.headers["X-Plume-Event"] == "otp_detected")

    let bodyString = try #require(String(data: jsonReq.bodyData, encoding: .utf8))
    #expect(!bodyString.contains("Top secret text"))
    #expect(!bodyString.contains("\"snippet\""))
    #expect(!bodyString.contains("482910"))
    #expect(bodyString.contains("48••••"))

    // Independently verify HMAC-SHA256 signature over "<timestamp>.<bodyUTF8>"
    let sigHeader = try #require(jsonReq.headers["X-Plume-Signature-256"])
    #expect(sigHeader.hasPrefix("sha256="))
    let expectedMac = HMAC<SHA256>.authenticationCode(
        for: Data("1700000505.".utf8) + jsonReq.bodyData,
        using: SymmetricKey(data: Data(secret.utf8))
    )
    let expectedHex = expectedMac.map { String(format: "%02x", $0) }.joined()
    #expect(sigHeader == "sha256=\(expectedHex)")

    // 2. Slack
    let slackRule = WebhookRule(
        id: "r-slack",
        name: "Slack",
        channel: .slack,
        endpointUrl: "https://hooks.slack.com/services/T/B/S",
        events: [.otpDetected],
        includeSnippet: true,
        maskOtpCode: false
    )
    let slackReq = try #require(
        WebhookNotifierEngine.buildRequest(rule: slackRule, event: otpEvent, nowTs: 1_700_000_505)
    )
    let slackObj = try JSONSerialization.jsonObject(with: slackReq.bodyData) as? [String: Any]
    let slackText = try #require(slackObj?["text"] as? String)
    #expect(slackText.contains("482910"))
    #expect(slackText.contains("Top secret text"))

    // 3. Discord
    let discordRule = WebhookRule(
        id: "r-discord",
        name: "Discord",
        channel: .discord,
        endpointUrl: "https://discord.com/api/webhooks/1/2",
        events: [.otpDetected]
    )
    let discordReq = try #require(
        WebhookNotifierEngine.buildRequest(rule: discordRule, event: otpEvent, nowTs: 1_700_000_505)
    )
    let discordObj = try JSONSerialization.jsonObject(with: discordReq.bodyData) as? [String: Any]
    #expect((discordObj?["content"] as? String)?.contains("48••••") == true)

    // 4. Bark
    let barkRule = WebhookRule(
        id: "r-bark",
        name: "Bark",
        channel: .bark,
        endpointUrl: "https://api.day.app/MyDeviceKey/",
        events: [.otpDetected]
    )
    let barkReq = try #require(
        WebhookNotifierEngine.buildRequest(rule: barkRule, event: otpEvent, nowTs: 1_700_000_505)
    )
    let barkObj = try JSONSerialization.jsonObject(with: barkReq.bodyData) as? [String: Any]
    #expect(barkObj?["group"] as? String == "Plume Mail")
    #expect(barkObj?["url"] as? String == "plume://message/msg-otp-1")
    #expect((barkObj?["body"] as? String)?.contains("48••••") == true)

    // 5. ntfy
    let ntfyRule = WebhookRule(
        id: "r-ntfy",
        name: "ntfy",
        channel: .ntfy,
        endpointUrl: "https://ntfy.sh/plume-otp",
        events: [.otpDetected]
    )
    let ntfyReq = try #require(
        WebhookNotifierEngine.buildRequest(rule: ntfyRule, event: otpEvent, nowTs: 1_700_000_505)
    )
    #expect(ntfyReq.headers["Content-Type"] == "text/plain; charset=utf-8")
    #expect(ntfyReq.headers["Click"] == "plume://message/msg-otp-1")
    #expect(ntfyReq.headers["Title"]?.isEmpty == false)
    #expect(ntfyReq.headers["Tags"]?.isEmpty == false)
    #expect(ntfyReq.headers["Priority"] == "4")
    #expect(ntfyReq.bodyPreview.contains("48••••"))

    // 6. Invalid URL yields nil request
    let invalidRule = WebhookRule(
        id: "r-bad",
        name: "Bad",
        channel: .slack,
        endpointUrl: "http://169.254.169.254/latest/meta-data/"
    )
    #expect(WebhookNotifierEngine.buildRequest(rule: invalidRule, event: otpEvent, nowTs: 1_700_000_505) == nil)
}

@MainActor
@Test func webhookNotifierStorePersistenceDemoIsolationAndBoundedLogs() throws {
    let suiteName = "plume.webhook.tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    // Non-demo store persists rules and caps logs at 100 entries while keeping signingSecret in secretStore only
    let secretStore = InMemoryWebhookSecretStore();
    let store = WebhookNotifierStore(defaults: defaults, secretStore: secretStore, isDemoMode: false)
    #expect(store.rules.isEmpty)
    #expect(store.logs.isEmpty)

    let customRule = WebhookRule(
        id: "persist-1",
        name: "Persisted Rule",
        channel: .genericJson,
        endpointUrl: "https://hooks.example.com/events",
        signingSecret: "whsec_super_secret_value"
    )
    store.upsertRule(customRule)
    for idx in 0..<115 {
        store.appendLog(
            WebhookDeliveryRecord(
                id: "log-\(idx)",
                ruleId: customRule.id,
                ruleName: customRule.name,
                channel: .slack,
                eventKind: .newMessage,
                endpointHost: "hooks.example.com",
                statusCode: 200,
                latencyMs: 25,
                success: true,
                attemptedAtTs: Int64(1_700_000_000 + idx)
            )
        )
    }
    #expect(store.logs.count == 100)
    #expect(store.logs.first?.id == "log-114")

    // Verify plaintext secret NEVER appears in UserDefaults JSON
    let rawDefaultsJson = try #require(
        defaults.data(forKey: WebhookNotifierStore.rulesDefaultsKey).flatMap { String(data: $0, encoding: .utf8) }
    )
    #expect(!rawDefaultsJson.contains("whsec_super_secret_value"))
    #expect(secretStore.getSecret(forRuleId: customRule.id) == "whsec_super_secret_value")

    let reloaded = WebhookNotifierStore(defaults: defaults, secretStore: secretStore, isDemoMode: false)
    #expect(reloaded.rules == [customRule])
    #expect(reloaded.logs.count == 100)

    // Deleting rule removes its secret from secretStore
    reloaded.deleteRule(id: customRule.id)
    #expect(secretStore.getSecret(forRuleId: customRule.id) == nil)
    reloaded.upsertRule(customRule)

    // Demo store stays strictly in memory and never touches UserDefaults or secretStore
    let demoStore = WebhookNotifierStore(defaults: defaults, secretStore: secretStore, isDemoMode: true)
    #expect(demoStore.rules.count == 3)
    #expect(demoStore.logs.count == 4)
    #expect(demoStore.logs.allSatisfy { $0.isSimulated })

    demoStore.upsertRule(
        WebhookRule(
            id: "demo-only-rule",
            name: "Demo Only",
            channel: .ntfy,
            endpointUrl: "https://ntfy.sh/demo-only",
            signingSecret: "demo-secret"
        )
    )
    demoStore.clearLogs()
    #expect(demoStore.logs.isEmpty)
    #expect(secretStore.getSecret(forRuleId: "demo-only-rule") == nil)

    // Real UserDefaults remains untouched by demo mutations
    let afterDemo = WebhookNotifierStore(defaults: defaults, secretStore: secretStore, isDemoMode: false)
    #expect(afterDemo.rules == [customRule])
    #expect(afterDemo.logs.count == 100)

    // Legacy plaintext signingSecret in UserDefaults migrates to secretStore and is scrubbed
    let legacyData = try JSONEncoder().encode([
        WebhookRule(
            id: "legacy-1",
            name: "Legacy",
            channel: .genericJson,
            endpointUrl: "https://legacy.example.com/hook",
            signingSecret: "whsec_legacy_plaintext"
        )
    ])
    let legacySuite = "plume.webhook.legacy.\(UUID().uuidString)"
    let legacyDefaults = try #require(UserDefaults(suiteName: legacySuite))
    defer { legacyDefaults.removePersistentDomain(forName: legacySuite) }
    legacyDefaults.set(legacyData, forKey: WebhookNotifierStore.rulesDefaultsKey)
    let legacySecretStore = InMemoryWebhookSecretStore()
    let migratedStore = WebhookNotifierStore(defaults: legacyDefaults, secretStore: legacySecretStore, isDemoMode: false)
    #expect(migratedStore.rules.first?.signingSecret == "whsec_legacy_plaintext")
    #expect(legacySecretStore.getSecret(forRuleId: "legacy-1") == "whsec_legacy_plaintext")
    let scrubbedRaw = try #require(
        legacyDefaults.data(forKey: WebhookNotifierStore.rulesDefaultsKey).flatMap { String(data: $0, encoding: .utf8) }
    )
    #expect(!scrubbedRaw.contains("whsec_legacy_plaintext"))
}

@Test func webhookNotifierL10nEnZhKeyAndFormatParity() throws {
    let en = WebhookNotifierL10n.en
    let zh = WebhookNotifierL10n.zhHans

    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(zh.keys))

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in en.keys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh value for \(key)")

        let enMatches = placeholderRegex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches.count == zhMatches.count, "Placeholder count mismatch for \(key)")

        let enSpecs = enMatches.map { (enVal as NSString).substring(with: $0.range) }
        let zhSpecs = zhMatches.map { (zhVal as NSString).substring(with: $0.range) }
        #expect(enSpecs == zhSpecs, "Placeholder specifiers mismatch for \(key)")
    }

    #expect(WebhookNotifierL10n.string("webhook.studio.title", localeCode: "en") == "Webhook Notifier Studio")
    #expect(WebhookNotifierL10n.string("webhook.studio.title", localeCode: "zh-CN") == "Webhook 推送工坊")
    #expect(WebhookNotifierL10n.format("webhook.card.pill_enabled", localeCode: "en", Int64(3)) == "3 Active")
    #expect(WebhookNotifierL10n.format("webhook.card.pill_enabled", localeCode: "zh-Hans", Int64(3)) == "3 条已启用")
}

