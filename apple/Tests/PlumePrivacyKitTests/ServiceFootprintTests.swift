import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

private func makeMessage(
    id: String,
    accountId: String = "acct-work",
    folderPath: String = "INBOX",
    subject: String,
    from: String,
    to: [String] = ["alice@fastmail.com"],
    dateTs: Int64 = 1_700_000_000,
    snippet: String = "",
    isDraft: Bool = false,
    otpCode: String? = nil,
    otpService: String? = nil,
    category: MailCategory = .primary
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: folderPath,
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(address: from),
        to: to.map { EmailAddress(address: $0) },
        dateTs: dateTs,
        snippet: snippet,
        isRead: false,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false,
        otpCode: otpCode,
        otpService: otpService,
        category: category
    )
}

private func makeAccount(id: String = "acct-work", email: String = "alice@fastmail.com") -> AccountInfo {
    AccountInfo(
        id: id,
        displayName: id,
        email: EmailAddress(address: email),
        color: .blue,
        protocolType: .imapSmtp,
        enabled: true,
        state: .connected,
        unreadCount: 0
    )
}

@Test func serviceFootprintCoversAllEightCategoriesAndBrandBeautification() {
    #expect(ServiceFootprintEngine.categorize(domain: "github.com") == .devCloud)
    #expect(ServiceFootprintEngine.categorize(domain: "openai.com") == .aiTools)
    #expect(ServiceFootprintEngine.categorize(domain: "stripe.com") == .financeBank)
    #expect(ServiceFootprintEngine.categorize(domain: "notion.so") == .productivity)
    #expect(ServiceFootprintEngine.categorize(domain: "salesforce.com") == .workSaas)
    #expect(ServiceFootprintEngine.categorize(domain: "airbnb.com") == .shoppingTravel)
    #expect(ServiceFootprintEngine.categorize(domain: "reddit.com") == .socialCommunity)
    #expect(ServiceFootprintEngine.categorize(domain: "example-unknown.org") == .other)

    // Keyword fallback
    #expect(ServiceFootprintEngine.categorize(domain: "acme-bank.io") == .financeBank)
    #expect(ServiceFootprintEngine.categorize(domain: "my-cloud.dev") == .devCloud)
    #expect(ServiceFootprintEngine.categorize(domain: "fast-ai.tools") == .aiTools)
    #expect(ServiceFootprintEngine.categorize(domain: "shop-express.io") == .shoppingTravel)
    #expect(ServiceFootprintEngine.categorize(domain: "team-crm.io") == .workSaas)
    #expect(ServiceFootprintEngine.categorize(domain: "notes-workspace.io") == .productivity)
    #expect(ServiceFootprintEngine.categorize(domain: "dev-forum.org") == .socialCommunity)

    #expect(ServiceFootprintEngine.displayName(forNormalizedDomain: "github.com") == "GitHub")
    #expect(ServiceFootprintEngine.displayName(forNormalizedDomain: "cloudflare.com") == "Cloudflare")
    #expect(ServiceFootprintEngine.displayName(forNormalizedDomain: "acme-labs.io") == "Acme Labs")
}

@Test func serviceFootprintNormalizesSubdomainsAndTwoPartTLDs() {
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "noreply@mail.github.com") == "github.com")
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "security@id.atlassian.com") == "atlassian.com")
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "account@updates.notion.so") == "notion.so")
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "auth@mail.alerts.service.co.uk") == "service.co.uk")
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "noreply@notify.vendor.com.cn") == "vendor.com.cn")
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "signin@alerts.aws.amazon.com") == "aws.amazon.com")
    #expect(ServiceFootprintEngine.normalizeServiceDomain(fromEmailOrHost: "invalid-host") == nil)
}

@Test func serviceFootprintDetectsStrongSignalsAndSuppressesMarketingFalsePositives() {
    let accounts = [makeAccount(id: "acct-work", email: "alice@fastmail.com")]

    let messages: [MessageSummary] = [
        // Strong welcome + verification (EN)
        makeMessage(
            id: "m1",
            subject: "Welcome to Linear — verify your email",
            from: "noreply@notifications.linear.app",
            to: ["alice+saas@fastmail.com"],
            dateTs: 1_700_000_100
        ),
        // Strong security / 2FA + password reset (ZH)
        makeMessage(
            id: "m2",
            subject: "阿里云：安全提醒与重置密码验证码",
            from: "system@mail.aliyun.com",
            to: ["alice+dev@fastmail.com"],
            dateTs: 1_700_000_200,
            snippet: "您的验证码为 839201，用于新设备登录两步验证。"
        ),
        // OTP metadata signal
        makeMessage(
            id: "m3",
            subject: "Your Stripe sign-in check",
            from: "alerts@stripe.com",
            to: ["alice+billing@fastmail.com"],
            dateTs: 1_700_000_300,
            otpCode: "482910",
            otpService: "Stripe"
        ),
        // Marketing / newsletter false positives that MUST be ignored
        makeMessage(
            id: "fp-newsletter",
            subject: "Weekly Digest: Top 10 AI repos & 40% off Pro",
            from: "digest@news-vendor.io",
            dateTs: 1_700_000_400,
            snippet: "Click unsubscribe if you do not want this newsletter.",
            category: .newsletters
        ),
        makeMessage(
            id: "fp-welcome-newsletter",
            subject: "Welcome to our weekly newsletter!",
            from: "editor@promo-daily.com",
            dateTs: 1_700_000_500,
            snippet: "20% off annual plan with promo code SAVE20.",
            category: .promotions
        ),
        makeMessage(
            id: "fp-personal-gmail",
            subject: "验证码测试",
            from: "friend@gmail.com",
            dateTs: 1_700_000_600
        ),
        makeMessage(
            id: "fp-trash",
            folderPath: "Trash",
            subject: "Welcome to TrashService",
            from: "noreply@trashservice.io",
            dateTs: 1_700_000_700
        ),
        makeMessage(
            id: "fp-draft",
            subject: "Welcome to DraftService",
            from: "noreply@draftservice.io",
            dateTs: 1_700_000_800,
            isDraft: true
        ),
    ]

    let records = ServiceFootprintEngine.scan(messages: messages, accounts: accounts)
    let domains = Set(records.map(\.serviceDomain))

    #expect(domains == ["linear.app", "aliyun.com", "stripe.com"])

    let aliyun = records.first { $0.serviceDomain == "aliyun.com" }
    #expect(aliyun?.hasPasswordResetSignal == true)
    #expect(aliyun?.securitySignalCount == 1)
    #expect(aliyun?.aliasesUsed == ["alice+dev@fastmail.com"])

    let linear = records.first { $0.serviceDomain == "linear.app" }
    #expect(linear?.hasWelcomeSignal == true)
    #expect(linear?.category == .devCloud)
    #expect(linear?.aliasesUsed == ["alice+saas@fastmail.com"])
}

@Test func serviceFootprintParsesPlusAliasesGroupsAndSummarizes() {
    let parsedPlus = ServiceFootprintEngine.parseEmailAlias("  Alice+GitHub@FastMail.com ")
    #expect(parsedPlus.email == "alice+github@fastmail.com")
    #expect(parsedPlus.isPlusAlias == true)
    #expect(parsedPlus.plusTag == "github")

    let parsedPlain = ServiceFootprintEngine.parseEmailAlias("alice@fastmail.com")
    #expect(parsedPlain.isPlusAlias == false)
    #expect(parsedPlain.plusTag == nil)

    let acct = makeAccount(id: "acct-1", email: "alice@fastmail.com")
    let messages = [
        makeMessage(
            id: "g1",
            accountId: "acct-1",
            subject: "Welcome to GitHub",
            from: "noreply@github.com",
            to: ["alice+dev@fastmail.com", "cc-colleague@other.org"],
            dateTs: 100
        ),
        makeMessage(
            id: "g2",
            accountId: "acct-1",
            subject: "GitHub 2FA verification code",
            from: "security@mail.github.com",
            to: [], // empty recipient should safely fall back to account email
            dateTs: 200
        ),
        makeMessage(
            id: "c1",
            accountId: "acct-1",
            subject: "Verify your email on Cloudflare",
            from: "noreply@notify.cloudflare.com",
            to: ["alice+dev@fastmail.com"],
            dateTs: 300
        ),
    ]

    let overrides: [String: ServiceMigrationStatus] = [
        "github.com": .keep,
        "cloudflare.com": .migrate,
    ]
    let records = ServiceFootprintEngine.scan(messages: messages, accounts: [acct], statusOverrides: overrides)
    #expect(records.count == 2)

    let github = records.first { $0.serviceDomain == "github.com" }
    #expect(github?.emailCount == 2)
    #expect(github?.aliasesUsed == ["alice+dev@fastmail.com", "alice@fastmail.com"])
    #expect(github?.firstSeenTs == 100)
    #expect(github?.lastActivityTs == 200)
    #expect(github?.latestMessageId == "g2")
    #expect(github?.migrationStatus == .keep)

    let buckets = ServiceFootprintEngine.groupByAlias(records)
    #expect(buckets.count == 2)
    let devBucket = buckets.first { $0.aliasEmail == "alice+dev@fastmail.com" }
    #expect(devBucket?.isPlusAlias == true)
    #expect(devBucket?.plusTag == "dev")
    #expect(devBucket?.serviceCount == 2)
    #expect(devBucket?.pendingActionCount == 1)

    let summary = ServiceFootprintEngine.summarize(records)
    #expect(summary.totalServices == 2)
    #expect(summary.uniqueAliases == 2)
    #expect(summary.plusAliasCount == 1)
    #expect(summary.withSecurityCount == 1)
    #expect(summary.keepCount == 1)
    #expect(summary.migrateCount == 1)
    #expect(summary.completionRatio == 1.0)
}

@Test func serviceFootprintStorePersistsAndIsolatesDemoMode() {
    let suiteName = "plume.tests.footprint.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let liveStore = ServiceFootprintStore(userDefaults: defaults, isDemoMode: false, commandLineArguments: [])
    liveStore.setStatus(.migrate, for: "GitHub.com")
    liveStore.recordScan(at: 1_700_123_456)
    #expect(liveStore.status(for: "github.com") == .migrate)

    let reloadedLive = ServiceFootprintStore(userDefaults: defaults, isDemoMode: false, commandLineArguments: [])
    #expect(reloadedLive.status(for: "github.com") == .migrate)
    #expect(reloadedLive.lastScanAtTs() == 1_700_123_456)

    // Demo store must NOT read or mutate persistent UserDefaults
    let demoStore = ServiceFootprintStore(userDefaults: defaults, isDemoMode: true, commandLineArguments: [])
    #expect(demoStore.status(for: "github.com") == .unreviewed)
    demoStore.setStatus(.close, for: "notion.so")
    demoStore.recordScan(at: 1_700_999_999)
    #expect(demoStore.status(for: "notion.so") == .close)

    let verifyUntouched = ServiceFootprintStore(userDefaults: defaults, isDemoMode: false, commandLineArguments: [])
    #expect(verifyUntouched.status(for: "notion.so") == .unreviewed)
    #expect(verifyUntouched.status(for: "github.com") == .migrate)
    #expect(verifyUntouched.lastScanAtTs() == 1_700_123_456)
}

@Test func serviceFootprintExportsMarkdownAndFormulaSafeCSV() {
    let dangerous = ServiceAccountRecord(
        serviceDomain: "evil-service.io",
        displayName: "=cmd|' /C calc'!A0",
        category: .other,
        aliasesUsed: ["+alias@example.com", "-tag@example.com"],
        accountIds: ["acct-1"],
        firstSeenTs: 1_700_000_000,
        lastActivityTs: 1_700_000_500,
        emailCount: 1,
        securitySignalCount: 1,
        hasPasswordResetSignal: false,
        hasWelcomeSignal: true,
        latestMessageId: "msg-csv-1",
        latestSubject: "@SUM(1+1), \"quoted\" subject",
        migrationStatus: .migrate,
        isDemoSample: false
    )
    let kept = ServiceAccountRecord(
        serviceDomain: "github.com",
        displayName: "GitHub",
        category: .devCloud,
        aliasesUsed: ["alice+dev@fastmail.com"],
        accountIds: ["acct-1"],
        firstSeenTs: 1_700_000_100,
        lastActivityTs: 1_700_000_900,
        emailCount: 3,
        securitySignalCount: 2,
        hasPasswordResetSignal: false,
        hasWelcomeSignal: true,
        latestMessageId: "msg-gh-1",
        latestSubject: "Passkey added",
        migrationStatus: .keep,
        isDemoSample: false
    )

    let md = ServiceFootprintEngine.exportMarkdownChecklist([kept, dangerous], localeCode: "en")
    #expect(md.contains("- [x] **GitHub** (`github.com`)"))
    #expect(md.contains("- [ ] **=cmd|' /C calc'!A0** (`evil-service.io`)"))
    #expect(md.contains("plume://message/msg-gh-1"))
    #expect(md.contains("plume://message/msg-csv-1"))

    let csv = ServiceFootprintEngine.exportCSV([dangerous], includeUTF8BOM: true)
    #expect(csv.hasPrefix("\u{FEFF}service_domain,"))
    #expect(csv.contains("\r\n"))
    // Formula triggers (=, +, @) must be neutralized with leading apostrophe
    #expect(csv.contains("'=cmd|' /C calc'!A0"))
    #expect(csv.contains("'+alias@example.com; -tag@example.com"))
    #expect(csv.contains("\"'@SUM(1+1), \"\"quoted\"\" subject\""))

    let edgeRecord = ServiceAccountRecord(
        serviceDomain: "edge.io",
        displayName: "\n=CMD|' /C calc'!A0",
        category: .other,
        aliasesUsed: [" \n=evil@edge.io"],
        accountIds: ["acct-1"],
        firstSeenTs: 1_700_000_000,
        lastActivityTs: 1_700_000_500,
        emailCount: 1,
        securitySignalCount: 0,
        hasPasswordResetSignal: false,
        hasWelcomeSignal: false,
        latestMessageId: "msg-csv-2",
        latestSubject: "\r\n+1+1",
        migrationStatus: .migrate,
        isDemoSample: false
    )
    let edgeWsRecord = ServiceAccountRecord(
        serviceDomain: "edge-ws.io",
        displayName: "  @SUM(A1:A2)",
        category: .other,
        aliasesUsed: [],
        accountIds: ["acct-1"],
        firstSeenTs: 1_700_000_000,
        lastActivityTs: 1_700_000_500,
        emailCount: 1,
        securitySignalCount: 0,
        hasPasswordResetSignal: false,
        hasWelcomeSignal: false,
        latestMessageId: "msg-csv-3",
        latestSubject: " \t-2+3",
        migrationStatus: .migrate,
        isDemoSample: false
    )
    let edgeCsv = ServiceFootprintEngine.exportCSV([edgeRecord, edgeWsRecord], includeUTF8BOM: false)
    #expect(edgeCsv.contains("\"'\n=CMD|' /C calc'!A0\""))
    #expect(edgeCsv.contains("\"' \n=evil@edge.io\""))
    #expect(edgeCsv.contains("\"'\r\n+1+1\""))
    #expect(edgeCsv.contains("'  @SUM(A1:A2)"))
    #expect(edgeCsv.contains("' \t-2+3"))
}

@Test func serviceFootprintDemoShowcaseAndL10nParity() {
    let demoEn = ServiceFootprintEngine.demoShowcaseRecords(localeCode: "en")
    let demoZh = ServiceFootprintEngine.demoShowcaseRecords(localeCode: "zh-Hans", statusOverrides: ["linear.app": .keep])
    #expect(demoEn.count == 8)
    #expect(demoZh.count == 8)
    #expect(demoEn.allSatisfy { $0.isDemoSample })
    #expect(demoZh.first { $0.serviceDomain == "linear.app" }?.migrationStatus == .keep)

    let buckets = ServiceFootprintEngine.groupByAlias(demoEn)
    #expect(buckets.contains { $0.plusTag == "dev" })
    #expect(buckets.contains { $0.plusTag == "ai" })
    #expect(buckets.contains { $0.plusTag == "billing" })
    #expect(buckets.contains { $0.plusTag == "saas" })

    let enKeys = Set(ServiceFootprintL10n.enTable.keys)
    let zhKeys = Set(ServiceFootprintL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enVal = ServiceFootprintL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let zhVal = ServiceFootprintL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        #expect(!enVal.isEmpty)
        #expect(!zhVal.isEmpty)
    }
}
