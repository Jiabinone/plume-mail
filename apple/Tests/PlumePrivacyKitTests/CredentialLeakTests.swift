import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

@Test func credentialLeakL10nHasExactEnAndZhKeyParity() {
    let enKeys = Set(CredentialLeakL10n.enTable.keys)
    let zhKeys = Set(CredentialLeakL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enValue = CredentialLeakL10n.enTable[key] ?? ""
        let zhValue = CredentialLeakL10n.zhHansTable[key] ?? ""
        #expect(!enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(enValue != zhValue)
    }
}

@Test func credentialLeakSummaryCountsActiveSeveritiesAndStatuses() {
    let findings = [
        CredentialLeakFinding(
            fingerprint: "fp1",
            messageId: "m1",
            accountId: "a1",
            folderPath: "INBOX",
            subject: "Keys",
            senderAddr: "ops@example.com",
            receivedAtTs: 1_770_000_000,
            category: .cloudAccessKey,
            severity: .critical,
            providerLabel: "AWS Access Key",
            maskedPreview: "AKIA••••7F9C",
            matchLocation: .body,
            status: .active
        ),
        CredentialLeakFinding(
            fingerprint: "fp2",
            messageId: "m1",
            accountId: "a1",
            folderPath: "INBOX",
            subject: "Keys",
            senderAddr: "ops@example.com",
            receivedAtTs: 1_770_000_000,
            category: .apiKey,
            severity: .high,
            providerLabel: "GitHub Token",
            maskedPreview: "ghp_••••8e1a",
            matchLocation: .snippet,
            status: .rotated
        ),
        CredentialLeakFinding(
            fingerprint: "fp3",
            messageId: "m2",
            accountId: "a1",
            folderPath: "Sent",
            subject: "Backup",
            senderAddr: "me@example.com",
            receivedAtTs: 1_770_000_100,
            category: .recoveryCodes,
            severity: .medium,
            providerLabel: "2FA Recovery Codes",
            maskedPreview: "2FA ×4 ••••9k2p",
            matchLocation: .body,
            status: .dismissed
        ),
    ]

    let summary = CredentialLeakSummary.summarize(findings)
    #expect(summary.totalCount == 3)
    #expect(summary.criticalCount == 1)
    #expect(summary.highCount == 0)
    #expect(summary.mediumCount == 0)
    #expect(summary.activeCount == 1)
    #expect(summary.rotatedCount == 1)
    #expect(summary.dismissedCount == 1)
    #expect(summary.affectedMessageCount == 2)
}

@Test func credentialLeakStorePersistsStatusesAndIsolatesDemoMode() {
    let suiteName = "plume.tests.credential-leak.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let liveStore = CredentialLeakStore(
        userDefaults: defaults,
        isDemoMode: false,
        commandLineArguments: []
    )
    #expect(liveStore.status(for: "abc123") == .active)
    liveStore.setStatus(.rotated, for: "ABC123")
    liveStore.setStatus(.dismissed, for: "def456")
    liveStore.recordScan(at: 1_775_000_123)

    let reloadedStore = CredentialLeakStore(
        userDefaults: defaults,
        isDemoMode: false,
        commandLineArguments: []
    )
    #expect(reloadedStore.status(for: "abc123") == .rotated)
    #expect(reloadedStore.status(for: "def456") == .dismissed)
    #expect(reloadedStore.lastScanAtTs() == 1_775_000_123)

    // Restoring to .active removes override cleanly
    reloadedStore.setStatus(.active, for: "abc123")
    #expect(reloadedStore.status(for: "abc123") == .active)

    // Demo store must never read or mutate the injected UserDefaults
    let demoStore = CredentialLeakStore(
        userDefaults: defaults,
        isDemoMode: true,
        commandLineArguments: []
    )
    #expect(demoStore.status(for: "def456") == .active)
    #expect(demoStore.lastScanAtTs() == nil)
    demoStore.setStatus(.rotated, for: "demo999")
    demoStore.recordScan(at: 1_888_000_000)

    let verifyUntouchedLive = CredentialLeakStore(
        userDefaults: defaults,
        isDemoMode: false,
        commandLineArguments: []
    )
    #expect(verifyUntouchedLive.status(for: "demo999") == .active)
    #expect(verifyUntouchedLive.status(for: "def456") == .dismissed)
    #expect(verifyUntouchedLive.lastScanAtTs() == 1_775_000_123)
}

@Test func credentialLeakEngineDetectsAllSixCategoriesWithoutRetainingPlaintext() {
    let openAiSecret = ["sk", "proj", "9A8B7C6D5E4F3G2H1J0K9L8M7N6P5Q4R3S2T9a2f"].joined(separator: "-")
    let stripeSecret = ["sk", "live", "51N9xYzAbCdEfGhIjKlMnOpQrStUvWx7f4c"].joined(separator: "_")
    let githubSecret = ["ghp", "9xK2mP7qR4sT8vW1yZ3bN5cM6dF0gH8e1a"].joined(separator: "_")
    let awsSecret = ["AKIA", "47CRWXYZ89AB7F9C"].joined()
    let pemKeyBody = "MIIEowIBAAKCAQEA7pQv9xK2mP7qR4sT8vW1yZ3bN5cM6dF0gH8e1a9K2mP"
    let pemSecret = """
    -----BEGIN RSA PRIVATE KEY-----
    \(pemKeyBody)
    -----END RSA PRIVATE KEY-----
    """
    let dsnSecret = "postgres://app_svc:S3cur3Pr0dPass99!@db.prod.internal:5432/orders"
    let jwtSecret = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3JfOTkxMiIsImFkbWluIjp0cnVlfQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
    let recoveryBlock = """
    Your 2FA recovery codes (save safely):
    k9m2-p4q8
    r7t3-v5w9
    x2y6-z8b4
    """

    let body = [
        "OpenAI: \(openAiSecret)",
        "Stripe: \(stripeSecret)",
        "GitHub: \(githubSecret)",
        "AWS: \(awsSecret)",
        pemSecret,
        "DB: \(dsnSecret)",
        "Authorization: Bearer \(jwtSecret)",
        recoveryBlock,
    ].joined(separator: "\n\n")

    let findings = CredentialLeakEngine.scanText(
        body,
        messageId: "work:INBOX:777",
        accountId: "work",
        folderPath: "INBOX",
        subject: "Env handoff",
        senderAddr: "ops@company.dev",
        receivedAtTs: 1_775_100_000,
        matchLocation: .body
    )

    let categories = Set(findings.map(\.category))
    #expect(categories == Set(CredentialLeakCategory.allCases))
    #expect(findings.count == 8)

    // Verify zero plaintext leakage across maskedPreview and summary lines
    let sensitiveFragments = [
        "9A8B7C6D5E4F3G2H",
        "51N9xYzAbCdEfGhI",
        "9xK2mP7qR4sT8vW1",
        "47CRWXYZ89AB",
        "MIIEowIBAAKCAQEA",
        "S3cur3Pr0dPass99!",
        "eyJzdWIiOiJ1c3Jf",
        "k9m2-p4q8",
        "r7t3-v5w9",
    ]
    for finding in findings {
        #expect(finding.fingerprint.count == 24)
        let summaryLine = finding.redactedSummaryLine(localeCode: "en")
        for secretFrag in sensitiveFragments {
            #expect(!finding.maskedPreview.contains(secretFrag))
            #expect(!summaryLine.contains(secretFrag))
            #expect(!finding.fingerprint.contains(secretFrag))
        }
    }

    // Verify exports also contain zero plaintext
    let md = CredentialLeakEngine.exportMarkdown(findings: findings, localeCode: "en")
    let csv = CredentialLeakEngine.exportCSV(findings: findings, includeUTF8BOM: true)
    #expect(csv.hasPrefix("\u{FEFF}fingerprint,status,severity,category"))
    #expect(md.contains("plume://message/work%3AINBOX%3A777?account=work"))
    #expect(csv.contains("plume://message/work%3AINBOX%3A777?account=work"))
    for secretFrag in sensitiveFragments {
        #expect(!md.contains(secretFrag))
        #expect(!csv.contains(secretFrag))
    }
}

@Test func credentialLeakEngineRejectsPlaceholdersPublicKeysAndBenignText() {
    let benignBody = """
    Here is an example config:
    OPENAI_API_KEY=sk-proj-YOUR_API_KEY_placeholder_00000000
    STRIPE_KEY=sk_live_example00000000000000
    AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE
    GITHUB_TOKEN=ghp_xxxxxxxxxxxxxxxxxxxxxxxxxxxx
    DATABASE_URL=postgres://user:password@localhost:5432/dev
    DATABASE_URL2=mysql://admin:<pass>@db.example.com:3306/app
    DATABASE_URL3=redis://default:changeme@cache.local:6379
    Authorization: Bearer your_token_placeholder_here
    Order #ORD-12345 shipped! Invoice #INV-99887 attached.
    Here is our SSH public key:
    -----BEGIN PUBLIC KEY-----
    MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA7pQv9xK2mP7qR4sT8vW1
    -----END PUBLIC KEY-----
    Only one code after recovery code mention: aaaa-bbbb
    """

    let findings = CredentialLeakEngine.scanText(
        benignBody,
        messageId: "work:INBOX:benign",
        accountId: "work",
        folderPath: "INBOX",
        subject: "Onboarding docs",
        senderAddr: "docs@company.dev",
        receivedAtTs: 1_775_100_000,
        matchLocation: .body
    )

    #expect(findings.isEmpty)
}

@Test func credentialLeakEngineDeduplicatesSnippetAndBodyBySha256Fingerprint() {
    let secret = ["ghp", "4Z8kL2mN9pQ5rS1tU7vW3xY6zA0bC8dE9f12"].joined(separator: "_")
    let msg = MessageSummary(
        id: "work:INBOX:501",
        accountId: "work",
        folderPath: "INBOX",
        uid: 501,
        threadId: "t-501",
        subject: "Token alert",
        from: EmailAddress(name: "SecOps", address: "secops@acme.io"),
        to: [EmailAddress(name: "Me", address: "me@acme.io")],
        dateTs: 1_775_200_000,
        snippet: "Leaked token: \(secret)",
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    let trashMsg = MessageSummary(
        id: "work:Trash:502",
        accountId: "work",
        folderPath: "Trash",
        uid: 502,
        threadId: "t-502",
        subject: "Old token",
        from: EmailAddress(name: "SecOps", address: "secops@acme.io"),
        to: [],
        dateTs: 1_775_199_000,
        snippet: "Leaked token: \(secret)",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )

    let expectedFp = CredentialLeakEngine.fingerprint(
        messageId: msg.id,
        category: .apiKey,
        normalizedMatch: secret
    )

    let findings = CredentialLeakEngine.scanMessages(
        [msg, trashMsg],
        bodiesByMessageId: [msg.id: "Full email body\nLeaked token: \(secret)\nRotate immediately."],
        states: [expectedFp: .rotated]
    )

    #expect(findings.count == 1)
    #expect(findings[0].fingerprint == expectedFp)
    #expect(findings[0].matchLocation == .body)
    #expect(findings[0].status == .rotated)
    #expect(findings[0].maskedPreview == "ghp_••••9f12")
}

@Test func credentialLeakDemoShowcaseProvidesFivePreMaskedSamples() {
    let enSamples = CredentialLeakEngine.demoShowcaseFindings(nowTs: 1_775_300_000, localeCode: "en")
    let zhSamples = CredentialLeakEngine.demoShowcaseFindings(nowTs: 1_775_300_000, localeCode: "zh-Hans")

    #expect(enSamples.count == 5)
    #expect(zhSamples.count == 5)
    #expect(enSamples.map(\.fingerprint) == zhSamples.map(\.fingerprint))
    #expect(enSamples.allSatisfy { $0.isDemoSample })
    #expect(Set(enSamples.map(\.category)).count >= 4)

    let filtered = CredentialLeakEngine.filterFindings(
        enSamples,
        status: .active,
        category: .connectionString,
        query: "db.prod.internal"
    )
    #expect(filtered.count == 1)
    #expect(filtered[0].providerLabel == "PostgreSQL DSN")
}

@Test func credentialLeakCsvEscapingAndAdditionalProviderCoverage() {
    let slackKey = ["xoxb", "123456789012", "1234567890123", "AbCdEfGhIjKlMnOpQrStUvWx"].joined(separator: "-")
    let sendGridKey = ["SG", "abcdefghijklmnop1234", "qrstuvwxyzABCDEF567890"].joined(separator: ".")
    let mongoDsn = "mongodb+srv://admin:Pr0dSecretP4ss!@cluster0.internal.net/prod"
    let bearerToken = "Bearer tok_live_998877665544332211aabbcc"

    let body = """
    Slack: \(slackKey)
    SendGrid: \(sendGridKey)
    Mongo: \(mongoDsn)
    Auth: \(bearerToken)
    """

    let findings = CredentialLeakEngine.scanText(
        body,
        messageId: "work:Sent:888",
        accountId: "work",
        folderPath: "Sent",
        subject: "Deploy, \"Secrets\" & Env",
        senderAddr: "ci@acme.io",
        receivedAtTs: 1_775_400_000,
        matchLocation: .body
    )

    #expect(findings.count == 4)
    let providers = Set(findings.map(\.providerLabel))
    #expect(providers.contains("Slack Token"))
    #expect(providers.contains("SendGrid API Key"))
    #expect(providers.contains("MongoDB DSN"))
    #expect(providers.contains("Bearer Token"))

    let csv = CredentialLeakEngine.exportCSV(findings: findings, includeUTF8BOM: false)
    #expect(csv.contains("\"Deploy, \"\"Secrets\"\" & Env\""))
    #expect(!csv.contains("Pr0dSecretP4ss!"))
    #expect(!csv.contains("AbCdEfGhIjKlMnOpQrSt"))
    #expect(!csv.contains("998877665544332211aa"))
}

@Test func credentialLeakCsvNeutralizesSpreadsheetFormulas() {
    let riskySubjects = [
        "=CMD|' /C calc'!A0",
        "+SUM(1,2)",
        "-1+2",
        "@IMPORTXML(\"https://evil.example\")",
        "\t=1+1",
        "\r=1+1",
        "\n=1+1",
        "\r\n=CMD|' /C calc'!A0",
        "  =HYPERLINK(\"https://evil.example\")",
        " \n=HYPERLINK(\"https://evil.example\")",
        " @SUM(A1:A2)",
    ]
    let findings = riskySubjects.enumerated().map { idx, subject in
        CredentialLeakFinding(
            fingerprint: "fp-\(idx)",
            messageId: "m-\(idx)",
            accountId: "work",
            folderPath: "+Inbox",
            subject: subject,
            senderAddr: "=evil@example.com",
            receivedAtTs: 1_775_400_000,
            category: .apiKey,
            severity: .high,
            providerLabel: "Generic Key",
            maskedPreview: "sk_••••1234",
            matchLocation: .body,
            status: .active
        )
    }

    let csv = CredentialLeakEngine.exportCSV(findings: findings, includeUTF8BOM: false)
    let rowStarts = findings.map { "\($0.fingerprint)," }
    for rowPrefix in rowStarts {
        #expect(csv.contains(rowPrefix), "Missing CSV row for \(rowPrefix)")
    }
    for subject in riskySubjects {
        let neutralized = "'" + subject
        let needsQuotes = neutralized.contains(",") || neutralized.contains("\"") || neutralized.contains("\n") || neutralized.contains("\r") || neutralized.contains("\r\n")
        let expectedCell = needsQuotes
            ? "\"\(neutralized.replacingOccurrences(of: "\"", with: "\"\""))\""
            : neutralized
        #expect(csv.contains(expectedCell), "Missing neutralized cell for \(subject)")
    }
    #expect(csv.contains("'+Inbox"))
    #expect(csv.contains("'=evil@example.com"))
}
