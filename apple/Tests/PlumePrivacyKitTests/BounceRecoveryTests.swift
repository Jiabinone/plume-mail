import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

@Suite("Bounce & NDR Recovery Radar")
struct BounceRecoveryTests {
    private static func makeMessage(
        id: String,
        accountId: String = "acct-work",
        fromName: String = "Mail Delivery Subsystem",
        fromAddress: String = "mailer-daemon@googlemail.com",
        subject: String = "Delivery Status Notification (Failure)",
        snippet: String = "",
        dateTs: Int64 = 1_767_200_000
    ) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: accountId,
            folderPath: "INBOX",
            uid: 42,
            threadId: "thread-\(id)",
            subject: subject,
            from: EmailAddress(name: fromName, address: fromAddress),
            to: [EmailAddress(name: "Jiabin", address: "me@studio.example")],
            dateTs: dateTs,
            snippet: snippet,
            isRead: false,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false
        )
    }

    private static func makeDetail(
        summary: MessageSummary,
        textBody: String,
        htmlBody: String? = nil
    ) -> MessageDetail {
        MessageDetail(
            summary: summary,
            cc: [],
            textBody: textBody,
            htmlBody: htmlBody,
            sanitizedHtml: htmlBody
        )
    }

    // MARK: - L10n Parity

    @Test func l10nEnAndZhKeysAndPlaceholdersMatch100Percent() {
        let enKeys = Set(BounceRecoveryL10n.enTable.keys)
        let zhKeys = Set(BounceRecoveryL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let regex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
        let stripPosition: (String) -> String = { raw in
            raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
        }

        for key in enKeys {
            let enVal = BounceRecoveryL10n.enTable[key]!
            let zhVal = BounceRecoveryL10n.zhHansTable[key]!
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enSpecs = regex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
                .compactMap { Range($0.range, in: enVal).map { String(enVal[$0]) } }
                .map(stripPosition)
                .sorted()
            let zhSpecs = regex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
                .compactMap { Range($0.range, in: zhVal).map { String(zhVal[$0]) } }
                .map(stripPosition)
                .sorted()
            #expect(enSpecs == zhSpecs, "Placeholder mismatch for key: \(key)")
        }
    }

    // MARK: - Detection & Anti-False-Positive Guardrails

    @Test func detectsEnglishChineseAndDsnStructuredBounces() {
        let gmailBounce = Self.makeMessage(
            id: "b-gmail",
            fromAddress: "mailer-daemon@googlemail.com",
            subject: "Delivery Status Notification (Failure)",
            snippet: "550 5.1.1 The email account <bad@acme.dev> does not exist."
        )
        #expect(BounceRecoveryEngine.isBounceMessage(gmailBounce))

        let zhBounce = Self.makeMessage(
            id: "b-zh",
            fromName: "系统管理员",
            fromAddress: "postmaster@mx.163.com",
            subject: "系统退信：邮件无法投递",
            snippet: "收件人：zhangsan@vendor.cn，原因：552 5.2.2 邮箱空间不足"
        )
        #expect(BounceRecoveryEngine.isBounceMessage(zhBounce))

        let customSenderDsn = Self.makeMessage(
            id: "b-dsn",
            fromName: "Gateway",
            fromAddress: "notify@custom-relay.io",
            subject: "Message Notice",
            snippet: "Reporting-MTA: dns; relay.io\nFinal-Recipient: rfc822; bob@client.io\nAction: failed\nStatus: 5.1.1"
        )
        #expect(BounceRecoveryEngine.isBounceMessage(customSenderDsn))
    }

    @Test func rejectsOrdinaryEmailsMentioningBounceOr550() {
        let analyticsEmail = Self.makeMessage(
            id: "normal-1",
            fromName: "Alice Wang",
            fromAddress: "alice@growth-team.io",
            subject: "Weekly funnel metrics & bounce rate check",
            snippet: "Our landing page bounce rate improved and error 550 in checkout logs was fixed."
        )
        let analyticsDetail = Self.makeDetail(
            summary: analyticsEmail,
            textBody: """
            Hi team,

            Quick update: our email bounce rate dropped to 0.4% and the backend 550 timeout spike has been resolved.
            Let's review tomorrow.
            """
        )

        #expect(!BounceRecoveryEngine.isBounceMessage(analyticsEmail))
        #expect(!BounceRecoveryEngine.isBounceMessage(analyticsDetail))
        #expect(BounceRecoveryEngine.parseBounce(detail: analyticsDetail) == nil)

        let falseDsnMention = Self.makeMessage(
            id: "normal-2",
            fromName: "Engineering",
            fromAddress: "eng@acme.com",
            subject: "RFC 3464 parser documentation",
            snippet: "Remember to parse Final-Recipient in the new service."
        )
        #expect(!BounceRecoveryEngine.isBounceMessage(falseDsnMention))
        #expect(BounceRecoveryEngine.parseBounce(message: falseDsnMention) == nil)
    }

    // MARK: - RFC 3464 Field Extraction

    @Test func parsesRfc3464HeadersIgnoringOwnAndDaemonAddresses() {
        let msg = Self.makeMessage(
            id: "dsn-1",
            fromAddress: "MAILER-DAEMON@outbound.example.net",
            subject: "Undelivered Mail Returned to Sender",
            snippet: "Undelivered mail"
        )
        let body = """
        This is the mail system at host outbound.example.net.

        From: me@studio.example
        Subject: Q2 Contract Renewal & Pricing

        Reporting-MTA: dns; outbound.example.net
        Remote-MTA: dns; aspmx.l.google.com
        Final-Recipient: rfc822; Former.Exec@Partner-Corp.com
        Action: failed
        Status: 5.1.1
        Diagnostic-Code: smtp; 550-5.1.1 The email account that you tried to reach does not exist.
        """
        let detail = Self.makeDetail(summary: msg, textBody: body)

        let parsed = BounceRecoveryEngine.parseBounce(
            detail: detail,
            ownAddresses: ["me@studio.example"]
        )

        #expect(parsed != nil)
        #expect(parsed?.failedRecipient == "former.exec@partner-corp.com")
        #expect(parsed?.smtpStatusCode == "550")
        #expect(parsed?.enhancedStatusCode == "5.1.1")
        #expect(parsed?.remoteMta == "aspmx.l.google.com")
        #expect(parsed?.originalSubject == "Q2 Contract Renewal & Pricing")
        #expect(parsed?.failureKind == .hardBounce)
        #expect(parsed?.diagnosticReason.contains("550-5.1.1") == true)
    }

    @Test func parsesChineseBounceWithHtmlFallbackBody() {
        let msg = Self.makeMessage(
            id: "zh-html-1",
            fromAddress: "postmaster@mx.qq.com",
            subject: "退信通知：发往客户邮件被退回",
            snippet: "投递失败"
        )
        let html = """
        <div><p>很抱歉，您的邮件无法投递到目标地址。</p>
        <p>收件人：finance@ClientDomain.cn</p>
        <p>原邮件主题：二月付款水单</p>
        <p>错误原因：552 5.2.2 邮箱空间不足，已超过配额。</p></div>
        """
        let detail = Self.makeDetail(summary: msg, textBody: "", htmlBody: html)
        let parsed = BounceRecoveryEngine.parseBounce(detail: detail)

        #expect(parsed != nil)
        #expect(parsed?.failedRecipient == "finance@clientdomain.cn")
        #expect(parsed?.originalSubject == "二月付款水单")
        #expect(parsed?.smtpStatusCode == "552")
        #expect(parsed?.enhancedStatusCode == "5.2.2")
        #expect(parsed?.failureKind == .mailboxFull)
    }

    // MARK: - 5-Kind Classification Matrix

    @Test func classifiesAllFiveFailureKindsAccurately() {
        #expect(
            BounceRecoveryEngine.classifyFailureKind(
                smtpStatusCode: "550",
                enhancedStatusCode: "5.1.1",
                diagnosticText: "550 5.1.1 User unknown"
            ) == .hardBounce
        )
        #expect(
            BounceRecoveryEngine.classifyFailureKind(
                smtpStatusCode: "552",
                enhancedStatusCode: "5.2.2",
                diagnosticText: "552 5.2.2 Mailbox full / quota exceeded"
            ) == .mailboxFull
        )
        #expect(
            BounceRecoveryEngine.classifyFailureKind(
                smtpStatusCode: "554",
                enhancedStatusCode: "5.7.26",
                diagnosticText: "554 5.7.26 DMARC policy reject"
            ) == .policyBlock
        )
        // 550 with 5.7.1 policy block must classify as policyBlock rather than hardBounce
        #expect(
            BounceRecoveryEngine.classifyFailureKind(
                smtpStatusCode: "550",
                enhancedStatusCode: "5.7.1",
                diagnosticText: "550 5.7.1 Message blocked due to SPF failure"
            ) == .policyBlock
        )
        #expect(
            BounceRecoveryEngine.classifyFailureKind(
                smtpStatusCode: "451",
                enhancedStatusCode: "4.4.1",
                diagnosticText: "451 4.4.1 Greylisted, connection timeout, try again later"
            ) == .softBounce
        )
        #expect(
            BounceRecoveryEngine.classifyFailureKind(
                smtpStatusCode: nil,
                enhancedStatusCode: nil,
                diagnosticText: "Remote system returned an unspecified delivery notice"
            ) == .unknown
        )
    }

    // MARK: - Store Persistence & Demo Isolation

    @Test func storePersistsAndIsolatesDemoModeFromUserDefaults() {
        let suiteName = "plume.bounce.tests.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let liveStore = BounceRecoveryStore(
            userDefaults: testDefaults,
            isDemoMode: false,
            commandLineArguments: []
        )
        _ = liveStore.setSuppressed("Dead@Partner.IO", suppressed: true)
        _ = liveStore.setResolved(messageId: "msg-1", resolved: true)
        _ = liveStore.setNote("Ask ops for new email", for: "dead@partner.io")

        let reloaded = BounceRecoveryStore(
            userDefaults: testDefaults,
            isDemoMode: false,
            commandLineArguments: []
        )
        #expect(reloaded.isSuppressed("dead@partner.io"))
        #expect(reloaded.isResolved(messageId: "msg-1"))
        #expect(reloaded.note(for: "DEAD@partner.io") == "Ask ops for new email")

        // Demo store must remain isolated in memory and never touch testDefaults
        let demoStore = BounceRecoveryStore(
            userDefaults: testDefaults,
            isDemoMode: true,
            commandLineArguments: []
        )
        #expect(!demoStore.isSuppressed("dead@partner.io"))
        _ = demoStore.setSuppressed("demo-only@example.com", suppressed: true)
        #expect(demoStore.isSuppressed("demo-only@example.com"))

        let reloadedAfterDemo = BounceRecoveryStore(
            userDefaults: testDefaults,
            isDemoMode: false,
            commandLineArguments: []
        )
        #expect(!reloadedAfterDemo.isSuppressed("demo-only@example.com"))
        #expect(reloadedAfterDemo.isSuppressed("dead@partner.io"))

        _ = reloadedAfterDemo.resetAll()
        #expect(!reloadedAfterDemo.isSuppressed("dead@partner.io"))
        #expect(!reloadedAfterDemo.isResolved(messageId: "msg-1"))
    }

    // MARK: - Scan, Summarize, Filter & Resend Draft

    @Test func scanSummarizeFilterAndBuildResendDraft() {
        let m1 = Self.makeMessage(
            id: "b1",
            subject: "Delivery Status Notification (Failure)",
            snippet: "Final-Recipient: rfc822; dead@acme.com\n550 5.1.1 User unknown",
            dateTs: 1_767_200_100
        )
        let m2 = Self.makeMessage(
            id: "b2",
            fromAddress: "postmaster@mx.test.com",
            subject: "系统退信",
            snippet: "收件人：full@vendor.cn 552 5.2.2 邮箱空间不足",
            dateTs: 1_767_200_200
        )
        let normal = Self.makeMessage(
            id: "n1",
            fromAddress: "friend@example.com",
            subject: "Lunch tomorrow?",
            snippet: "Let's meet at noon.",
            dateTs: 1_767_200_300
        )

        let hygiene = BounceHygieneSnapshot(
            suppressedRecipients: ["dead@acme.com"],
            resolvedMessageIds: []
        )

        // Include duplicate m1 to confirm deduplication
        let items = BounceRecoveryEngine.scanMessages([m1, m2, normal, m1], hygieneState: hygiene)
        #expect(items.count == 2)
        #expect(items[0].id == "b2")
        #expect(items[1].id == "b1")
        #expect(items[1].resolutionState == .suppressed)

        let summary = BounceRecoveryEngine.summarize(items)
        #expect(summary.totalCount == 2)
        #expect(summary.hardCount == 1)
        #expect(summary.mailboxFullCount == 1)
        #expect(summary.suppressedCount == 1)
        #expect(summary.openCount == 1)

        let openOnly = BounceRecoveryEngine.filter(items, filter: .all, onlyOpen: true, query: "")
        #expect(openOnly.map(\.id) == ["b2"])

        let queryMatch = BounceRecoveryEngine.filter(items, filter: .all, onlyOpen: false, query: "5.1.1")
        #expect(queryMatch.map(\.id) == ["b1"])

        let hardResend = BounceRecoveryEngine.buildResendDraft(for: items[1], localeCode: "en")
        #expect(hardResend.to.isEmpty)
        let retryResend = BounceRecoveryEngine.buildResendDraft(for: items[0], localeCode: "zh-Hans")
        #expect(retryResend.to == "full@vendor.cn")
    }

    // MARK: - CSV & Markdown Export Safety + Demo Showcase

    @Test func exportsSafeRfc4180CsvMarkdownAndDemoShowcase() {
        let dangerousItem = BounceDiagnosticItem(
            id: "exp-1",
            messageId: "exp-1",
            accountId: "acct-1",
            bounceSender: "mailer-daemon@mx.test",
            failedRecipient: "target@test.io",
            originalSubject: "=SUM(A1:A2), \"Urgent\" | Review",
            smtpStatusCode: "550",
            enhancedStatusCode: "5.1.1",
            remoteMta: "mx.test",
            failureKind: .hardBounce,
            diagnosticReason: "@cmd|calc\nLine2",
            recommendedActionKey: "bounce.action_hint.hard_bounce",
            receivedAtTs: 1_767_200_000,
            resolutionState: .open,
            isDemoSample: false
        )

        let csv = BounceRecoveryEngine.exportCSV(
            items: [dangerousItem],
            localeCode: "en",
            escapeFormulaInjection: true,
            includeUTF8BOM: false
        )
        #expect(csv.contains("\"'=SUM(A1:A2), \"\"Urgent\"\" | Review\""))
        #expect(csv.contains("\"'@cmd|calc\nLine2\""))
        #expect(csv.contains("plume://message/exp-1"))

        let newlineWhitespaceItem = BounceDiagnosticItem(
            id: "exp-2",
            messageId: "exp-2",
            accountId: "acct-1",
            bounceSender: "mailer-daemon@mx.test",
            failedRecipient: " \n=recipient@test.io",
            originalSubject: "\n=CMD|' /C calc'!A0",
            smtpStatusCode: "550",
            enhancedStatusCode: "5.1.1",
            remoteMta: "mx.test",
            failureKind: .hardBounce,
            diagnosticReason: "  @cmd|calc",
            recommendedActionKey: "bounce.action_hint.hard_bounce",
            receivedAtTs: 1_767_200_000,
            resolutionState: .open,
            isDemoSample: false
        )
        let crlfItem = BounceDiagnosticItem(
            id: "exp-3",
            messageId: "exp-3",
            accountId: "acct-1",
            bounceSender: "mailer-daemon@mx.test",
            failedRecipient: "target3@test.io",
            originalSubject: "\r\n+1+1",
            smtpStatusCode: "550",
            enhancedStatusCode: "5.1.1",
            remoteMta: "mx.test",
            failureKind: .hardBounce,
            diagnosticReason: "\t=1+1",
            recommendedActionKey: "bounce.action_hint.hard_bounce",
            receivedAtTs: 1_767_200_000,
            resolutionState: .open,
            isDemoSample: false
        )
        let edgeCsv = BounceRecoveryEngine.exportCSV(
            items: [newlineWhitespaceItem, crlfItem],
            localeCode: "en",
            escapeFormulaInjection: true,
            includeUTF8BOM: false
        )
        #expect(edgeCsv.contains("\"' \n=recipient@test.io\""))
        #expect(edgeCsv.contains("\"'\n=CMD|' /C calc'!A0\""))
        #expect(edgeCsv.contains("'  @cmd|calc"))
        #expect(edgeCsv.contains("\"'\r\n+1+1\""))
        #expect(edgeCsv.contains("'\t=1+1"))

        let md = BounceRecoveryEngine.exportMarkdown(
            items: [dangerousItem],
            summary: BounceRecoveryEngine.summarize([dangerousItem]),
            localeCode: "en"
        )
        #expect(md.contains("[exp-1](plume://message/exp-1)"))
        #expect(md.contains("\\|"))

        let demoZh = BounceRecoveryEngine.demoShowcaseItems(localeCode: "zh-Hans")
        #expect(demoZh.count == 4)
        #expect(demoZh.map(\.failureKind) == [.hardBounce, .mailboxFull, .policyBlock, .softBounce])
        #expect(demoZh.allSatisfy { $0.isDemoSample })
    }
}
