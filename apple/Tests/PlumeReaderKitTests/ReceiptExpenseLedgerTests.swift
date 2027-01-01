import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("Receipt Expense Ledger")
struct ReceiptExpenseLedgerTests {
    private static let fixedCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private static func makeDate(year: Int, month: Int, day: Int, hour: Int = 12) -> Date {
        fixedCalendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour)
        )!
    }

    private static func makeItem(
        messageId: String = "msg-1",
        accountId: String = "acct-1",
        partId: String = "part-1",
        filename: String,
        contentType: String = "application/pdf",
        sizeBytes: UInt64 = 24_576,
        category: AttachmentCategory = .pdfInvoice,
        isInline: Bool = false,
        senderName: String = "Stripe Billing",
        senderAddr: String = "billing@stripe.com",
        subject: String = "Your Stripe receipt",
        date: Date = makeDate(year: 2026, month: 12, day: 15)
    ) -> IndexedAttachmentItem {
        IndexedAttachmentItem(
            messageId: messageId,
            accountId: accountId,
            partId: partId,
            filename: filename,
            contentType: contentType,
            sizeBytes: sizeBytes,
            category: category,
            isInline: isInline,
            senderName: senderName,
            senderAddr: senderAddr,
            subject: subject,
            messageDateTs: Int64(date.timeIntervalSince1970)
        )
    }

    // MARK: - L10n Parity

    @Test func l10nEnAndZhParityAndPlaceholdersMatch() {
        let enKeys = Set(ReceiptExpenseLedgerL10n.enTable.keys)
        let zhKeys = Set(ReceiptExpenseLedgerL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let regex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
        let stripPosition: (String) -> String = { raw in
            raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
        }

        for key in enKeys {
            let enValue = ReceiptExpenseLedgerL10n.enTable[key]!
            let zhValue = ReceiptExpenseLedgerL10n.zhHansTable[key]!
            #expect(!enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enSpecs = regex.matches(in: enValue, range: NSRange(enValue.startIndex..., in: enValue))
                .compactMap { Range($0.range, in: enValue).map { String(enValue[$0]) } }
                .map(stripPosition)
                .sorted()
            let zhSpecs = regex.matches(in: zhValue, range: NSRange(zhValue.startIndex..., in: zhValue))
                .compactMap { Range($0.range, in: zhValue).map { String(zhValue[$0]) } }
                .map(stripPosition)
                .sorted()
            #expect(enSpecs == zhSpecs, "Placeholder mismatch for key: \(key)")
        }
    }

    // MARK: - Candidate Detection

    @Test func receiptCandidateDetectionIncludesInvoicesAndExcludesNonReceipts() {
        let items: [IndexedAttachmentItem] = [
            Self.makeItem(
                messageId: "m1",
                partId: "p1",
                filename: "Stripe-Receipt-2026-12.pdf",
                category: .pdfInvoice,
                subject: "Your Stripe receipt for December 2026"
            ),
            Self.makeItem(
                messageId: "m1",
                partId: "p2",
                filename: "Q4-Release-Assets.zip",
                contentType: "application/zip",
                category: .archives,
                subject: "Your Stripe receipt for December 2026"
            ),
            Self.makeItem(
                messageId: "m2",
                partId: "p3",
                filename: "团队合影.png",
                contentType: "image/png",
                category: .images,
                senderName: "Alex",
                senderAddr: "alex@studio.dev",
                subject: "Offsite photos"
            ),
            Self.makeItem(
                messageId: "m3",
                partId: "p4",
                filename: "滴滴出行电子发票.pdf",
                contentType: "application/pdf",
                category: .documents,
                senderName: "滴滴出行",
                senderAddr: "no-reply@didiglobal.com",
                subject: "您的电子发票和行程单已开具"
            ),
            Self.makeItem(
                messageId: "m4",
                partId: "p5",
                filename: "logo.png",
                contentType: "image/png",
                category: .images,
                isInline: true,
                subject: "Monthly Cloud Billing Statement"
            ),
            Self.makeItem(
                messageId: "m5",
                partId: "p6",
                filename: "AWS-Billing-Statement-2026-12.csv",
                contentType: "text/csv",
                category: .documents,
                senderName: "Amazon Web Services",
                senderAddr: "no-reply@amazonaws.com",
                subject: "AWS Billing Statement Available"
            ),
        ]

        let entries = ReceiptExpenseLedgerEngine.buildEntries(
            from: items,
            overrides: [:],
            calendar: Self.fixedCalendar
        )

        #expect(entries.map(\.partId) == ["p1", "p4", "p6"])
    }

    // MARK: - Multi-Currency Amount & Vendor & Category Extraction

    @Test func extractsMultiCurrencyAmountsIncludingCommaDecimalsAndFallbackNil() {
        let items: [IndexedAttachmentItem] = [
            Self.makeItem(
                messageId: "m-usd",
                filename: "Stripe-Receipt.pdf",
                senderName: "Stripe Billing",
                senderAddr: "billing@stripe.com",
                subject: "Your Stripe receipt for $49.00"
            ),
            Self.makeItem(
                messageId: "m-usd-code",
                filename: "OpenAI-Invoice.pdf",
                senderName: "OpenAI",
                senderAddr: "billing@openai.com",
                subject: "Payment received: USD 1,280.50"
            ),
            Self.makeItem(
                messageId: "m-cny",
                filename: "Aliyun-发票-¥1,280.00.pdf",
                senderName: "阿里云账单",
                senderAddr: "notice@aliyun.com",
                subject: "阿里云电子发票开具通知"
            ),
            Self.makeItem(
                messageId: "m-rmb",
                filename: "Didi-Receipt.pdf",
                senderName: "滴滴出行",
                senderAddr: "receipt@didiglobal.com",
                subject: "滴滴行程报销单 RMB 86.50"
            ),
            Self.makeItem(
                messageId: "m-eur-comma",
                filename: "Hetzner-Invoice.pdf",
                senderName: "Hetzner Online",
                senderAddr: "billing@hetzner.com",
                subject: "Invoice R00123: €49,90"
            ),
            Self.makeItem(
                messageId: "m-gbp",
                filename: "Figma-Receipt.pdf",
                senderName: "Figma Receipts",
                senderAddr: "support@figma.com",
                subject: "Receipt for £19.99"
            ),
            Self.makeItem(
                messageId: "m-hkd",
                filename: "HK-Telecom-Bill.pdf",
                senderName: "CSL Mobile",
                senderAddr: "ebill@hkcsl.com",
                subject: "Monthly statement HK$320.00"
            ),
            Self.makeItem(
                messageId: "m-jpy",
                filename: "ANA-Ticket-Receipt.pdf",
                senderName: "ANA",
                senderAddr: "receipt@ana.co.jp",
                subject: "Flight e-Ticket Receipt JPY 28,400"
            ),
            Self.makeItem(
                messageId: "m-none",
                filename: "CloudOps-Q1-Invoice-2026.pdf",
                senderName: "CloudOps Billing",
                senderAddr: "billing@cloudops.io",
                subject: "Q1 Cloud Infrastructure Renewal Quote"
            ),
        ]

        let entries = ReceiptExpenseLedgerEngine.buildEntries(
            from: items,
            overrides: [:],
            calendar: Self.fixedCalendar
        )
        let byMessage = Dictionary(uniqueKeysWithValues: entries.map { ($0.messageId, $0) })

        #expect(byMessage["m-usd"]?.currency == "USD")
        #expect(byMessage["m-usd"]?.amount == 49.00)
        #expect(byMessage["m-usd"]?.vendor == "Stripe")
        #expect(byMessage["m-usd"]?.category == .cloudSaas)

        #expect(byMessage["m-usd-code"]?.currency == "USD")
        #expect(byMessage["m-usd-code"]?.amount == 1280.50)

        #expect(byMessage["m-cny"]?.currency == "CNY")
        #expect(byMessage["m-cny"]?.amount == 1280.00)
        #expect(byMessage["m-cny"]?.category == .cloudSaas)

        #expect(byMessage["m-rmb"]?.currency == "CNY")
        #expect(byMessage["m-rmb"]?.amount == 86.50)
        #expect(byMessage["m-rmb"]?.category == .travelTransport)

        #expect(byMessage["m-eur-comma"]?.currency == "EUR")
        #expect(byMessage["m-eur-comma"]?.amount == 49.90)

        #expect(byMessage["m-gbp"]?.currency == "GBP")
        #expect(byMessage["m-gbp"]?.amount == 19.99)

        #expect(byMessage["m-hkd"]?.currency == "HKD")
        #expect(byMessage["m-hkd"]?.amount == 320.00)
        #expect(byMessage["m-hkd"]?.category == .utilitiesTelecom)

        #expect(byMessage["m-jpy"]?.currency == "JPY")
        #expect(byMessage["m-jpy"]?.amount == 28400.0)
        #expect(byMessage["m-jpy"]?.category == .travelTransport)

        #expect(byMessage["m-none"]?.currency == nil)
        #expect(byMessage["m-none"]?.amount == nil)
        #expect(byMessage["m-none"]?.vendor == "CloudOps")
    }

    // MARK: - Period Filtering, Overrides & Multi-Currency Summary

    @Test func periodFilteringAndOverridesAndMultiCurrencyTotals() {
        let dec15 = Self.makeDate(year: 2026, month: 12, day: 15)
        let nov20 = Self.makeDate(year: 2026, month: 11, day: 20)
        let oct05 = Self.makeDate(year: 2026, month: 10, day: 5)
        let feb10 = Self.makeDate(year: 2026, month: 2, day: 10)
        let prevYear = Self.makeDate(year: 2025, month: 12, day: 28)

        let items = [
            Self.makeItem(messageId: "dec", filename: "Stripe.pdf", subject: "Receipt $49.00", date: dec15),
            Self.makeItem(messageId: "nov", filename: "Uber.pdf", senderName: "Uber", senderAddr: "uber@uber.com", subject: "Trip receipt $24.50", date: nov20),
            Self.makeItem(messageId: "oct", filename: "Dinner.pdf", senderName: "Cafe", senderAddr: "hi@cafe.com", subject: "Dining receipt ¥180.00", date: oct05),
            Self.makeItem(messageId: "feb", filename: "Cloud.pdf", subject: "Invoice $100.00", date: feb10),
            Self.makeItem(messageId: "old", filename: "Old.pdf", subject: "Invoice $999.00", date: prevYear),
        ]

        let overrides: [String: ReceiptLedgerOverride] = [
            "feb::part-1": ReceiptLedgerOverride(amount: 120.00, currency: "USD", category: .diningOffice, isIncluded: false)
        ]

        let allEntries = ReceiptExpenseLedgerEngine.buildEntries(
            from: items,
            overrides: overrides,
            calendar: Self.fixedCalendar
        )
        #expect(allEntries.count == 5)

        let thisMonth = ReceiptExpenseLedgerEngine.filterEntries(
            allEntries,
            period: .thisMonth,
            category: nil,
            referenceDate: dec15,
            calendar: Self.fixedCalendar
        )
        #expect(thisMonth.map(\.messageId) == ["dec"])

        let lastMonth = ReceiptExpenseLedgerEngine.filterEntries(
            allEntries,
            period: .lastMonth,
            category: nil,
            referenceDate: dec15,
            calendar: Self.fixedCalendar
        )
        #expect(lastMonth.map(\.messageId) == ["nov"])

        let thisQuarter = ReceiptExpenseLedgerEngine.filterEntries(
            allEntries,
            period: .thisQuarter,
            category: nil,
            referenceDate: dec15,
            calendar: Self.fixedCalendar
        )
        #expect(thisQuarter.map(\.messageId) == ["dec", "nov", "oct"])

        let thisYear = ReceiptExpenseLedgerEngine.filterEntries(
            allEntries,
            period: .thisYear,
            category: nil,
            referenceDate: dec15,
            calendar: Self.fixedCalendar
        )
        #expect(thisYear.map(\.messageId) == ["dec", "nov", "oct", "feb"])

        let summary = ReceiptExpenseLedgerEngine.summarize(thisYear)
        #expect(summary.totalCount == 4)
        #expect(summary.includedCount == 3)
        #expect(summary.parsedCount == 4)
        // feb is excluded via override, so USD total is 49.00 + 24.50 = 73.50, CNY total is 180.00
        #expect(summary.currencyTotals == [
            CurrencyTotal(code: "CNY", amount: 180.00, count: 1),
            CurrencyTotal(code: "USD", amount: 73.50, count: 2),
        ])
    }

    // MARK: - CSV, Formula Injection Defense & Markdown

    @Test func csvQuotingFormulaInjectionNeutralizationAndMarkdownRendering() {
        let items = [
            Self.makeItem(
                messageId: "evil",
                filename: "=CMD|'/C calc'!A0,receipt.pdf",
                senderName: "+Evil, \"Corp\"",
                senderAddr: "billing@evil.example",
                subject: "@SUM(1+1) Invoice $12.34",
                date: Self.makeDate(year: 2026, month: 12, day: 10)
            ),
            Self.makeItem(
                messageId: "dash",
                filename: "-negative-header.pdf",
                senderName: "-DashVendor",
                senderAddr: "dash@vendor.example",
                subject: "Receipt ¥200",
                date: Self.makeDate(year: 2026, month: 12, day: 9)
            ),
        ]

        let entries = ReceiptExpenseLedgerEngine.buildEntries(
            from: items,
            overrides: [:],
            calendar: Self.fixedCalendar
        )

        let csv = ReceiptExpenseLedgerEngine.renderCSV(entries, includeUTF8BOM: true)
        #expect(csv.hasPrefix("\u{FEFF}Date,Vendor,Category,Currency,Amount,Filename,Subject,Sender"))
        #expect(csv.contains("\r\n"))
        // Leading +, -, =, @ in text cells must be prefixed with single quote and RFC-4180 quoted when needed
        #expect(csv.contains("\"'+Evil, \"\"Corp\"\"\""))
        #expect(csv.contains("\"'=CMD|'/C calc'!A0,receipt.pdf\""))
        #expect(csv.contains("'@SUM(1+1) Invoice $12.34"))
        #expect(csv.contains("'-DashVendor"))
        #expect(csv.contains("'-negative-header.pdf"))

        let md = ReceiptExpenseLedgerEngine.renderMarkdown(entries, localeCode: "en")
        #expect(md.contains("| Date | Vendor | Category | Amount | File |"))
        #expect(md.contains("$12.34"))
        #expect(md.contains("¥200.00"))
    }

    // MARK: - Standardized Export Filename Sanitization & Collision Resolution

    @Test func standardizedExportFilenameSanitizesTraversalAndDeduplicatesCaseInsensitively() {
        let e1 = ReceiptExpenseLedgerEngine.buildEntries(
            from: [
                Self.makeItem(
                    messageId: "m1",
                    partId: "p1",
                    filename: "../../evil/../../Receipt:2026.PDF",
                    senderName: "Stripe Billing",
                    subject: "Receipt $49.00",
                    date: Self.makeDate(year: 2026, month: 12, day: 15)
                ),
                Self.makeItem(
                    messageId: "m2",
                    partId: "p2",
                    filename: "receipt.pdf",
                    senderName: "stripe",
                    subject: "Receipt $49.00",
                    date: Self.makeDate(year: 2026, month: 12, day: 15)
                ),
                Self.makeItem(
                    messageId: "m3",
                    partId: "p3",
                    filename: "CloudOps.pdf",
                    senderName: "CloudOps / US: East",
                    subject: "Renewal Quote",
                    date: Self.makeDate(year: 2026, month: 12, day: 14)
                ),
            ],
            overrides: [:],
            calendar: Self.fixedCalendar
        )

        var used = Set<String>()
        let f1 = ReceiptExpenseLedgerEngine.standardizedExportFilename(for: e1[0], existingLowercased: &used)
        let f2 = ReceiptExpenseLedgerEngine.standardizedExportFilename(for: e1[1], existingLowercased: &used)
        let f3 = ReceiptExpenseLedgerEngine.standardizedExportFilename(for: e1[2], existingLowercased: &used)

        #expect(!f1.contains(".."))
        #expect(!f1.contains("/"))
        #expect(!f1.contains(":"))
        #expect(f1 == "2026-12-15_Stripe_49.00USD.pdf")
        // Second entry collides case-insensitively on APFS ("2026-12-15_stripe_49.00usd.pdf")
        #expect(f2 == "2026-12-15_stripe_49.00USD-2.pdf")
        #expect(!f3.contains("/"))
        #expect(!f3.contains(":"))
        #expect(f3 == "2026-12-14_CloudOps-US-East_Unverified.pdf")
    }

    // MARK: - Override Store Persistence & Demo Isolation

    @Test func overrideStorePersistsInEphemeralDefaultsAndIsolatesDemoMode() {
        let suiteName = "plume.test.receiptLedger.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ReceiptLedgerOverrideStore(
            userDefaults: defaults,
            key: "test.overrides",
            isDemoMode: false
        )
        let override = ReceiptLedgerOverride(
            amount: 88.50,
            currency: "EUR",
            category: .travelTransport,
            isIncluded: true
        )
        store.update(id: "m1::p1", override: override)

        let reloaded = ReceiptLedgerOverrideStore(
            userDefaults: defaults,
            key: "test.overrides",
            isDemoMode: false
        )
        #expect(reloaded.load()["m1::p1"] == override)

        // Demo mode must never read or mutate UserDefaults
        let demoStore = ReceiptLedgerOverrideStore(
            userDefaults: defaults,
            key: "test.overrides",
            isDemoMode: true,
            useSharedDemoStore: false
        )
        #expect(demoStore.load().isEmpty)
        demoStore.update(
            id: "demo-1::p1",
            override: ReceiptLedgerOverride(amount: 10.0, currency: "USD", category: .other, isIncluded: false)
        )
        #expect(demoStore.load()["demo-1::p1"]?.amount == 10.0)
        #expect(reloaded.load()["demo-1::p1"] == nil)
    }
}
