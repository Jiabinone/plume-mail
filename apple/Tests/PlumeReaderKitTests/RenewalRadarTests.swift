import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("SaaS Renewal & Trial Radar")
struct RenewalRadarTests {
    private static let fixedCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private static func makeDate(year: Int, month: Int, day: Int, hour: Int = 12) -> Date {
        fixedCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private static func makeMessage(
        id: String,
        accountId: String = "acct-work",
        subject: String,
        snippet: String = "",
        senderName: String = "Acme Billing",
        senderEmail: String = "billing@acme.com",
        date: Date
    ) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: accountId,
            folderPath: "INBOX",
            uid: 100,
            threadId: "thread-\(id)",
            subject: subject,
            from: EmailAddress(name: senderName, address: senderEmail),
            to: [EmailAddress(name: "User", address: "user@example.com")],
            dateTs: Int64(date.timeIntervalSince1970),
            snippet: snippet,
            isRead: false,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false
        )
    }

    private static func makeAttachment(
        messageId: String,
        partId: String = "p1",
        accountId: String = "acct-work",
        filename: String,
        subject: String,
        senderName: String = "OpenAI Billing",
        senderAddr: String = "billing@openai.com",
        date: Date,
        category: AttachmentCategory = .pdfInvoice,
        isInline: Bool = false
    ) -> IndexedAttachmentItem {
        IndexedAttachmentItem(
            messageId: messageId,
            accountId: accountId,
            partId: partId,
            filename: filename,
            contentType: "application/pdf",
            sizeBytes: 12_000,
            category: category,
            isInline: isInline,
            senderName: senderName,
            senderAddr: senderAddr,
            subject: subject,
            messageDateTs: Int64(date.timeIntervalSince1970)
        )
    }

    // MARK: - L10n Parity

    @Test func l10nEnAndZhKeysAndPlaceholdersMatch100Percent() {
        let enKeys = Set(RenewalRadarL10n.enTable.keys)
        let zhKeys = Set(RenewalRadarL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let regex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
        let stripPosition: (String) -> String = { raw in
            raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
        }

        for key in enKeys {
            let enVal = RenewalRadarL10n.enTable[key]!
            let zhVal = RenewalRadarL10n.zhHansTable[key]!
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

    // MARK: - Bilingual Detection & Cadence Normalization

    @Test func detectsEnAndZhRenewalsTrialsAndDomainExpirations() {
        let now = Self.makeDate(year: 2027, month: 1, day: 10)
        let nowTs = Int64(now.timeIntervalSince1970)

        let messages: [MessageSummary] = [
            Self.makeMessage(
                id: "m-trial",
                subject: "Figma Organization free trial ends in 2 days",
                snippet: "Your team will be billed $45.00/mo unless cancelled.",
                senderName: "Figma Billing",
                senderEmail: "billing@figma.com",
                date: now
            ),
            Self.makeMessage(
                id: "m-annual-zh",
                subject: "Cursor Pro 年付订阅即将自动续费 ¥1,200.00/年",
                snippet: "将于 2027-01-20 自动扣费。",
                senderName: "Cursor 团队",
                senderEmail: "billing@cursor.com",
                date: Self.makeDate(year: 2027, month: 1, day: 8)
            ),
            Self.makeMessage(
                id: "m-domain-zh",
                subject: "域名续期提醒：example.dev 域名即将到期",
                snippet: "续期费用 USD 12.00，到期日 2027年1月18日。",
                senderName: "Cloudflare",
                senderEmail: "noreply@cloudflare.com",
                date: Self.makeDate(year: 2027, month: 1, day: 5)
            ),
            Self.makeMessage(
                id: "m-quarterly",
                subject: "Notion Business quarterly subscription renews on 2027-02-01",
                snippet: "Amount: €60.00",
                senderName: "Notion Receipts",
                senderEmail: "billing@makenotion.com",
                date: Self.makeDate(year: 2027, month: 1, day: 1)
            ),
            Self.makeMessage(
                id: "m-cancelled-email",
                subject: "Your Dropbox subscription has been cancelled",
                snippet: "Cancellation confirmed. No future billing.",
                senderName: "Dropbox",
                senderEmail: "no-reply@dropbox.com",
                date: now
            ),
            Self.makeMessage(
                id: "m-noise",
                subject: "Weekly engineering sync notes",
                snippet: "Please review the Q1 roadmap doc.",
                senderName: "Alex",
                senderEmail: "alex@team.dev",
                date: now
            ),
        ]

        let attachments: [IndexedAttachmentItem] = [
            Self.makeAttachment(
                messageId: "m-att-only",
                filename: "OpenAI-Monthly-Invoice-$20.00.pdf",
                subject: "Your OpenAI monthly billing statement",
                date: Self.makeDate(year: 2026, month: 12, day: 25)
            )
        ]

        let items = RenewalRadarEngine.detectItems(
            messages: messages,
            attachments: attachments,
            overrides: [:],
            nowTs: nowTs,
            includeDemoFallback: false,
            calendar: Self.fixedCalendar
        )

        #expect(items.count == 5)
        let bySourceMsg = Dictionary(uniqueKeysWithValues: items.map { ($0.sourceMessageId, $0) })

        let trial = bySourceMsg["m-trial"]!
        #expect(trial.cadence == .trialEnding)
        #expect(trial.urgency == .urgent)
        #expect(trial.daysUntilRenewal == 2)
        #expect(trial.amount == 45.0)
        #expect(trial.effectiveCurrency == "USD")

        let annualZh = bySourceMsg["m-annual-zh"]!
        #expect(annualZh.cadence == .annual)
        #expect(annualZh.urgency == .upcoming)
        #expect(annualZh.daysUntilRenewal == 10)
        #expect(annualZh.amount == 1200.0)
        #expect(annualZh.effectiveCurrency == "CNY")
        #expect(annualZh.monthlyEquivalent == 100.0)
        #expect(annualZh.annualEquivalent == 1200.0)

        let domain = bySourceMsg["m-domain-zh"]!
        #expect(domain.cadence == .domainRenewal)
        #expect(domain.daysUntilRenewal == 8)
        #expect(domain.amount == 12.0)
        #expect(domain.effectiveCurrency == "USD")

        let quarterly = bySourceMsg["m-quarterly"]!
        #expect(quarterly.cadence == .quarterly)
        #expect(quarterly.urgency == .active)
        #expect(quarterly.effectiveCurrency == "EUR")
        #expect(quarterly.monthlyEquivalent == 20.0)
        #expect(quarterly.annualEquivalent == 240.0)

        let monthlyAtt = bySourceMsg["m-att-only"]!
        #expect(monthlyAtt.sourceKind == .attachment)
        #expect(monthlyAtt.cadence == .monthly)
        #expect(monthlyAtt.amount == 20.0)
        #expect(monthlyAtt.monthlyEquivalent == 20.0)
        #expect(monthlyAtt.annualEquivalent == 240.0)
    }

    // MARK: - Multi-Currency Burn Rate, Duplicates & Cancelled Exclusions

    @Test func burnRateSeparatesCurrenciesExcludesTrialsAndCancelledAndFlagsDuplicates() {
        let now = Self.makeDate(year: 2027, month: 1, day: 10)
        let nowTs = Int64(now.timeIntervalSince1970)

        let messages: [MessageSummary] = [
            // USD monthly $20 -> $20/mo, $240/yr
            Self.makeMessage(
                id: "m-linear-1",
                accountId: "acct-1",
                subject: "Linear Team monthly subscription invoice $20.00/mo",
                senderName: "Linear Billing",
                senderEmail: "billing@linear.app",
                date: Self.makeDate(year: 2027, month: 1, day: 4)
            ),
            // Duplicate Linear on another account within 35 days ($20/mo), later marked cancelled via override
            Self.makeMessage(
                id: "m-linear-2",
                accountId: "acct-2",
                subject: "Linear Team monthly renewal $20.00/mo",
                senderName: "Linear Billing",
                senderEmail: "billing@linear.app",
                date: Self.makeDate(year: 2027, month: 1, day: 8)
            ),
            // Two Slack charges in 15 days -> both flagged duplicate suspect
            Self.makeMessage(
                id: "m-slack-1",
                accountId: "acct-1",
                subject: "Slack Pro monthly billing $15.00/mo",
                senderName: "Slack",
                senderEmail: "billing@slack.com",
                date: Self.makeDate(year: 2027, month: 1, day: 2)
            ),
            Self.makeMessage(
                id: "m-slack-2",
                accountId: "acct-2",
                subject: "Slack Pro monthly billing $15.00/mo",
                senderName: "Slack",
                senderEmail: "billing@slack.com",
                date: Self.makeDate(year: 2027, month: 1, day: 9)
            ),
            // CNY annual ¥1200 -> ¥100/mo, ¥1200/yr
            Self.makeMessage(
                id: "m-aliyun",
                accountId: "acct-1",
                subject: "阿里云服务器年付自动续费 ¥1,200.00/年",
                senderName: "阿里云",
                senderEmail: "notice@aliyun.com",
                date: Self.makeDate(year: 2027, month: 1, day: 6)
            ),
            // Trial ending -> excluded from Burn Rate
            Self.makeMessage(
                id: "m-trial",
                accountId: "acct-1",
                subject: "Raycast Pro free trial ending in 2 days ($8.00/mo)",
                senderName: "Raycast",
                senderEmail: "billing@raycast.com",
                date: now
            ),
        ]

        // Mark m-linear-2 as cancelled; m-linear-1 should no longer be duplicate once m-linear-2 is cancelled!
        let overrides: [String: RenewalRadarOverride] = [
            "msg:m-linear-2": RenewalRadarOverride(isCancelled: true, updatedAtTs: nowTs)
        ]

        let items = RenewalRadarEngine.detectItems(
            messages: messages,
            attachments: [],
            overrides: overrides,
            nowTs: nowTs,
            includeDemoFallback: false,
            calendar: Self.fixedCalendar
        )

        let byId = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        #expect(byId["msg:m-linear-1"]?.isDuplicateSuspect == false)
        #expect(byId["msg:m-linear-2"]?.isCancelled == true)
        #expect(byId["msg:m-slack-1"]?.isDuplicateSuspect == true)
        #expect(byId["msg:m-slack-2"]?.isDuplicateSuspect == true)

        let summary = RenewalRadarEngine.summarize(items)
        #expect(summary.cancelledCount == 1)
        #expect(summary.duplicateCount == 2)
        #expect(summary.burnRates.count == 2)

        let cny = summary.burnRates.first { $0.currency == "CNY" }!
        #expect(cny.monthlyTotal == 100.0)
        #expect(cny.annualTotal == 1200.0)
        #expect(cny.activeCount == 1)

        let usd = summary.burnRates.first { $0.currency == "USD" }!
        // Linear ($20) + Slack 1 ($15) + Slack 2 ($15) = $50/mo, $600/yr; cancelled Linear-2 & Raycast trial excluded!
        #expect(usd.monthlyTotal == 50.0)
        #expect(usd.annualTotal == 600.0)
        #expect(usd.activeCount == 3)
    }

    // MARK: - Store Persistence & --demo Path Isolation

    @Test func storePersistsOverridesAndIsolatesDemoAndPlumeHomePaths() throws {
        let plumeHomeURL = RenewalRadarStore.defaultStorageURL(
            environment: ["PLUME_HOME": "/tmp/custom-plume-home"],
            isDemoMode: false,
            commandLineArguments: [],
            pid: 999
        )
        #expect(plumeHomeURL.path == "/tmp/custom-plume-home/renewal-radar-overrides.json")

        let demoURL = RenewalRadarStore.defaultStorageURL(
            environment: [:],
            isDemoMode: true,
            commandLineArguments: [],
            pid: 4242
        )
        #expect(demoURL.path.contains("plume-demo-4242"))
        #expect(!demoURL.path.contains("Application Support"))

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("renewal-radar-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let customURL = tempDir.appendingPathComponent("renewal-radar-overrides.json")
        let store1 = RenewalRadarStore(storageURL: customURL)
        store1.setReviewed("msg:1", value: true, nowTs: 1_700_000_000)
        store1.setCancelled("msg:2", value: true, nowTs: 1_700_000_001)
        store1.setDismissed("msg:3", value: true, nowTs: 1_700_000_002)

        let store2 = RenewalRadarStore(storageURL: customURL)
        let loaded = store2.loadOverrides()
        #expect(loaded["msg:1"]?.isReviewed == true)
        #expect(loaded["msg:2"]?.isCancelled == true)
        #expect(loaded["msg:3"]?.isDismissed == true)

        store2.resetAll()
        let store3 = RenewalRadarStore(storageURL: customURL)
        #expect(store3.loadOverrides().isEmpty)
    }

    // MARK: - Demo Fallback, Filtering & Export Security

    @Test func demoFallbackProvidesSixItemsAndCsvEscapesFormulasAndQuotes() {
        let now = Self.makeDate(year: 2027, month: 1, day: 10)
        let nowTs = Int64(now.timeIntervalSince1970)

        let demoItems = RenewalRadarEngine.detectItems(
            messages: [],
            attachments: [],
            overrides: [:],
            nowTs: nowTs,
            includeDemoFallback: true,
            localeCode: "zh-Hans",
            calendar: Self.fixedCalendar
        )
        #expect(demoItems.count == 6)
        #expect(demoItems.contains { $0.cadence == .trialEnding })
        #expect(demoItems.contains { $0.cadence == .domainRenewal })
        #expect(demoItems.contains { $0.isDuplicateSuspect })

        let summary = RenewalRadarEngine.summarize(demoItems)
        let md = RenewalRadarEngine.exportMarkdown(items: demoItems, summary: summary, localeCode: "zh-Hans", calendar: Self.fixedCalendar)
        #expect(md.contains("SaaS 续费与试用倒计时雷达报告"))
        #expect(md.contains("Figma"))

        let trickyItem = RenewalRadarItem(
            id: "tricky",
            vendorName: "=HYPERLINK(\"http://evil\",\"Click\")",
            planHint: "+Pro, \"Team\"",
            amount: 99.5,
            currency: "USD",
            cadence: .monthly,
            renewalDateTs: nowTs + 2 * 86_400,
            daysUntilRenewal: 2,
            sourceMessageId: "m-tricky",
            sourceSubject: "@CMD|calc",
            sourceSender: "-admin@evil.com",
            sourceDateTs: nowTs,
            sourceKind: .message
        )

        let csv = RenewalRadarEngine.exportCSV(items: [trickyItem], localeCode: "en", includeUTF8BOM: true, calendar: Self.fixedCalendar)
        #expect(csv.hasPrefix("\u{FEFF}Vendor,Plan,Cadence"))
        #expect(csv.contains("\"'=HYPERLINK(\"\"http://evil\"\",\"\"Click\"\")\""))
        #expect(csv.contains("\"'+Pro, \"\"Team\"\"\""))
        #expect(csv.contains("'@CMD|calc"))
        #expect(csv.contains("'-admin@evil.com"))

        let draftEn = RenewalRadarEngine.cancellationDraft(for: trickyItem, localeCode: "en", calendar: Self.fixedCalendar)
        let draftZh = RenewalRadarEngine.cancellationDraft(for: trickyItem, localeCode: "zh-Hans", calendar: Self.fixedCalendar)
        #expect(draftEn.contains("auto-renewal"))
        #expect(draftZh.contains("自动续费"))
    }
}
